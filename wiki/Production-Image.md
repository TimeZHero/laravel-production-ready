Values to review before the first deploy, and how the production image behaves at runtime.

## Things to Review

Before deploying, make sure to review these configuration values and adjust them for your project:

**Upload & body size limits** — A file over `upload_max_filesize` gets Laravel's validation error. A request over the other two is cut off before Laravel sees it, so keep them equal and above it. 50 MB suits documents and photos; adjust it to your app. For large files such as video, upload straight to S3 with a presigned URL instead of raising it.

| File                     | Setting                | Default | Notes                                                                                                                   |
| ------------------------ | ---------------------- | ------- | ----------------------------------------------------------------------------------------------------------------------- |
| `confs/php.ini`          | `upload_max_filesize`  | `50M`   | Max size of a single uploaded file                                                                                      |
| `confs/php.ini`          | `post_max_size`        | `60M`   | The whole request: the file plus the other form fields |
| `confs/nginx/nginx.conf` | `client_max_body_size` | `60m`   | Same as `post_max_size`. Nginx answers 413 above it |
| `config/octane.php` (Swoole only) | `swoole.options.package_max_length` | `10 * 1024 * 1024` | Octane's default is **10 MB** and wins over the others: set `'swoole' => ['options' => ['package_max_length' => 60 * 1024 * 1024]]` |

**Response headers** — They must fit in 32 KB (`fastcgi_buffer_size` and `proxy_buffer_size` in `confs/nginx/nginx.conf`), or nginx answers 502 with `upstream sent too big header` in the log. Nginx's own default is 4 KB, which a few cookies or Vite's `Link` preload header can exceed.

**Content-Security-Policy** — In `confs/nginx/security-headers.conf`, there is a commented-out `Content-Security-Policy` header. If your application uses iframes or is embedded by other domains, uncomment it and replace `*.allowed-domain.com` with your actual allowed origins:

```nginx
# Uncomment to allow framing from subdomains (and optionally remove X-Frame-Options):
# add_header Content-Security-Policy "frame-ancestors 'self' *.allowed-domain.com" always;
```

This file is included at server level by both the PHP-FPM and Octane Nginx configs (through `confs/nginx/server-common.conf`) and again in every location that sets its own headers, so the change applies everywhere. Any new `location` with an `add_header` must include it too: nginx drops inherited headers from a location that declares its own.

**Static assets** — Files under `public/build/assets/` are Vite output with a content hash in the name, so nginx serves them with `Cache-Control: public, max-age=31536000, immutable`; a deploy changes the file names, not their content. `public/build/manifest.json` and other unhashed files in `public/` are not covered. Successful hits (2xx, 304) on those assets are left out of the access log together with `/up`, while 4xx/5xx under the same path are still logged. If a project serves unhashed files from `/build/assets/`, remove the `location /build/assets/` block.

**Build output** — Production images have no git, Node/npm or Composer. A `build` stage runs `npm run build` and `composer dump-autoload`, and `production` takes the whole app from it except `vendor/` and `node_modules`, so anything the build writes (`public/build`, an Inertia SSR bundle in `bootstrap/ssr`, …) ships without extra config. `vendor/` comes from the `dependencies` stage as its own layer, plus the regenerated autoloader, so a release re-uploads only the app. A build step that edits other files under `vendor/` is lost. This uses `COPY --exclude`, which needs BuildKit 0.25 or newer: Convox racks 3.23.1+ have it, and so does a current Docker (verified on Engine 29.7). Run `composer` and `npm` commands in development or CI, not in a running production container.

## Runtime Notes

- **Process supervision & restarts** — In the nginx-based images, supervisord manages each process with `autorestart=true`, `startsecs=1` and `startretries=10`. A process that crashes after running normally is restarted immediately and indefinitely. A process that keeps dying within a second of starting is retried 10 times with growing delays (1s, 2s, 3s…, about 55s total) and then left in `FATAL`. `stopasgroup` (nginx, php-fpm, dev) and `killasgroup` (all) send the stop and kill signals to the whole process group, so workers die with their master instead of keeping the socket or port. Octane gets `killasgroup` only: it stops its own workers on `TERM`, and a group-wide `TERM` would kill them mid-request. Stop signals and wait times are covered in [Timeouts & Shutdown](Timeouts-and-Shutdown.md#app-shutdown).

  Those two settings work together and both are needed: `startretries` only counts crashes that happen inside `startsecs`, so the old `startretries=0` sent a process to `FATAL` on its first fast crash — a brief database outage could kill a process permanently while the container stayed up and the orchestrator saw nothing wrong.

  Reaching `FATAL` is intentional rather than a dead end. In production the `liveness` probe in `convox.yml` stops getting a healthy `/up` and Kubernetes replaces the pod, applying its own exponential backoff. Locally, `restart: unless-stopped` in `compose.yaml` covers the container exiting (which is how FrankenPHP fails, since it has no supervisord); a `FATAL` program under supervisord stays down until you restart the container, with the reason in the logs.

- **OPcache & FPM in production** — When running FPM in production, OPcache is enabled. This means that code changes made at runtime (e.g. via `docker exec`, even though you really should not do this) will not be reflected because PHP serves the cached opcodes. To force a full reload, gracefully restart the FPM master process:

```bash
kill -USR2 $(pgrep -o php-fpm)
```

This kills all FPM workers and respawns them with a clean OPcache state.

- **OPcache preloading** — on for PHP-FPM, through Laravel's own command. See [Container Startup](Container-Startup.md#opcache-preloading-php-fpm-only).

---

← [Security Context](Security-Context.md) | [Home](Home.md) · Laravel best practices
