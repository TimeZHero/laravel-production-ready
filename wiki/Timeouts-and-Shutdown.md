Each limit must be longer than the one inside it. Otherwise requests are cut off with a gateway error, and jobs run twice. The defaults are already in order: use this page to change them.

## Web Requests

From the inside out:

| Layer | Setting | Seconds |
| --- | --- | --- |
| PHP, CPU time only | `max_execution_time` in `confs/php.ini` | 40 |
| PHP-FPM | `request_terminate_timeout` in `confs/php-fpm.conf` | 45 |
| Octane | `max_execution_time` in `config/octane.php` | 30 |
| nginx | `fastcgi_read_timeout`, PHP-FPM only | 60 |
| Convox | `timeout` on `app` | 60 |

- To allow longer requests, raise these, then the [shutdown](#app-shutdown) values.
- The last two are defaults, not written anywhere: add them to `confs/nginx/php-fpm.conf` and `convox.yml`.
- PHP-FPM can take up to a third longer than its value to stop a request: 45 means between 45 and 60. Keep the longer one within nginx's.

## App Shutdown

On a deploy, old containers finish the requests they are serving:

| Setting | Where | Seconds | Rule |
| --- | --- | --- | --- |
| `preStop: "sleep 5"` | `app` in `convox.yml` | 5 | Time for the router to stop sending requests. Without it, some get a 502 |
| `stopwaitsecs` | `confs/supervisor.d/` | 65 | Longer than the longest request |
| `termination.grace` | `app` in `convox.yml` | 75 | Longer than the two above together |

These are maximums: an idle container stops in about 5 seconds.

**FrankenPHP** drops requests still running after the `preStop` sleep ([laravel/octane#970](https://github.com/laravel/octane/issues/970)). Raise the sleep if yours take longer. It adds to every deploy.

## Queue Workers

| Setting | Where | Seconds | Rule |
| --- | --- | --- | --- |
| `--timeout` | `queue` command | 60 | The longest job |
| `termination.grace` | `queue` in `convox.yml` | 70 | Longer than `--timeout`, or deploys kill running jobs |
| `retry_after` | `config/queue.php` | 90 | Longer than `--timeout`, or slow jobs run twice. On SQS it is the queue's visibility timeout |

A job's own `$timeout` wins over `--timeout`. If it is longer than these, see below.

## Long Jobs

1. Set the job's `$timeout` to its real length, and `retry_after` (or the SQS visibility timeout) above it.
2. Don't raise the grace period: let the job stop early and continue later. On a deploy Laravel calls `interrupted()`, and the job puts itself back in the queue:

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

Each release counts toward `--tries`.

## Good to Know

- **Failed jobs are retried at once**, so a short outage can use up all three tries. Add a delay with `#[Backoff([5, 30])]` on the job, or `--backoff=5,30` for all of them.
- **Don't add `--max-jobs`:** Kubernetes waits up to 5 minutes before restarting a container that stops often, so a busy worker would leave jobs waiting.
- **The worker restarts once a day** (`--max-time=86400`), between jobs, to free memory. The log says why it stopped.

---

← [Scheduler](Scheduler.md) | [Home](Home.md) | [Sizing](Sizing.md) →
