A broken release is rolled back in seconds to minutes, instead of hanging for 50 minutes. `rack.json` and `convox.yml` already turn it on (rack 3.25.5 or newer).

## When a Release Is Rolled Back

| Problem | Caught by | After about |
| --- | --- | --- |
| The app crashes at start: failed migration, missing variable | `deploy_crash_restart_limit: 1` | 30 seconds |
| The app starts but never answers `/up` | `startupProbe`, then the limit above | 5 minutes |
| The container never starts: no server, missing image | `deploy_progress_deadline: 300` | 5 minutes |

To see why:

```bash
convox deploy-debug -a <app>
```

## What the App Must Do

- **Start and migrate within about two minutes**, which leaves about one for migrations. Otherwise see [long migrations](Migrations.md#long-migrations).
- **Keep the database compatible with the previous release**, which a rollback brings back. Otherwise see [breaking migrations](Migrations.md#breaking-migrations).

## Change the Limits

Per service, in `convox.yml`. It wins over the rack:

```yaml
deployment:
  progressDeadline: 600
  crashRestartLimit: -1
```

`-1` turns the crash limit off. On a rack without the two parameters, set these on every service.

## Good to Know

- **A slow rack can cause a rollback:** the 5 minutes include waiting for a new server, usually 1 to 3.
- **So can a worker over its memory limit,** if it restarts twice during the deploy.

---

← [Queue on SQS](Queue-on-SQS.md) | [Home](Home.md) | [Development Environments](Development-Environments.md) →
