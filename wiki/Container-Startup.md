What the entrypoint does before the server starts, and why it never clears caches.

`scripts/start-container.sh` is the entrypoint for every image. In the development image (`DEV_SETUP=true`) it installs missing dependencies and links `public/storage`. Everywhere it runs migrations when `RUN_MIGRATIONS=true`, in production it warms the caches, then it prints `php artisan about` (environment, cache state, drivers) before handing off to the image's `CMD`. The `scheduler` service also prints its task list, from its own command (see [Scheduler](Scheduler.md)). The Dockerfiles default `RUN_MIGRATIONS=true`, preserving ordinary Docker and Sail behavior. The Convox example makes the policy explicit: `app` enables it; `queue` and `scheduler` set it to `wait`, so they start once nothing is pending.

## Caches

`php artisan optimize` runs in production for every role. It writes `bootstrap/cache/*.php` on the container's **own** filesystem — it has nothing to do with `CACHE_STORE`, so there is no shared state to inherit and every app, queue, and scheduler container has to run it for itself.

`optimize:clear` is deliberately **not** run first. It includes `cache:clear`, and for the Redis store that is a `FLUSHDB` on the cache connection, not a prefix-aware delete — every booting pod would wipe the whole logical Redis database mid-rollout. Freshly written caches don't need clearing anyway, since the container starts with an empty `bootstrap/cache`.

> Stock Laravel keeps cache on the `cache` Redis connection (`REDIS_CACHE_DB=1`) and locks on `default` (`REDIS_DB=0`), which limits the blast radius. ElastiCache with cluster mode enabled only has database `0` (Valkey 9 can enable more, but only if `cluster-databases` was set when the cluster was created). On that setup a `cache:clear` also takes sessions, queued jobs and locks.

---

← [Environment Variables](Environment-Variables.md) | [Home](Home.md) · Laravel best practices | [Migrations](Migrations.md) →
