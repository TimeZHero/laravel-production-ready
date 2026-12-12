Three ways to run Laravel's scheduler in containers, and why this repo uses a long-lived `schedule:work` service.

Laravel's scheduler needs `php artisan schedule:run` invoked continuously. There are three ways to wire that up in Kubernetes/Convox, from least to most complex:

| Option                                                        | Mechanism                                                                   | Container cost                             | Complexity | Used by this repo |
| -------------------------------------------------------------- | ---------------------------------------------------------------------------- | ------------------------------------------- | ---------- | ------------------ |
| **Service running `schedule:work`**                           | One long-lived Process loops in-memory and forks `schedule:run` every minute | One container, boots once                   | Low        | ✅ default          |
| **Timer running `schedule:run`**                               | A Convox Timer (Kubernetes `CronJob`) boots a fresh container every minute  | One container boot per minute (1,440/day)   | Medium     | —                   |
| **One Timer per task, generated from `schedule:list`**         | Each scheduled task becomes its own `CronJob`, bypassing the scheduler entirely | One container boot per task, per occurrence | High       | —                   |

All three are viable. The service is what's configured in this repo's `convox.yml` because it's the cheapest and has the fewest moving parts.

Whichever option you use, schedule jobs, not synchronous work. A task should dispatch onto the queue (`Schedule::job(...)`) and return; the `queue` service runs it. A command that does the work itself holds the scheduler for as long as it runs.

Don't use `runInBackground()`. A timer's `schedule:run` exits immediately and the container takes the background process with it. Under `schedule:work`, a deploy stops the scheduler without waiting for that process.

## Option 1 — Service running `schedule:work` (default)

```yaml
scheduler:
  command: sh -c "php artisan schedule:list && exec php artisan schedule:work --whisper"
  internal: true
  termination:
    grace: 45
  resources:
    - db
    - redis
  scale:
    count: 1
    cpu: 120
    memory: 256
```

- `schedule:work` runs in the foreground and spawns `schedule:run` as a child process once a minute — this is also what makes sub-minute schedules (`everySecond()`, `everyTenSeconds()`, …) possible. A Timer-based approach can't go below one minute.
- No `singleton: true`. It stops the old Process before starting the new one, so a minute boundary falling in that gap is skipped for good — the scheduler has no catch-up. The default rolling update starts the new Process first, so both run briefly; `Schedule::alwaysOnOneServer()` (see [Application Safeguards](Application-Safeguards.md)) makes that overlap harmless by letting only one of them run each due task. `scale.count: 1` keeps it at one Process at rest.
- `--whisper` suppresses the "No scheduled commands are ready to run." line that `schedule:run` otherwise logs every single minute — most ticks have nothing due, and that line adds no value to a log aggregator.
- `schedule:work` also accepts `--run-output-file=<path>`, which redirects `schedule:run`'s output to a file instead of stdout. **Don't use it here** — this setup keeps all process output on stdout/stderr so container logs stay the single source of truth (see `LOG_CHANNEL=stderr`); writing to a file inside an ephemeral container just makes that output unreachable.
- The command prints `php artisan schedule:list` before starting, so the log shows which tasks this release scheduled and when each is next due. It prints each command's arguments too: pass secrets through config, not as task arguments. Convox splits `command` into arguments without a shell, hence the explicit `sh -c`; `exec` replaces the shell so `schedule:work` receives the stop signal itself.
- Sized smaller than the `queue` service; see [Sizing → Scheduler](Sizing.md#scheduler).

## Option 2 — Timer running `schedule:run`

```yaml
timers:
  scheduler:
    command: php artisan schedule:run
    schedule: "* * * * *"
    service: app
    concurrency: Forbid
```

- Convox v3 timers map to Kubernetes `CronJob`s and support `concurrency: Allow | Forbid | Replace`. `Forbid` is the one worth setting here — it stops a new `schedule:run` invocation from starting while the previous minute's is still finishing.
- No long-lived scheduler process exists, so this only makes sense if every scheduled task finishes well within a minute, and sub-minute schedules can't be used at all.
- Every tick pays a full container boot (framework bootstrap, cached config loading, etc.), 1,440 times a day, for a command that most of the time does nothing. Reasonable if the platform/billing model favors short-lived Jobs over an always-on Process, but strictly more expensive than Option 1 for the same outcome.

## Option 3 — One Timer per task, generated from `schedule:list`

`php artisan schedule:list --json` dumps every defined task with its resolved cron expression. That output can drive a build-time script that emits one Convox `timers:` entry per task, each invoking its command directly on its own schedule — bypassing `schedule:run`/`schedule:work` (and Laravel's own due-check) entirely.

This is the most complex option and only worth it for very large or heterogeneous schedules:

- Every task gets its own `CronJob`, independently visible (`kubectl get cronjobs`) and independently sized/resourced.
- The source of truth for cron expressions moves outside `routes/console.php` into generated `convox.yml` entries, which have to be regenerated and redeployed whenever the schedule changes — a schedule change becomes a deploy, not just code picked up by the next `schedule:work` tick.
- `onOneServer()` / `alwaysOnOneServer()` lose most of their purpose, since each task already gets one `Job` per schedule tick from Kubernetes — but `withoutOverlapping()` is still relevant for tasks whose own duration can exceed their interval.

Not implemented in this repo — documented here as the natural next step if Option 1 ever becomes a bottleneck.

---

← [Migrations](Migrations.md) | [Home](Home.md) · Laravel best practices | [Timeouts and Shutdown](Timeouts-and-Shutdown.md) →
