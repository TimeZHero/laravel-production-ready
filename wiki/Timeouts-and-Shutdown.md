Every time limit, from PHP to the orchestrator, nested so the inner one always fires first, and how deploys drain requests and jobs.

Every time limit here sits inside a longer one. When an inner limit is longer than the layer around it, the outer layer cuts the work off first: the user gets a generic gateway error instead of Laravel's, a deploy kills a request mid-way, or a job runs twice. When you change one value, re-check its neighbours.

## Web Requests

| Layer   | Setting                                              | Value |
| ------- | ---------------------------------------------------- | ----- |
| PHP     | `max_execution_time` (`confs/php.ini`)               | 40    |
| php-fpm | `request_terminate_timeout` (`confs/php-fpm.conf`)   | 45s   |
| Octane  | `max_execution_time` (your app's `config/octane.php`) | 30    |
| nginx   | `fastcgi_read_timeout` (nginx default)               | 60s   |
| Convox  | `timeout` on the `app` service (Convox default)      | 60    |

On Linux, `max_execution_time` only counts time spent running PHP code. A request waiting on the database or an HTTP call can outlive it, so `request_terminate_timeout` is the wall-clock limit that actually ends a php-fpm request. php-fpm checks it every 15 seconds (a third of the value), so a stuck request ends between 45 and 60 seconds, always before nginx gives up, and the php-fpm log names it. The Octane engines use Octane's own `max_execution_time` instead; nginx's `proxy_read_timeout` in front of them is 3600 to keep WebSockets open, so the Octane setting is the only request limit there.

To allow longer requests, raise these together, then raise the shutdown values below so a deploy still waits for them.

## App Shutdown

On a deploy or scale-down, Kubernetes runs the `preStop` hook, then sends SIGTERM, then sends SIGKILL once `termination.grace` has passed. The grace period counts from the start, `preStop` included.

```yaml
app:
  lifecycle:
    preStop: "sleep 5"
  termination:
    grace: 75
```

1. **`preStop: sleep 5`** — the pod keeps serving while the ingress stops routing to it. Without it, requests that arrive in the first seconds after SIGTERM hit a closed port and get a 502. Five seconds covers the ingress catching up in a normal cluster.
2. **SIGTERM** — supervisord stops nginx first, then the app server (programs stop in reverse `priority` order). nginx and php-fpm get `QUIT` (`stopsignal=QUIT`): they stop accepting connections and finish the requests already running. `TERM`, supervisord's default, makes both drop them. Octane keeps `TERM`, which it handles by draining its own server. `stopwaitsecs=65` is the most supervisord waits per program before SIGKILL: longer than the 60-second request limit, so a request is ended by its own limit (with Laravel's error), never by the shutdown.
3. **`termination.grace: 75`** — covers the 5-second sleep plus the 65 seconds supervisord may wait. nginx only finishes once its proxied requests do, so the app server behind it has nothing left to drain and stops at once.

The rule: request limit < `stopwaitsecs`, and `preStop` + `stopwaitsecs` < `termination.grace`.

**Deploy time.** The grace period is a ceiling, not a wait. An idle pod is gone about 5 seconds after the deploy starts replacing it (the sleep, then an immediate stop), and a pod in the middle of a request waits only for that request. With Convox's default `deployment.maximum: 200`, a full set of new pods starts beside the old ones and the old ones stop together, so on a normal deploy the shutdown adds those ~5 seconds once, not per pod. Only a request running close to the 60-second limit stretches it toward 75. Lower `stopwaitsecs`, `grace` and the request limits together if that ceiling is too high for you.

**FrankenPHP** has no supervisord. On SIGTERM, Octane asks Caddy to stop and exits right away, which kills requests still running ([laravel/octane#970](https://github.com/laravel/octane/issues/970)). The `preStop` sleep is what protects it: anything shorter than the sleep finishes before SIGTERM arrives. Requests longer than 5 seconds that are running when the pod stops are dropped; raise the sleep only if those matter, since it adds to every deploy.

## Queue Workers

| Setting             | Where                                                | Value |
| ------------------- | ---------------------------------------------------- | ----- |
| `--timeout`         | `queue` command in `convox.yml`                      | 60    |
| `termination.grace` | `queue` service in `convox.yml`                      | 70    |
| `retry_after`       | `config/queue.php` (Laravel default)                 | 90    |
| `--max-time`        | `queue` command in `convox.yml`                      | 86400 |

On SIGTERM, `queue:work` finishes the job it is running and then exits. These are Laravel's own defaults (`--timeout` 60, `retry_after` 90), so only the grace period needs setting.

- `termination.grace` must be longer than `--timeout`. Otherwise Kubernetes kills a job that Laravel would still let finish.
- `retry_after` is how long the queue waits before handing a reserved job to another worker. It must also be longer than `--timeout`, or a slow job runs twice at the same time. Raise it with `DB_QUEUE_RETRY_AFTER` / `REDIS_QUEUE_RETRY_AFTER` if you raise `--timeout`. On SQS the queue's visibility timeout plays this role and is set on the queue itself.
- A job's own `$timeout` property overrides `--timeout`; keep it inside the same limits.

Like the app, the grace period is a ceiling: an idle worker exits immediately, and a deploy waits at most for the job in progress, 60 seconds in the worst case.

`--max-time=86400` recycles the process without interrupting a running job. After that job finishes, or after an idle sleep, the worker checks the clock. Past the limit it returns exit code 0. `start-container.sh` `exec`s the command, so that process is PID 1: the container stops, and Convox starts a new one, which runs `optimize` again and then `queue:work`. Jobs waiting in the broker stay there.

That restart is the useful part. `queue:work` keeps the framework loaded for the life of the process, and PHP does not reliably hand memory back to the OS. `--memory` covers a worker that grows, `--max-time` one that would otherwise live until the next deploy. A day is long enough that the boot gap is rare. Replicas from the same deploy share a start time, so they reach the limit together; the sample runs one, so that is a single gap of one container boot.

**No `--max-jobs`.** Kubernetes waits before restarting a container that ran for less than 10 minutes, even one that exited cleanly: 10 seconds, then 20, up to 5 minutes. A busy worker reaches 1,000 quick jobs in less than that, so it would spend most of its time waiting to restart while jobs pile up.

**Retries.** `--tries=3` retries a failed job at once, so a short outage of an API can use up all three. Set a delay where it matters, in the job: `#[Backoff([5, 30])]` (`Illuminate\Queue\Attributes\Backoff`), the `$backoff` property or a `backoff()` method. To give every job a default, add `--backoff=5,30` to the command: a job's own value always wins over it.

**Memory** is sized in [Sizing → Queue Workers](Sizing.md#queue-workers).

The worker logs why it stops (`Worker STOPPED Maximum run time exceeded`, `Memory limit exceeded`, …), so each restart explains itself in the container logs.

`--timeout` is the other clock: an alarm around the current job. On Laravel 13 that alarm kills the worker (exit 1) after marking the job failed, and Convox restarts the container the same way. The 70-second grace period and the 90-second `retry_after` sit outside that 60 seconds, so a deploy can still finish the job and a second worker does not start it early.

The scheduler keeps `grace: 45`: its tasks should dispatch jobs and return (see [Scheduler](Scheduler.md)), so it never has long work to finish.

**Jobs longer than the grace period** should stop early instead of raising the grace period to match. Implement `Interruptible` (Laravel 13.7+): when the worker receives SIGTERM it calls `interrupted()` on the running job. The call is cooperative: the job sets a flag, its loop checks it, and it releases itself back onto the queue so the next worker continues from the saved progress.

```php
use Illuminate\Contracts\Queue\Interruptible;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;

class ImportUsers implements ShouldQueue, Interruptible
{
    use Queueable;

    private bool $interrupted = false;

    public function handle(): void
    {
        foreach ($this->pendingRows() as $row) {
            if ($this->interrupted) {
                $this->release();

                return;
            }

            $this->import($row);
        }
    }

    public function interrupted(int $signal): void
    {
        $this->interrupted = true;
    }
}
```

A release counts as an attempt against `--tries`. `queue:restart` never calls `interrupted()` (it lets the current job finish), and `queue:work --once` installs no signal handlers at all; on Convox every deploy sends SIGTERM to the worker daemon, which is the case this covers.

---

← [Scheduler](Scheduler.md) | [Home](Home.md) · Laravel best practices | [Sizing](Sizing.md) →
