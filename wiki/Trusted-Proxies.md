Without this, Laravel takes the proxy for the visitor and generates `http://` links.

## Setup

1. In `bootstrap/app.php`, add this inside the existing `withMiddleware`. A second `withMiddleware` would undo the first:

   ```php
   $middleware->trustProxies(at: 'private_ranges');
   ```

2. With a CDN in front of the app, such as Cloudflare, add its addresses: `at: ['private_ranges', '<cdn range>']`.
3. On Convox, two settings in [`rack.json`](https://github.com/TimeZHero/laravel-production-ready/blob/main/rack.json) are needed. Read [Rack Parameters](Rack-Parameters.md) before changing them on a live rack:
   - `proxy_protocol`: without it the client IP is the load balancer's.
   - `network_policy_enable`: without it another app on the rack can fake the client IP.

## Good to Know

- **Not `'*'`:** it trusts only the last proxy. With two, as in [Development Environments](Development-Environments.md), every visitor gets the same IP, rate limits included.

---

← [Application Safeguards](Application-Safeguards.md) | [Home](Home.md) | [Dependency Cooldowns](Dependency-Cooldowns.md) →
