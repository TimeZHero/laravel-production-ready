CPU and memory for each process type, so PHP stops a runaway request or job before the kernel kills the pod.

Developers assume a request or a job gets 128 MB, PHP's `memory_limit`. Sizing keeps that promise with the smallest pods that can hold it.

## How Convox Applies Limits

`scale.cpu` and `scale.memory` are what Kubernetes reserves on a node for each Process. `scale.limit.memory` defaults to `scale.memory`, so the reservation is also the hard ceiling. A process that crosses it is OOM-killed: SIGKILL, no PHP error in the logs, and whatever it was doing is lost. An oversized value is not safer either; it reserves node memory nothing uses.

The rule for every service: **PHP must hit its own `memory_limit` before the pod hits `scale.memory`.** Then a runaway request or job fails with `Allowed memory size exhausted`, which says what happened, instead of a silent OOMKill.

| Service     | `scale.cpu` | `scale.memory` | Count          | Sized for                                             |
| ----------- | ----------- | -------------- | -------------- | ----------------------------------------------------- |
| `app`       | 250         | 1024           | 1–30, autoscaled on CPU 70% / memory 90% | Concurrent requests (FPM children or Octane workers) |
| `queue`     | 250         | 320            | 0–1, KEDA wakes it on the first SQS message | One worker, one job at a time |
| `scheduler` | 120         | 256            | 1              | `schedule:work` plus one `schedule:run` child         |

## What a PHP Process Costs

Measured on these images with a fresh Laravel app:

- An idle `queue:work` uses about 55 MB of container memory.
- A process holding about 240 MB of PHP heap uses 252 MiB of container memory on Alpine and 270 MiB on FrankenPHP (Debian). The difference, about 10–30 MB, is the PHP runtime (binary, extensions, libraries), which `memory_limit` does not count.

So a pod needs the PHP limit of everything running in it, plus 64 MB per PHP process as runtime headroom. Real apps load more code than a fresh install; measure yours with `kubectl top pod` or `docker stats` under load and adjust.

## Web (`app`)

Memory scales with how many requests run at once, not with the limit of one:

- **PHP-FPM** — worst case is `pm.max_children` × `memory_limit`, plus OPcache's shared memory (`opcache.memory_consumption`, 128 MB) and nginx. The stock `pm.max_children = 50` is a ceiling for a large server: 50 × 128 MB is far above a 1024 MB pod. Real requests rarely use their whole limit, so size from the measured average: `pm.max_children` ≈ (`scale.memory` − 128 − 64) ÷ average request memory. Too many children against 250 CPU units also queue on CPU, so autoscaling (more pods) is the better way to absorb load than more children per pod.
- **PHP-FPM's reserved worker** — one more PHP process (`[health]` in `confs/php-fpm.conf`) answers the `/up` probes, so a pod whose workers are all busy is not restarted. Requests through the ingress never use it. Octane has no such separation: there the probes queue with the other requests.
- **Octane (RoadRunner, Swoole, FrankenPHP)** — each worker keeps the booted app in memory, so the pod needs workers × per-worker memory. Octane's default worker count follows the host's CPUs, not the pod's, so on a large node it starts far more workers than the pod can hold. Set the count explicitly with `--workers` through `OCTANE_OPTIONS` (see [Swoole](Engines.md#swoole)), declared in the `app` service's `environment:` (see [Environment Scope](Environment-Scope.md)).
- **FrankenPHP** — `GOMEMLIMIT` needs no setting. Caddy's `run` command, which Octane starts, sets it to 90% of the container's memory limit, so it follows `scale.memory`. A `GOMEMLIMIT` you set yourself wins. `php artisan` commands run through `frankenphp php-cli` and get no limit, which is fine: PHP's own memory is not Go heap.

## Queue Workers

A job gets 128 MB, the same as a web request. Three settings in the `queue` service make that true, all derived from that one budget:

| Setting            | Rule            | Value | Why                                                                                    |
| ------------------ | --------------- | ----- | -------------------------------------------------------------------------------------- |
| `--memory`         | budget          | 128   | The worker restarts between jobs once it holds more than this                          |
| `PHP_MEMORY_LIMIT` | 2 × budget      | 256M  | A job starts below 128 MB, so it always has another 128 MB before PHP stops it          |
| `scale.memory`     | 2 × budget + 64 | 320   | The PHP limit plus the runtime, so PHP stops a runaway job before the pod is OOM-killed |

- **Why two limits.** `--memory` is checked after each job: past it, the worker exits cleanly (code 12) without starting the next one, and the container restarts. `memory_limit` is enforced during the job: past it, PHP aborts the job halfway, and the job is retried after `retry_after`. With both at 128, the first could never fire, so a leaking worker would always end the second way.
- **Checked.** Section F7 of the verify skill fills a worker's 256M PHP limit inside a 320 MB container and expects PHP, not the kernel, to stop it.
- **Changing the budget.** Edit the three values in the `queue` service together. For 512 MB jobs: `--memory=512`, `PHP_MEMORY_LIMIT=1024M`, `scale.memory: 1088`. No single variable can drive all three: PHP's ini has no arithmetic and Convox `scale` does not read environment variables.
- **Only some jobs are heavy.** Don't raise every worker. Copy the `queue` service as `queue-heavy`, give it the larger budget and `--queue=heavy`, and send those jobs there with `->onQueue('heavy')`. Ordinary jobs keep the small pods.

## Scheduler

`schedule:work` stays small and starts one `schedule:run` child per minute under the default 128M limit. The child at its limit, the idle parent and two PHP runtimes come to roughly 220 MB, under 256. That only holds while tasks dispatch jobs instead of doing the work themselves (see [Scheduler](Scheduler.md)). A task that needs more memory belongs on the queue, not in a bigger scheduler.

---

← [Timeouts and Shutdown](Timeouts-and-Shutdown.md) | [Home](Home.md) · Laravel best practices | [Redis](Redis.md) →
