What differs when you run FrankenPHP, and its known rough edges.

[FrankenPHP](https://frankenphp.dev/) has been a bit of a special child in this setup. It works, but there are things worth knowing before you adopt it.

**TL;DR** — FrankenPHP is in an awkward spot for the time being. Before adopting, make sure to read the [known issues](https://frankenphp.dev/docs/known-issues/) page.

## Key Differences

1. **Official image instead of Nginx proxy** — Unlike the other engines, FrankenPHP runs from the [official FrankenPHP Docker image](https://hub.docker.com/r/dunglas/frankenphp) instead of being proxied by Nginx.
2. **Port mapping** — Octane is exposed directly on port `8000`. I remapped it to `8080` for compatibility with the rest of the setup, but this breaks the silent convention that Octane runs on `8000`.
3. **No Alpine** — Alpine Linux images can't be used because [musl libc is slower with PHP ZTS mode](https://frankenphp.dev/docs/performance/#dont-use-musl). This only affects FrankenPHP because it requires ZTS (thread-safe) PHP. The other engines (FPM, RoadRunner, Swoole) run NTS (non-thread-safe) PHP, where musl's threading overhead is irrelevant.
4. **No supervisord** — Since FrankenPHP is exposed directly, there is no nginx and no process supervisor in the image. Development works exactly like the other engines minus nginx: `php artisan dev` is the container command and runs Octane plus the sidecars.
5. **Node.js from the official image** — Debian 13 (trixie) apt pins Node at 20.x, but `@laravel/multiplex` (which runs `php artisan dev`) requires ≥ 22.13. The image copies Node 24 from `node:24-trixie-slim` instead of installing the apt package.
6. **No nginx rules** — Octane's own Caddyfile serves the app, so what `confs/nginx/` adds on the other engines is missing: `X-Frame-Options` and `X-Content-Type-Options` (set them in a Laravel middleware), the deny rule for dotfiles in `public/`, `immutable` caching of `public/build/assets/`, and the access-log filter, so `/up` probes are logged too. A custom Caddyfile through Octane's `--caddyfile` option can add them; this repo doesn't ship one.

## Quirks

- **Composer + `php` binary** — There's an awkward issue where PHP is not properly referenced by Composer inside the FrankenPHP image. See: [Composer scripts referencing `php`](https://frankenphp.dev/docs/known-issues/#composer-scripts-referencing-php). The image installs that wrapper as `php`, with two changes from the docs. It drops only PHP's own `-d` flags, not those of the script (`composer -d <dir>`), and it `exec`s FrankenPHP. The container command runs through it (`php artisan ...`), so without `exec` bash would be PID 1, ignore SIGTERM, and every stop would wait for the SIGKILL.
- **Composer with Xdebug** — Composer normally restarts PHP without Xdebug, through flags the wrapper cannot pass on. The development image sets `COMPOSER_ALLOW_XDEBUG=1` so Composer skips that restart and works, a little slower.
- **`octane:frankenphp` vs `octane:serve`** — The FrankenPHP docs suggest running `php artisan octane:frankenphp` directly instead of `php artisan octane:serve --server=frankenphp`. While functionally identical, the former does not load configuration from the standard `config/octane.php` file.
- **Double web server debate** — [Laravel Forge](https://forge.laravel.com/) appears to run FrankenPHP behind Nginx, similar to other Octane providers. Using a double web server can mask bugs, so this project uses the [official Docker approach recommended in the Laravel docs](https://laravel.com/framework/docs/master/octane#frankenphp-via-docker) instead. See also [this Octane issue](https://github.com/laravel/octane/issues/889) confirming Forge's Nginx setup.
- **Interactive Tinker does not work** — the `php artisan tinker` shell fails with `Call to undefined function cli_set_process_title()`. FrankenPHP embeds PHP as a library (ZTS build) and replaces the standard `php` binary with its own wrapper, which is incompatible with PsySH's interactive REPL. One-shot `php artisan tinker --execute="..."` works.

## Compose Volumes

The Caddy volumes below are **not** set by default, but they are needed in a single-server environment for HTTPS handling and other Caddy features. They persist the FrankenPHP container's **own** Caddy state (certs, ACME account) — unrelated to the local dev proxy, whose `caddy_data` volume the `caddy create` command already sets up. On Convox the load balancer terminates TLS, so they're unnecessary there.

```yaml
- caddy_data:/data
- caddy_config:/config
```

## What's Not Included

| Feature                                                                                     | Reason                                                                      |
| ------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------- |
| [Thread pool splitting](https://frankenphp.dev/docs/performance/#splitting-the-thread-pool) | Not configured — worth exploring for high-traffic workloads                |
| [X-Sendfile / large file serving](https://frankenphp.dev/docs/x-sendfile/)                  | Not needed in a Kubernetes setup where files are served from object storage |

> Most performance-related configuration is handled by the Octane server itself. See: [FrankenPHP Performance docs](https://frankenphp.dev/docs/performance/).

---

← [Engines](Engines.md) | [Home](Home.md) · Engines
