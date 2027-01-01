What this repo's [`convox.yml`](https://github.com/TimeZHero/laravel-production-ready/blob/main/convox.yml) runs, and where each Convox-specific setting is explained. The best-practices pages apply on any platform; this path covers what Convox adds on top.

## Services

One image runs as three services. Each picks its role through its command and states its own migration policy (see [Container Startup](Container-Startup.md)).

| Service | Command | Scale | Details |
| --- | --- | --- | --- |
| `app` | the image's `CMD` (web server on port 8080) | 2–30, autoscaled on CPU and memory. Two, so losing a node does not take the app down | [Timeouts and Shutdown](Timeouts-and-Shutdown.md), [Sizing](Sizing.md#web-app) |
| `queue` | `php artisan queue:work …` | 0–1, woken by KEDA on the first SQS message | [Queue on SQS](Queue-on-SQS.md), [Sizing](Sizing.md#queue-workers) |
| `scheduler` | `php artisan schedule:work --whisper` | 1 | [Scheduler](Scheduler.md) |

Every service shares the same hardened `securityContext` and writable volumes, declared once under `x-shared` (see [Security Context](Security-Context.md)).

## Resources

| Resource | Type | Notes |
| --- | --- | --- |
| `db` | `mariadb`, version `12` (the 12.3 LTS) | `storage: 2` GiB volume (Convox default 10). Zonal disk: the rack needs a node in its zone |
| `redis` | `redis` template running `valkey/valkey:9` | Always one replica, no volume: when its node goes, so do Redis and its data. See [Redis](Redis.md#when-redis-goes-down) |

`type` picks Convox's template (objects, port, connection variables such as `DB_URL` and `REDIS_URL`); `image` only swaps the container. Convox recommends containerized resources for development and staging: for production use the managed `rds-*` and `elasticache-*` types. A containerized resource runs one replica and Convox has no option for more, so a lost node takes it down until Kubernetes starts it elsewhere (about five minutes by default).

## Deploying

Pass the build args with `convox deploy` (see [Environment Variables](Environment-Variables.md)). `convox deploy` exits non-zero when Convox rolls the release back (see [Deploy Failure Detection](Deploy-Failure-Detection.md)).

## Once per Rack and App

- **Rack:** apply the settings in [`rack.json`](https://github.com/TimeZHero/laravel-production-ready/blob/main/rack.json), reading [Rack Parameters](Rack-Parameters.md) first: some recreate the load balancer or replace nodes.
- **App:** `convox apps params set EnvironmentScope=service -a <app>` (see [Environment Scope](Environment-Scope.md)). App parameters live on the app, not in any file.
- **Per environment, outside Convox:** the SQS queue and its IAM permissions ([Queue on SQS](Queue-on-SQS.md)), and an IAM policy for S3 if you use [AWS Pod Identity](AWS-Pod-Identity.md).

---

[Home](Home.md) · Deploying on Convox | [Rack Parameters](Rack-Parameters.md) →
