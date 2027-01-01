## Setup

Containers migrate when they start. Set who does it with `RUN_MIGRATIONS`, as `convox.yml` already does:

| Service | Value | Effect |
| --- | --- | --- |
| `app` | `true` | Migrates. With several containers, one migrates and the others wait |
| `queue`, `scheduler` | `wait` | Start once nothing is pending |

All pending migrations together must finish within about a minute. For longer ones, see below.

## Long Migrations

Run them before the deploy, on the new release. The same steps work to always migrate from CI:

1. Build without deploying, with the same [build arguments](Environment-Variables.md#build-arguments) as `convox deploy`. It prints the new release's ID:

   ```bash
   convox build -a <app> --build-args "ENGINE=roadrunner"
   ```

2. Migrate:

   ```bash
   convox run app -a <app> --release <release> --use-service-volume php artisan migrate --force
   ```

3. Deploy:

   ```bash
   convox releases promote <release> -a <app>
   ```

Keep `RUN_MIGRATIONS=true` on `app`. With `wait`, step 2 waits for itself forever.

## Breaking Migrations

The old release keeps serving while the new one migrates. If the migration changes data the old code uses, close the app first:

```bash
convox run app --use-service-volume php artisan down --render="errors::503"
# deploy the release that contains the migration
convox run app --use-service-volume php artisan up
```

- This also pauses the queue and the scheduler, on every container.
- `--render` saves the page before the migration starts, so it can't break halfway. You can pass your own view.
- Run `up` only once the new release is serving.

## Stuck Lock

If a container is killed while it migrates, its lock stays for an hour. Until then, every deploy with new migrations fails after about five minutes. The release already running is not affected.

Release it from a running container:

```bash
convox exec <app-pid> php artisan tinker --execute="Cache::lock('framework/command-migrate')->forceRelease()"
```

Not with `convox run app`, which waits for the same lock.

## Good to Know

- **`convox run app` migrates too**, before running your command. `convox exec` doesn't.
- **`wait` never ends if nothing migrates.** The container's log lists what is pending.
- **On an empty database, two containers can migrate at once.** One fails, restarts and continues. If creating the schema takes more than about 10 seconds, deploy the first release with `count: 1`.
- **The last `RUNNING` line in the log** is the migration that hung or was killed.

---

← [Container Startup](Container-Startup.md) | [Home](Home.md) | [Scheduler](Scheduler.md) →
