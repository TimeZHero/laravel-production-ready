How containers run migrations at boot without racing each other, and how to take a maintenance window for breaking ones.

```sh
if [ "${RUN_MIGRATIONS:-true}" = "true" ]; then
    pending=0
    php artisan migrate:status --pending=2 || pending=$?
    case "$pending" in
        0)
            ;;
        2)
            until php artisan migrate --force --isolated=75 -v; do
                status=$?
                [ "$status" -eq 75 ] || exit "$status"
                sleep 2
            done
            ;;
        *)
            php artisan migrate --force -v
            ;;
    esac
elif [ "${RUN_MIGRATIONS:-true}" = "wait" ]; then
    until php artisan migrate:status --pending=2; do
        sleep 5
    done
fi
```

`migrate:status --pending=2` decides which of three paths a container takes. It exits `0` when nothing is pending, with the value you pass (`2`) when migrations are pending, and `1` when the `migrations` table does not exist. Its output (`No pending migrations`, or the list of pending ones) stays in the container log.

- **Nothing pending (`0`)** — the container boots without running `migrate` and without touching the lock. This is every boot except the first ones of a release that brings migrations: autoscaling, node rotation, an evicted pod, a deploy with no new migrations.
- **Pending (`2`)** — `migrate --isolated` runs, so concurrently booting containers don't migrate at the same time (details below).
- **No `migrations` table (`1`)** — a plain, unlocked `migrate` bootstraps the schema (details below).

Services that must not migrate set `RUN_MIGRATIONS=wait`: `queue` and `scheduler` check every 5 seconds and start only when nothing is pending, so new jobs never run on the old schema. Kubernetes stops the old worker as soon as the new one is up, waiting included, so jobs stay in the queue while the migration runs. If you migrate from CI and nowhere else, `wait` still works; if nothing ever migrates, the worker waits forever and its log lists what is pending.

Both `migrate` calls run with `-v`. From Laravel 13.46 each migration gets a `RUNNING` line as it starts and a second line with its duration and `DONE` or `FAIL` when it ends. Without it the log shows a migration only once it has finished, so a migration that hangs until the startup probe kills it leaves no trace of which one it was. `-v` also prints the exception trace of a failed migration. On older releases it only adds that trace.

`--isolated` takes a cache lock. The container that loses the lock **skips** the migration and exits with the value you pass. A bare `--isolated` exits `0`, and that container would boot against a database still mid-migration.

`75` is returned only when another container holds the lock, so the entrypoint waits and tries again every 2 seconds. When the winner finishes, the next attempt takes the lock, finds nothing pending, and the container boots. Waiting matters on Convox: an exit is a container restart, and the crash restart limit (see [Deploy Failure Detection](Deploy-Failure-Detection.md)) would read the restarts of every replica waiting out a long migration as a crash loop and roll the deploy back. Any other non-zero status (a failed migration, an unreachable database or cache store, which throw and exit `1`) stops the boot at once. There is no fallback to an unlocked `migrate`: retrying a failed migration without the lock is worse than a crash.

The wait has no limit of its own: the orchestrator sets it. On Convox the startup probe ends it.

**Known limitation: a stale lock blocks releases that migrate, for up to an hour.** A migration that throws releases the lock (Laravel's `finally`), so an ordinary failure rolls back in about 30 seconds and the next deploy starts clean. The lock is left behind only when the process dies without reaching that `finally`:

- the container is killed: OOMKill, node loss, the startup probe killing a migration that runs past its ~125 seconds, or a rollback stopping a migration in progress;
- PHP dies on a fatal error, for example `memory_limit` exhausted by a data migration.

Until the lock expires, one hour later (Laravel's default for `--isolated`), every container that has migrations pending waits on it, and each such deploy fails within about five minutes. Containers with nothing pending skip the lock, so the release that is serving keeps scaling, and a deploy without new migrations still goes through. Shortening the lifetime means overriding the framework's `migrate` command (`isolationLockExpiresAt()`), which was rejected as too invasive. Release it by hand from a pod that is already serving (`convox exec` skips the entrypoint; `convox run app` would wait on the same lock):

```bash
convox exec <app-pid> php artisan tinker --execute="Cache::lock('framework/command-migrate')->forceRelease()"
```

The unlocked path exists for one narrow case: a brand-new database has no `migrations` table yet, so there is also nothing for `--isolated` to lock against — taking the lock itself fails, regardless of cache store. The entrypoint then runs a plain `migrate --force`, bootstrapping the schema (including the `cache`/`cache_locks` tables, if `CACHE_STORE=database`) in one unlocked pass. Every later boot finds the table and takes one of the other two paths. This keeps first boot zero-config for local dev and fresh deploys alike, with two caveats:

- If the very first deploy starts with more than one replica, both can see the same missing table and race. The one that fails to create the `migrations` table exits, restarts once about 10 seconds later and continues normally (verified). If creating your schema takes longer than that, deploy the first release with `count: 1`.
- An exception (an unreachable database, for one) also exits `1`, so it takes the unlocked path too. Usually the `migrate` that follows fails the same way and stops the boot. Only a database that drops for the status check and is back for the `migrate`, while another container migrates under the lock, lets two migrations run at once. That window is accepted.

Running migrations at container start keeps this repo dependency-free, but every booting app container checks for them, and a migration has to finish inside the startup probe's budget (about two minutes from container start). Run a longer one before the deploy with `convox run`, or raise the probe's `failureThreshold` for that release. For stricter control, run them once per release from CI (`convox build` → `convox run app --use-service-volume php artisan migrate --force` → `convox releases promote`) and set `RUN_MIGRATIONS=wait` for every service.

A normal deploy migrates while the previous release is still serving. That overlap is fine when the migration only adds something the old code ignores. When the migration rewrites data the old code is still reading or writing, take the application down first and bring it back once the new release is the one serving:

```bash
convox run app --use-service-volume php artisan down --render="errors::503"
# deploy the release that contains the migration
convox run app --use-service-volume php artisan up
```

`convox.yml` sets `APP_MAINTENANCE_DRIVER=cache` and leaves `APP_MAINTENANCE_STORE` empty, so the flag lives on `CACHE_STORE`. One `down` and one `up` cover every app, queue, and scheduler container.

`--render` renders the view once, at the moment you run `down`, and stores the HTML. Later requests return that HTML. The view is not rendered again while the migration is changing the schema, which is when rendering it fails and the visitor gets a broken error page instead of the maintenance page. Pass `errors::503` — `resources/views/errors/503.blade.php` when that file exists, Laravel's own 503 view otherwise — or the view you designed for maintenance mode.

`--render` works on the read-only root. The view compiles into `storage/`, which is a writable volume, and the HTML is stored in the cache with the flag. `down` also writes `storage/framework/maintenance.php` inside the one-off container, which is why it needs `--use-service-volume`. That file does nothing with the cache driver.

Run `down` on the release that is currently serving, before the migration starts, so the view is rendered by code that still matches the database. Run `up` only after the new release is handling traffic.

While the flag is up, `queue:work` stops taking new jobs (a job already running finishes) and the scheduler skips tasks that are not marked `evenInMaintenanceMode()`. `/up` stays reachable, so the probes in `convox.yml` do not replace pods for being down.

---

← [Container Startup](Container-Startup.md) | [Home](Home.md) · Laravel best practices | [Scheduler](Scheduler.md) →
