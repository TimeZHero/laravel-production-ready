A request or a job gets 128 MB. PHP should stop a runaway one, with a readable error, before Kubernetes kills the whole container without any.

## Defaults

| Service | CPU (1000 = one core) | Memory (MB) | Containers |
| --- | --- | --- | --- |
| `app` | 250 | 1024 | 2–30, by CPU (70%) and memory (90%) |
| `queue` | 250 | 320 | 0–1, started by the first job |
| `scheduler` | 120 | 256 | 1 |

`scale.memory` is both what the container reserves and its limit.

## Web (`app`)

Measure the container's memory under load (`docker stats`, `kubectl top pod`) and divide it by the busy workers. Then set:

| Engine | Setting | Rule |
| --- | --- | --- |
| PHP-FPM | `pm.max_children` in `confs/php-fpm.conf` | (`scale.memory` − 192) ÷ memory of a request |
| Octane | `--workers` ([how](Engines.md#octane-workers)) | workers × memory of a worker must fit in `scale.memory` |

The default `pm.max_children = 50` is more than 1024 MB can hold if every request is heavy. To absorb more traffic, add containers rather than workers.

## Queue Workers

To change the memory of a job, change all three values in the `queue` service:

| Setting | Rule | 128 MB jobs | 512 MB jobs |
| --- | --- | --- | --- |
| `--memory` | job | `128` | `512` |
| `PHP_MEMORY_LIMIT` | 2 × job | `256M` | `1024M` |
| `scale.memory` | 2 × job + 64 | `320` | `1088` |

The worker restarts between jobs once it holds more than `--memory`. PHP's limit is double so that a job starting just below it still has its full share.

**Only a few heavy jobs?** Copy the service as `queue-heavy` with the larger values and `--queue=heavy`, and send them there with `->onQueue('heavy')`. On SQS, create that queue too, name it in both places and change `queueURL` in the copy.

## Scheduler

256 MB is enough as long as tasks [dispatch jobs](Scheduler.md) instead of doing the work.

## Good to Know

- **Octane starts too many workers by default:** it counts the server's CPUs, not the container's.
- **PHP-FPM keeps one extra worker for `/up`**, so a busy container is not restarted. Octane can't: there the probes wait in line with the requests.
- **FrankenPHP needs no `GOMEMLIMIT`**: it follows `scale.memory` by itself.

---

← [Timeouts and Shutdown](Timeouts-and-Shutdown.md) | [Home](Home.md) | [Security Context](Security-Context.md) →
