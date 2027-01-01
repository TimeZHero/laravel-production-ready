## Once per Rack

- **New rack:** install it with the settings in [`rack.json`](https://github.com/TimeZHero/laravel-production-ready/blob/main/rack.json):

  ```bash
  convox rack install aws <rack> region=eu-west-1 $(jq -r 'to_entries[] | "\(.key)=\(.value)"' rack.json)
  ```

- **Rack already in use:** follow [Rack Parameters](Rack-Parameters.md). Some settings cause downtime.

## Once per App

1. Create it:

   ```bash
   convox apps create <app> -r <rack>
   ```

2. In `convox.yml`, set `APP_NAME`, remove the variables you don't use and declare the ones that are missing. Then turn on [Environment Scope](Environment-Scope.md).
3. In production, replace `db` and `redis` with managed ones (`rds-*`, `elasticache-*`). The sample's run as a single container each.
4. Create the queue: [Queue on SQS](Queue-on-SQS.md).
5. Generate the app key:

   ```bash
   php artisan key:generate --show
   ```

6. Set every variable that has no value in `convox.yml`, or the deploy is refused:

   ```bash
   convox env set APP_DOMAIN=<domain> APP_KEY=<key> DB_CONNECTION=mariadb CACHE_STORE=redis -a <app>
   ```

   The same for `AWS_*`, unless you use [AWS Pod Identity](AWS-Pod-Identity.md) for the keys.
7. Point the domain at the `Router` address shown by `convox rack`.

## Every Deploy

Run `convox deploy` with the [build arguments](Environment-Variables.md#build-arguments). It fails if Convox [rolls the release back](Deploy-Failure-Detection.md).

## What Runs

| Service | Runs | Containers |
| --- | --- | --- |
| `app` | The web server, on port 8080 | 2–30 |
| `queue` | `queue:work` | 0–1 |
| `scheduler` | `schedule:work` | 1 |

## Good to Know

- **The sample `db` has a 2 GB disk** tied to one availability zone: the rack needs a server there.
- **The sample `redis` runs Valkey.** `type` decides the connection variables, `image` what actually runs.

---

← [Security Context](Security-Context.md) | [Home](Home.md) | [Rack Parameters](Rack-Parameters.md) →
