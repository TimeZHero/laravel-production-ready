## What Happens at Start

Every container runs `scripts/start-container.sh`, then its own command:

| Step | Development | Production |
| --- | --- | --- |
| Install missing Composer and npm packages, link `public/storage` | Yes | No |
| Run or wait for [migrations](Migrations.md), by `RUN_MIGRATIONS` | Yes | Yes |
| `php artisan optimize` | No | Yes, if `APP_ENV=production` |
| `php artisan about`, so the log shows the configuration | Yes | Yes |

## Filament

Uncomment `php artisan filament:optimize` in `scripts/start-container.sh`.

## OPcache Preloading (PHP-FPM only)

In production PHP-FPM loads the framework's classes once, before the first request: about 12% less time per request on a bare app. Nothing to set up.

`Can't preload unlinked class …` warnings in the log are harmless.

## Good to Know

- **Never add `optimize:clear` or `cache:clear` here.** Each new container would empty the Redis database the whole app shares, possibly with sessions, queued jobs and locks. A new container has no old caches to clear.
- **`optimize` runs in every service**, queue and scheduler included: its files live inside each container.

---

← [Production Image](Production-Image.md) | [Home](Home.md) | [Migrations](Migrations.md) →
