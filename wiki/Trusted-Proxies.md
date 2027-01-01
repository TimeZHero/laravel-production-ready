Make Laravel see the real scheme, host and client IP behind a TLS-terminating proxy.

Both the local Caddy proxy and Convox's load balancer terminate TLS and forward the original scheme, host and client IP in `X-Forwarded-*` headers. Laravel ignores them until proxies are trusted. Trust every private address, which covers the proxies locally and in Kubernetes:

```php
// bootstrap/app.php
->withMiddleware(function (Middleware $middleware) {
    $middleware->trustProxies(at: 'private_ranges');
})
```

This works the same on every engine. RoadRunner and Swoole sit behind a second proxy, the nginx in their own container: it passes on the `X-Forwarded-For` it receives without adding itself, otherwise Laravel would take the ingress for the client and every visitor would share one IP, rate limits included.

## Why Not `'*'`

`'*'` trusts only the last proxy before the app. With two of them, such as the scale-to-zero add-on in [Development Environments](Development-Environments.md), Laravel takes the first for the visitor. `'private_ranges'` skips any number of internal proxies, and ignores the headers of a caller with a public address.

A CDN in front of the app, such as Cloudflare, has public addresses: list its ranges too, as in `at: ['private_ranges', '<cdn range>']`.

## On Convox

Other apps on the rack have private addresses too. `network_policy_enable`, set in [`rack.json`](https://github.com/TimeZHero/laravel-production-ready/blob/main/rack.json), keeps them from calling the app directly with a forged `X-Forwarded-For`.

The real client IP additionally requires PROXY protocol — otherwise `X-Forwarded-For` carries the load balancer's IP:

```bash
# One time command on the Convox rack

convox rack params set proxy_protocol=true -r <rack>
```

---

← [Redis](Redis.md) | [Home](Home.md) · Laravel best practices | [Security Context](Security-Context.md) →
