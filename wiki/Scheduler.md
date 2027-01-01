## Setup

The `scheduler` service in `convox.yml` runs `schedule:work`. Two things are up to the app:

- **Schedule jobs, not long work:** `Schedule::job(...)` hands it to the `queue` service, which has the memory and the time for it.
- **Add `Schedule::alwaysOnOneServer()`** from [Application Safeguards](Application-Safeguards.md). Two schedulers run together for a moment on every deploy.

## Good to Know

- **Don't use `runInBackground()`:** a deploy kills the task without waiting for it.
- **Don't pass secrets as task arguments:** the task list is printed in the log at every start. Use config.
- **Don't add `singleton: true`:** it stops the old scheduler before starting the new one, and tasks due in between are lost.
- **Don't use `--run-output-file`:** it takes the output out of the container logs.

## Alternatives

| Option | Cost | Limits |
| --- | --- | --- |
| **`schedule:work` service** (used here) | One small container, always on | None |
| Timer running `schedule:run` | A container start every minute | No tasks more frequent than a minute. Each run must end within the minute |
| One timer per task, generated from `schedule:list --json` | A container start per task | Changing a schedule means regenerating `convox.yml`. Worth it only for very large schedules |

The first timer option looks like this:

```yaml
timers:
  scheduler:
    command: php artisan schedule:run
    schedule: "* * * * *"
    service: app
    concurrency: Forbid
```

---

← [Migrations](Migrations.md) | [Home](Home.md) | [Timeouts and Shutdown](Timeouts-and-Shutdown.md) →
