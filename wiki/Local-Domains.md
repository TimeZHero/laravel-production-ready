Real `https://<project>.localhost` domains for every project and worktree, through one shared Caddy proxy.

The app will use a real domain with HTTPS via a single shared [caddy-docker-proxy](https://github.com/lucaslorentz/caddy-docker-proxy) per machine. We prefer this over the nginx one due to ease of SSL cert.

Always use `.localhost` over other domains due to free local host resolution

1. Add the following to your `~/.zshrc` / `~/.bashrc`. **This may collide with the local Caddy CLI if you have it installed**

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

2. Once per machine: `caddy create`, then `caddy trust` to trust the root certificate. Any other command (`caddy start`, `caddy stop`, `caddy logs`) is proxied over to the docker container. You only need to start it once per machine, not per-project. The app joins the external `caddy` network, so `sail up` fails until it exists: create it, never publish ports as a fallback.
3. Merge this repo's `compose.yaml` example into your project's compose file and **delete the `ports` mappings** — the proxy replaces them. `APP_URL`, `SESSION_DOMAIN` and `VITE_DEV_SERVER_URL` are injected from the project folder name; container env wins over `.env`, so there's nothing to set.
4. Point Vite at the injected URL in `vite.config.js` — without it the `hot` file defaults to `http://localhost:5173`, which is no longer published:

```js
server: { origin: process.env.VITE_DEV_SERVER_URL },
```

5. `sail up -d` — then open `https://<folder>.localhost`. 🎉
6. Multiple subdomains support: add them to the `caddy` label separated by `', '` (Caddy rejects a comma without space) and point the compose `APP_URL` line at the canonical one.
7. Other HTTP services (Mailpit, MinIO/RustFS console, …) get plain `caddy` labels on their own service, with the hostname prefixed by the service name — e.g. on the mailpit service: `caddy: 'mailpit.${COMPOSE_PROJECT_NAME}.localhost'` + `caddy.reverse_proxy: '{{upstreams 8025}}'`. The `caddy_1`/`caddy_2` index is per-container — only needed when one service serves multiple domains, like the app container's Vite group.
   - **Object storage (MinIO, RustFS, …):** proxying only the console UI is not enough for browser-to-bucket uploads (presigned PUT/POST, multipart, etc.). Those hit the S3 API port (typically `9000`), not the console (`9001`). Add a second label group for the API — e.g. `caddy_1: 'minio.${COMPOSE_PROJECT_NAME}.localhost'` + `caddy_1.reverse_proxy: '{{upstreams 9000}}'` alongside the console on `caddy` / `9001` — and point the app's public disk URL / `AWS_ENDPOINT` (or equivalent) at that API hostname. Same split applies to RustFS. Container-to-container traffic can keep using the project-network alias; only the browser needs the published API host.
   - **DNS collision caveat:** joining the shared `caddy` network auto-registers the bare service name (`mailpit`) as a DNS alias on it — for every project that does this. Containers attached to both their project network and `caddy` (like the app) then resolve `mailpit` to multiple IPs round-robin, silently delivering half the mail to another project's Mailpit (SMTP returns 250 either way, so nothing logs). Fix: declare a manual alias on the project network only, and point the app at that alias — never at the bare service name:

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

     The alias must be a *different* name: the bare service name is auto-registered on every joined network with no opt-out ([docker/compose#8223](https://github.com/docker/compose/issues/8223)), so re-declaring `mailpit` as a manual alias changes nothing. Manual aliases exist only where declared, and each project/worktree has its own `sail` network, so the alias always resolves to exactly one container. Delete mailpit's `ports` (`1025`/`8025`) too: SMTP is container-to-container and the UI goes through the proxy — this also lets parallel worktree stacks run simultaneously.
8. This is compatible with worktrees in order to quickly launch separate clone environments

---

← [Local Development](Local-Development.md) | [Home](Home.md) · Local development | [Tooling](Tooling.md) →
