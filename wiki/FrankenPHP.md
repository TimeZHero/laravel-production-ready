Read FrankenPHP's own [known issues](https://frankenphp.dev/docs/known-issues/) before adopting it.

## Setup

Follow [Engines](Engines.md#setup), then:

1. In `compose.yaml`, set `build.dockerfile` to `Dockerfile.frankenphp`.
2. In `convox.yml`, add this to every service:

   ```yaml
   build:
     manifest: Dockerfile.frankenphp
   ```

3. In `convox.yml`, add two volumes to the shared `volumeOptions`:

   ```yaml
   - emptyDir:
       id: config
       mountPath: /config
   - emptyDir:
       id: data
       mountPath: /data
   ```

## Differences

| | Other engines | FrankenPHP |
| --- | --- | --- |
| Base image | Alpine | Debian: Alpine's libc [slows down](https://frankenphp.dev/docs/performance/#dont-use-musl) thread-safe PHP |
| In front of PHP | nginx | Nothing, Caddy answers on port `8080` |
| Process manager | supervisord | None |

Without nginx, these are missing:

- `X-Frame-Options` and `X-Content-Type-Options`: set them in a Laravel middleware.
- The rule that blocks dotfiles in `public/`.
- Long-lived caching of `public/build/assets/`.
- The access-log filter: `/up` probes are logged.

A custom Caddyfile, passed as `--caddyfile` in `OCTANE_OPTIONS`, can add them.

## Good to Know

- **Deploys drop requests longer than 5 seconds.** Octane stops Caddy without waiting for them ([laravel/octane#970](https://github.com/laravel/octane/issues/970)). See [Timeouts and Shutdown](Timeouts-and-Shutdown.md#app-shutdown).
- **Interactive Tinker does not work**: `Call to undefined function cli_set_process_title()`. `php artisan tinker --execute="..."` does.
- **`php` is a wrapper script**, because Composer scripts [can't find the real one](https://frankenphp.dev/docs/known-issues/#composer-scripts-referencing-php).
- **Composer runs a little slower in development**: it cannot restart PHP without Xdebug through that wrapper, so `COMPOSER_ALLOW_XDEBUG=1` skips the restart.
- **Use `octane:start --server=frankenphp`, not `octane:frankenphp`**: the second one ignores `config/octane.php`.

## Without a Load Balancer

On a single server, where FrankenPHP handles HTTPS itself, keep its certificates in volumes:

```yaml
- caddy_data:/data
- caddy_config:/config
```

---

← [Engines](Engines.md) | [Home](Home.md) | [Local Development](Local-Development.md) →
