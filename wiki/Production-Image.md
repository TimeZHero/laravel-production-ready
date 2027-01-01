Review these before the first deploy.

## Upload Limits

50 MB per file by default. To change it, change all of them:

| File | Setting | Value |
| --- | --- | --- |
| `confs/php.ini` | `upload_max_filesize` | `50M`: one file |
| `confs/php.ini` | `post_max_size` | `60M`: the whole request |
| `confs/nginx/nginx.conf` | `client_max_body_size` | `60m`: same as `post_max_size` |
| `config/octane.php`, Swoole only | `swoole.options.package_max_length` | `60 * 1024 * 1024`: Octane's default is 10 MB |

For video and other large files, upload straight to S3 with a presigned URL.

## Embedding in Other Sites

To let other domains show your app in an iframe, set them in `confs/nginx/security-headers.conf` and remove `X-Frame-Options`:

```nginx
add_header Content-Security-Policy "frame-ancestors 'self' *.allowed-domain.com" always;
```

## Good to Know

- **A new nginx `location` with its own `add_header`** loses the security headers. Include `security-headers.conf` in it.
- **Files in `/build/assets/` are cached for a year**, because Vite puts a hash in their names. If you serve other files from there, remove the `location /build/assets/` block.
- **Requests to those assets are logged only when they fail**, and `/up` never, except on FrankenPHP.
- **`502` with `upstream sent too big header`:** the response headers exceed 32 KB. Raise `fastcgi_buffer_size` or `proxy_buffer_size` in `confs/nginx/nginx.conf`.
- **No git, Node, npm or Composer in production.** Anything `npm run build` writes is included, except changes to `vendor/`.
- **Convox racks older than 3.23.1 can't build the image** (`COPY --exclude` needs BuildKit 0.25).
- **A process that keeps crashing at start is retried for about 55 seconds**, then stays stopped. In production the probes then replace the container. Locally, restart it yourself.

---

← [Redis](Redis.md) | [Home](Home.md) | [Container Startup](Container-Startup.md) →
