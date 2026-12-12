Roll a broken release back in seconds instead of waiting for the rollout to time out.

Without help, a broken release on Convox hangs for 50 minutes before the rollout times out: Kubernetes restarts the crashing containers with growing delays and nothing gives up. [`rack.json`](https://github.com/TimeZHero/laravel-production-ready/blob/main/rack.json) turns on Convox's failure detection (rack 3.25.5+) for every app on the rack:

```json
"deploy_progress_deadline": "300",
"deploy_crash_restart_limit": "1"
```

An app that needs other values sets them per service in its `convox.yml`, which wins over the rack:

```yaml
deployment:
  progressDeadline: 600
  crashRestartLimit: -1
```

`-1` turns the restart limit off for that service; `0` (or no key) inherits the rack value.

- **`deploy_crash_restart_limit: 1`** — Convox rolls back once a container of the new release restarts a second time. Kubernetes waits 10 seconds before the first restart and 20 before the second, so a release that crashes on boot (a failed migration, a missing env var, a fatal in a service provider) is rolled back about 30 seconds plus two boots in. The count is per pod (the highest container count in it), and only pods of the current rollout count. One restart is allowed because Kubernetes always restarts, and a single boot can fail for a reason that is not the release: the database or Redis unreachable for a moment, a node going away.
- **`deploy_progress_deadline: 300`** — Convox rolls back when no new pod has become ready for five minutes. Its clock starts at pod creation, so it also covers waiting for a node and pulling the image. It catches what neither crashes nor reaches the startup probe: a pod that is never scheduled, an image that cannot be pulled. Crashes do not wait for it: the restart limit rolls them back in about 30 seconds.
- **`startupProbe`** on `app` — `/up` every 5 seconds for about 125 seconds from container start. Readiness and liveness only start once it passes, so liveness no longer kills a container in the middle of a migration. This is the boot-time migration limit: a boot that hangs (a migration stuck on a table lock, an app that never answers `/up`) is killed, restarted once, killed again, and rolled back by the restart limit after about five minutes.

`convox deploy` exits non-zero when Convox rolls back, so the pipeline fails with it; `convox deploy-debug -a <app>` shows why.

What this requires of the app:

- **Migrations finish in about a minute and a half.** Entrypoint, migration and the first healthy `/up` must fit in the startup probe's ~125 seconds, counted from container start. A longer migration is killed partway (and leaves a stale lock, see [Migrations](Migrations.md)), so run it with `convox run` before the deploy, or raise the probe's `failureThreshold` for that release.
- **Waiting replicas do not restart.** The entrypoint waits for the migration lock instead of exiting (see [Migrations](Migrations.md)). An entrypoint that exits on a busy lock trips the restart limit on any migration longer than about 30 seconds.
- **The schema stays compatible with the previous release.** A rollback after a successful migration runs the old code on the new schema. Migrations that only add are safe; the ones that are not take the maintenance window in [Migrations](Migrations.md).

Caveats:

- The progress deadline also counts time a pod waits for a node. A deploy that needs the cluster to add a node (the new pods start beside the old ones, `deployment.maximum: 200`) usually gets one in one to three minutes, plus the image pull. Five minutes leaves room for that; a rack that is slower to scale needs a higher value.
- `queue:work` exits, and so restarts, on `--max-jobs` and `--max-time`. Two such recycles in one pod before the rollout ends would read as a crash; at 1,000 jobs per recycle that takes a very busy queue.
- On a rack without these parameters the checks are off: set the `deployment` keys above in `convox.yml` instead.

---

← [Queue on SQS](Queue-on-SQS.md) | [Home](Home.md) · Deploying on Convox
