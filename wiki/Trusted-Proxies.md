Make Laravel see the real scheme, host and client IP behind a TLS-terminating proxy.

Both the local Caddy proxy and Convox's load balancer terminate TLS and forward the original scheme, host and client IP in `X-Forwarded-*` headers. Laravel ignores them until proxies are trusted. Containers are only ever reachable through the proxy, so we suggest trusting all proxies, locally and in Kubernetes:

```php
// bootstrap/app.php
->withMiddleware(function (Middleware $middleware) {
    $middleware->trustProxies(at: '*');
})
```

This works the same on every engine. RoadRunner and Swoole sit behind a second proxy, the nginx in their own container: it passes on the `X-Forwarded-For` it receives without adding itself, otherwise Laravel would take the ingress for the client and every visitor would share one IP, rate limits included.

On Convox, the real client IP additionally requires PROXY protocol — otherwise `X-Forwarded-For` carries the load balancer's IP:

```bash
# One time command on the Convox rack

convox rack params set proxy_protocol=true -r <rack>
```

---

← [Redis](Redis.md) | [Home](Home.md) · Laravel best practices | [Security Context](Security-Context.md) →
