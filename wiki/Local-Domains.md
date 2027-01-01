Every project and git worktree gets its own `https://<folder>.localhost`, through one [Caddy proxy](https://github.com/lucaslorentz/caddy-docker-proxy) per machine. To skip it, see [Without a Domain](#without-a-domain).

## Once per Machine

1. Add this to `~/.zshrc` or `~/.bashrc`. It hides the Caddy CLI, if you have it installed:

   ```bash
   caddy() {
       case "$1" in
           create)
               docker network create caddy 2>/dev/null
               docker run -d --name caddy --restart unless-stopped --network caddy \
                   -p 80:80 -p 443:443 -p 443:443/udp \
                   -e CADDY_INGRESS_NETWORKS=caddy \
                   -v /var/run/docker.sock:/var/run/docker.sock \
                   -v caddy_data:/data \
                   -l caddy=proxy.localhost -l caddy.respond=OK \
                   lucaslorentz/caddy-docker-proxy:ci-alpine
               ;;
           trust)
               docker cp caddy:/data/caddy/pki/authorities/local/root.crt /tmp/caddy-root.crt \
                   && security add-trusted-cert -r trustRoot -k ~/Library/Keychains/login.keychain-db /tmp/caddy-root.crt \
                   && rm /tmp/caddy-root.crt
               ;;
           *)
               docker "$@" caddy
               ;;
       esac
   }
   ```

2. Start the proxy:

   ```bash
   caddy create
   ```

3. Trust its certificate:

   ```bash
   caddy trust
   ```

Other commands go to the container: `caddy logs`, `caddy stop`, `caddy start`.

## Once per Project

1. Check that `laravel.test` has no `ports` in `compose.yaml`. The URLs come from the folder name, so `.env` needs no changes.
2. In the Vite config, add this inside the existing `server` block:

   ```js
   origin: process.env.VITE_DEV_SERVER_URL,
   ```

3. Set up [Trusted Proxies](Trusted-Proxies.md) now, or Laravel generates `http://` links.
4. Run `sail up -d` and open `https://<folder>.localhost`.

## Without a Domain

In `compose.yaml`, on `laravel.test`:

1. Remove `APP_URL`, `SESSION_DOMAIN`, `VITE_DEV_SERVER_URL`, the `labels` and the `caddy` network. Remove `caddy` from the `networks` at the bottom too.
2. Publish the ports, then open `http://localhost`:

   ```yaml
   ports:
       - '80:8080'
       - '5173:5173'
   ```

## More Domains

- **Subdomains of the app:** add them to its `caddy` label, separated by `', '`. Without the space Caddy drops the whole entry. Set `APP_URL` to the main one.
- **Another service:** give it its own labels and the `caddy` network, for example on `mailpit`:

  ```yaml
  networks:
      - sail
      - caddy
  labels:
      caddy: 'mailpit.${COMPOSE_PROJECT_NAME}.localhost'
      caddy.reverse_proxy: '{{upstreams 8025}}'
  ```

- **Object storage (MinIO, RustFS):** uploads from the browser use the API port, not the console. Add a second group, and point `AWS_ENDPOINT` or the disk's public URL at it:

  ```yaml
  labels:
      caddy: 'minio-console.${COMPOSE_PROJECT_NAME}.localhost'
      caddy.reverse_proxy: '{{upstreams 9001}}'
      caddy_1: 'minio.${COMPOSE_PROJECT_NAME}.localhost'
      caddy_1.reverse_proxy: '{{upstreams 9000}}'
  ```

## Good to Know

- **`sail up` fails with a missing `caddy` network:** run `caddy create`.
- **Mail can land in another project's Mailpit.** On the shared `caddy` network, every project's `mailpit` answers to the same name. Give it a second name on the project network only, and use that one. Same for any other service you put on `caddy`:

  ```yaml
  mailpit:
      networks:
          sail:
              aliases:
                  - mailpit.internal
          caddy:   # labels only — never declare the alias here

  laravel.test:
      environment:
          MAIL_HOST: 'mailpit.internal'   # container env wins over .env — .env stays stock
  ```

  Delete Mailpit's `ports` too, so several projects can run at once.
- **Safari before macOS 26** does not resolve `*.localhost`. Use another browser, or dnsmasq.

---

← [Local Development](Local-Development.md) | [Home](Home.md) | [Tooling](Tooling.md) →
