# Production-Ready Docker Images for Laravel

Stateless, performant Laravel images designed for Kubernetes and deployed via [Convox](https://convox.com/).

Includes an ideal local environment by leveraging [Laravel Sail](https://github.com/laravel/sail) and tries to address its known minor issues.

**Local development is opinionated towards MacOS**, optimized for both simplicity and parity with the production environment.

---

## Table of Contents

- [Usage](#usage)
  - [Development](#development)
  - [Editor Files](#editor-files)
  - [Local Packages](#local-packages)
  - [Composer Policies](#composer-policies)
  - [npm Cooldown](#npm-cooldown)
  - [RoadRunner Binary](#roadrunner-binary)
  - [Tooling](#tooling)
  - [Compose & Convox](#compose--convox)
  - [Redis](#redis)
- [Environment Variables](#environment-variables)
  - [Environment Scope](#environment-scope)
- [AWS Credentials (Pod Identity)](#aws-credentials-pod-identity)
- [Security Context](#security-context)
- [Trusted Proxies](#trusted-proxies)
- [Rack Parameters](#rack-parameters)
- [Application Safeguards](#application-safeguards)
- [Queue on SQS](#queue-on-sqs)
- [Scheduler](#scheduler)
- [Container Startup](#container-startup)
- [Deploy Failure Detection](#deploy-failure-detection)
- [Timeouts & Shutdown](#timeouts--shutdown)
  - [Web Requests](#web-requests)
  - [App Shutdown](#app-shutdown)
  - [Queue Workers](#queue-workers)
- [Sizing](#sizing)
  - [How Convox Applies Limits](#how-convox-applies-limits)
  - [What a PHP Process Costs](#what-a-php-process-costs)
  - [Web (`app`)](#web-app)
  - [Queue Workers](#queue-workers-1)
  - [Scheduler](#scheduler-1)
- [Things to Review](#things-to-review)
- [Swoole](#swoole)
- [FrankenPHP](#frankenphp)
  - [Key Differences](#key-differences)
  - [Quirks](#quirks)
  - [Compose Volumes](#compose-volumes)
  - [What's Not Included](#whats-not-included)
- [TODO](#todo)
- [Additional Notes](#additional-notes)
- [Special Thanks & Inspirations](#special-thanks--inspirations)

---

## Usage

This repository is **not interactive**. All operations are done through copy-paste and by reviewing configuration files for your specific use case.

Copy the `Dockerfile` (or `Dockerfile.frankenphp`) into your project and adjust as needed.

### Development

#### Sail Setup

1. Install [Laravel Sail](https://laravel.com/framework/docs/master/sail) in your project and publish the assets.
2. Publish the Sail binary. This lets new developers skip running `composer install` right after cloning just to get Sail working. It should be updated every time the Sail version is updated.

```bash
php artisan vendor:publish --provider="Laravel\\Sail\\SailServiceProvider" --tag=sail-bin
chmod +x sail
```

3. Add this to your `composer.json` to automate updating the binary on every `composer update`:

```json
{
    "scripts": {
        "post-update-cmd": [
            "@php artisan vendor:publish --provider=\"Laravel\\Sail\\SailServiceProvider\" --tag=sail-bin --force 2>/dev/null || true",
            "chmod +x sail 2>/dev/null || true"
        ]
    }
}
```

4. Update the alias in your shell config (`~/.zshrc` for Zsh, `~/.bashrc` for Bash) so it picks up the local binary when available:

```bash
alias sail='bash $([ -f sail ] && echo sail || echo vendor/bin/sail)'
```

#### Dev Processes

The dev command is [`php artisan dev`](https://laravel.com/docs/artisan#the-dev-command), automatically running queue, scheduler, Vite dev server and Pail log tailing.

Use Laravel **13.36 or newer**. `php artisan dev` itself runs from 13.16, and 13.25 selects inline output when the process has no TTY. 13.36 is the floor for this guide: [Application Safeguards](#application-safeguards) sets `Worker::$flushStickyConnections`, which does not exist before that release.

Create a `DevServiceProvider`, register it in `bootstrap/providers.php`, and register whatever your project needs in `boot()` (`reverb:start`, `horizon:listen`, `stripe listen ...`)

The following configuration is compatible for whatever engine (PHP runtime) you decide to use. Feel free to simplify it if you do not want to support all engines in your code

```php
use Illuminate\Foundation\DevCommands;
use Illuminate\Support\Facades\App;

if (App::isLocal()) {
    $engine = env('OCTANE_SERVER');

    if ($engine) {
        $port = env('OCTANE_PORT', 8000);
        DevCommands::artisan("octane:start --watch --server={$engine} --port={$port}", 'server');
    } else {
        // | cat: php-fpm can't open /dev/stderr when stderr is a socket (multiplex)
        DevCommands::register('php-fpm -F 2>&1 | cat', 'server');
    }

    DevCommands::artisan('schedule:work', 'scheduler');
}
```

The `server` registration overrides the framework's default single-threaded `php artisan serve`.

#### Local Domains & HTTPS

The app will use a real domain with HTTPS via a single shared [caddy-docker-proxy](https://github.com/lucaslorentz/caddy-docker-proxy) per machine. We prefer this over the nginx one due to ease of SSL cert.

Always use `.localhost` over other domains due to free local host resolution

1. Add the following to your `~/.zshrc` / `~/.bashrc`. **This may collide with the local Caddy CLI if you have it installed**

```bash
caddy() {
    case "$1" in
        create)
            docker network create caddy 2>/dev/null
            docker run -d --name caddy --restart unless-stopped --network caddy \
                -p 80:80 -p 443:443 -p 443:443/udp \
                -e CADDY_INGRESS_NETWORKS=caddy \
                -v /var/run/docker.sock:/var/run/docker.sock \
                -v caddy_data:/data \
                -l caddy=proxy.localhost -l caddy.respond=OK \
                lucaslorentz/caddy-docker-proxy:ci-alpine
            ;;
        trust)
            docker cp caddy:/data/caddy/pki/authorities/local/root.crt /tmp/caddy-root.crt \
                && security add-trusted-cert -r trustRoot -k ~/Library/Keychains/login.keychain-db /tmp/caddy-root.crt \
                && rm /tmp/caddy-root.crt
            ;;
        *)
            docker "$@" caddy
            ;;
    esac
}
```

2. Once per machine: `caddy create`, then `caddy trust` to trust the root certificate. Any other command (`caddy start`, `caddy stop`, `caddy logs`) is proxied over to the docker container. You only need to start it once per machine, not per-project. The app joins the external `caddy` network, so `sail up` fails until it exists: create it, never publish ports as a fallback.
3. Merge this repo's `compose.yaml` example into your project's compose file and **delete the `ports` mappings** — the proxy replaces them. `APP_URL`, `SESSION_DOMAIN` and `VITE_DEV_SERVER_URL` are injected from the project folder name; container env wins over `.env`, so there's nothing to set.
4. Point Vite at the injected URL in `vite.config.js` — without it the `hot` file defaults to `http://localhost:5173`, which is no longer published:

```js
server: { origin: process.env.VITE_DEV_SERVER_URL },
```

5. `sail up -d` — then open `https://<folder>.localhost`. 🎉
6. Multiple subdomains support: add them to the `caddy` label separated by `', '` (Caddy rejects a comma without space) and point the compose `APP_URL` line at the canonical one.
7. Other HTTP services (Mailpit, MinIO/RustFS console, …) get plain `caddy` labels on their own service, with the hostname prefixed by the service name — e.g. on the mailpit service: `caddy: 'mailpit.${COMPOSE_PROJECT_NAME}.localhost'` + `caddy.reverse_proxy: '{{upstreams 8025}}'`. The `caddy_1`/`caddy_2` index is per-container — only needed when one service serves multiple domains, like the app container's Vite group.
   - **Object storage (MinIO, RustFS, …):** proxying only the console UI is not enough for browser-to-bucket uploads (presigned PUT/POST, multipart, etc.). Those hit the S3 API port (typically `9000`), not the console (`9001`). Add a second label group for the API — e.g. `caddy_1: 'minio.${COMPOSE_PROJECT_NAME}.localhost'` + `caddy_1.reverse_proxy: '{{upstreams 9000}}'` alongside the console on `caddy` / `9001` — and point the app's public disk URL / `AWS_ENDPOINT` (or equivalent) at that API hostname. Same split applies to RustFS. Container-to-container traffic can keep using the project-network alias; only the browser needs the published API host.
   - **DNS collision caveat:** joining the shared `caddy` network auto-registers the bare service name (`mailpit`) as a DNS alias on it — for every project that does this. Containers attached to both their project network and `caddy` (like the app) then resolve `mailpit` to multiple IPs round-robin, silently delivering half the mail to another project's Mailpit (SMTP returns 250 either way, so nothing logs). Fix: declare a manual alias on the project network only, and point the app at that alias — never at the bare service name:

     ```yaml
     mailpit:
         networks:
             sail:
                 aliases:
                     - mailpit.internal
             caddy:   # labels only — never declare the alias here

     laravel.test:
         environment:
             MAIL_HOST: 'mailpit.internal'   # container env wins over .env — .env stays stock
     ```

     The alias must be a *different* name: the bare service name is auto-registered on every joined network with no opt-out ([docker/compose#8223](https://github.com/docker/compose/issues/8223)), so re-declaring `mailpit` as a manual alias changes nothing. Manual aliases exist only where declared, and each project/worktree has its own `sail` network, so the alias always resolves to exactly one container. Delete mailpit's `ports` (`1025`/`8025`) too: SMTP is container-to-container and the UI goes through the proxy — this also lets parallel worktree stacks run simultaneously.
8. This is compatible with worktrees in order to quickly launch separate clone environments

### Editor Files

The `editor/` folder contains starter versions of `.dockerignore`, `.gitignore`, and `.gitattributes`. These are **not used by this repository itself** — they are provided as a starting point for your project. Copy them into your project root and tweak them to fit your needs.

### Local Packages

If you maintain local Composer packages committed in the same repository, place them inside a `packages/` folder at the root of your project. The Docker build already accounts for this.

### Composer Policies

Composer 2.11 can withhold newly published package versions for a waiting period ([`policy.cooldown`](https://getcomposer.org/doc/06-config.md#cooldown)). Most compromised releases are caught and pulled from Packagist within hours or days, so a short wait keeps them out of your lock file. Add this to your `composer.json`:

```json
{
    "require": {
        "composer": ">=2.11"
    },
    "config": {
        "policy": {
            "cooldown": {
                "period": "1 day"
            }
        }
    }
}
```

Then refresh the lock file hash once, because a `policy` change marks `composer.lock` as outdated:

```bash
sail composer update --lock
```

- **Scope** — the cooldown applies when versions are resolved (`update`, `require`). `composer install` from an existing lock file, which is what the Docker build and container startup run, is not affected. A full `composer update` re-checks every locked package, so anything locked less than 1 day ago is downgraded to the newest release outside the window.
- **`"composer": ">=2.11"`** — older Composer versions ignore `policy.cooldown` without a warning and lock the newest release. This constraint makes them fail with a clear error instead. It is a platform package: nothing is downloaded and nothing is checked at runtime. Run Composer through Sail, which uses the version installed in the image.
- **Clock** — the period is measured from Packagist's `published-time`, which package authors cannot backdate.
- **Private registries** — every Composer repository must provide `published-time`, otherwise `update` errors out and names the package. If yours cannot, set [`require-published-time`](https://getcomposer.org/doc/05-repositories.md#require-published-time) to `false` on that repository, or list its packages under `cooldown.ignore`. Path repositories (`packages/`) fall back to the `time` field in each package's `composer.json`, or are let through when there is none.
- **Urgent security fixes** — bypass it for one run with `composer update vendor/package --no-cooldown`. Other policies (security advisories, malware) still apply. Both are blocked by default in Composer 2.11, so no extra config is needed for them.

### npm Cooldown

npm 11.10 has the same waiting period ([`min-release-age`](https://docs.npmjs.com/cli/v11/using-npm/config#min-release-age), in days). Add an `.npmrc` next to `package.json`:

```ini
min-release-age=1
```

And require npm 11.10 in `package.json`:

```json
{
    "devEngines": {
        "packageManager": {
            "name": "npm",
            "version": ">=11.10.0",
            "onFail": "error"
        }
    }
}
```

- **Scope** — the cooldown applies when versions are resolved (`npm install <package>`, `npm update`, a missing or outdated `package-lock.json`). `npm ci`, which the Docker build runs, installs the lock file as it is.
- **`devEngines`** — npm before 11.10 prints `Unknown project config "min-release-age"` and installs the newest release anyway. With `onFail: "error"` npm stops with `EBADDEVENGINES` instead (verified with npm 11.9.0). npm releases older than 10.9 ignore `devEngines`. The images ship npm 11, so run npm through Sail.
- **Urgent security fixes** — bypass it for one run with `npm install package@version --min-release-age=0`.

### RoadRunner Binary

The `rr` binary is not a Composer package: `rr get-binary` downloads it from [GitHub releases](https://github.com/roadrunner-server/roadrunner/releases), so neither `composer.lock` nor the Composer cooldown covers it. `ARG ROADRUNNER_VERSION` at the top of `Dockerfile` pins it, for the production build and for the development entrypoint. To upgrade, bump it to a [release](https://github.com/roadrunner-server/roadrunner/releases) that has been out for at least 1 day, or pass it for one build with `--build-args "ROADRUNNER_VERSION=…"`. An existing `rr` in the project folder is kept in development: delete it to download the pinned one.

### Tooling

Pest for tests, Pint for code style, Larastan for static analysis:

```bash
sail composer require pestphp/pest --dev --with-all-dependencies
sail pest --init
sail composer require --dev larastan/larastan laravel/pint
```

- **Pest with Test Impact Analysis** — add `pest()->tia()->always()->locally();` to `tests/Pest.php`. Locally Pest then runs only the tests affected by your changes; CI still runs the full suite. TIA needs a coverage driver: the development image runs Xdebug with `xdebug.mode=debug,coverage` ([`confs/xdebug.ini`](confs/xdebug.ini)).
- **Larastan** — copy [`stubs/phpstan.neon`](stubs/phpstan.neon) to the project root.
- **Pint** — run it on the whole project (`sail pint`). `--dirty` works only in the main checkout: in a git worktree, `.git` is a pointer to a host path the container cannot see, so git-based options fail inside it.

Run both checks with one command by adding a `lint` script to `composer.json`, then `sail composer lint`:

```json
{
    "scripts": {
        "lint": [
            "@php vendor/bin/pint --test",
            "@php vendor/bin/phpstan analyse --memory-limit=1G"
        ]
    }
}
```

### Compose & Convox

Both `compose.yaml` and `convox.yml` are **minimal examples** meant as a starting point. They are not meant to be used as-is — review them, adjust values, and extend them to match your project's requirements.

**Important:** The `compose.yaml` in this repository contains **only** the `laravel.test` service override — it is not a standalone Compose file. You are expected to merge its contents into your project's existing `compose.yaml` (the one generated by Laravel Sail that already defines services like MySQL, Redis, etc.). Do not copy it as-is or add other services to it here.

The two Docker Compose settings you want to configure are:


| Setting             | Possible Values                             |
| ------------------- | ------------------------------------------- |
| `build.target`      | `development`, `production`                 |
| `build.args.ENGINE` | `fpm`, `swoole`, `roadrunner`, `frankenphp` |

> **Important:** If you use an Octane engine (roadrunner, swoole, frankenphp), make sure you follow the [Octane installation instructions](https://laravel.com/framework/docs/master/octane#installation). In particular, verify that `config/octane.php` sets `'server'` to your chosen engine:
>
> ```php
> 'server' => env('OCTANE_SERVER', 'roadrunner'), // change default to match your engine
> ```
>
> If this value doesn't match the engine used by the Docker image, running `php artisan` commands inside the container can trigger unexpected behavior (e.g. downloading the wrong binary or port conflicts).

> **Which engine should I use?**
>
> - **Development** — I recommend `fpm` unless you specifically want to mirror your production Octane setup or need Octane features locally. Even with the `--watch` flag, Octane has a noticeable reload delay every time you save a file.
> - **Production** — If you don't have a strong preference, go with `roadrunner`. It's the most stable and reliable Octane driver in my experience — mature, predictable under load, and with fewer surprises than the alternatives. FrankenPHP has a few rough edges and may not be mature enough for every workload yet (see the [FrankenPHP section](#frankenphp)).

> **Why not OpenSwoole?**
>
> There were enough rough edges that I decided not to support it.

### Redis

The image ships with [igbinary](https://github.com/igbinary/igbinary) and [lz4](https://github.com/lz4/lz4) already installed. Enable them in `config/database.php`. Leave `persistent` on Laravel's env — stock config already reads it:

```php
'redis' => [
    'client' => env('REDIS_CLIENT', 'phpredis'),

    'options' => [
        'cluster'     => env('REDIS_CLUSTER', 'redis'),
        'prefix'      => env('REDIS_PREFIX', Str::slug(env('APP_NAME', 'laravel'), '_') . '_database_'),
        'persistent'  => env('REDIS_PERSISTENT', false),
        'serializer'  => Redis::SERIALIZER_IGBINARY,
        'compression' => Redis::COMPRESSION_LZ4,
    ],
],
```

`compose.yaml` and `convox.yml` set `REDIS_PERSISTENT=true`. Container env wins over `.env`, so a stock app picks this up with no config change, including when `config:cache` runs at container start. Each FPM child or Octane worker reuses one socket per named connection (`default`, `cache`, …) instead of paying a TCP and TLS handshake on every request. The kernel closes that socket when the process exits, so a deploy, a worker restart, and a crash all drop it. ElastiCache Serverless still caps concurrent clients at 65,000, and that cap does not grow with ECPUs, but a web fleet (pods × workers × Laravel's named connections) stays far under it. Skipping the handshake also saves ECPUs, which is what serverless Redis bills.

---

## Environment Variables

The production image exposes the following environment variables:


| Variable     | Build Arg    | Description                                                    |
| ------------ | ------------ | -------------------------------------------------------------- |
| `COMMIT_SHA` | `COMMIT_SHA` | The Git commit SHA used to build the image                     |
| `GIT_TAG`    | `GIT_TAG`    | The Git tag used to build the image. Empty on a branch deploy  |
| `BRANCH`     | `BRANCH`     | The Git branch used to build the image                         |
| `ENGINE`     | `ENGINE`     | The engine to use:`fpm`, `swoole`, `roadrunner`, `frankenphp`  |
| `ROADRUNNER_VERSION` | `ROADRUNNER_VERSION` | RoadRunner only: the `rr` release (see [RoadRunner Binary](#roadrunner-binary)) |

Runtime settings, set per service in `convox.yml`:

| Variable           | Default | Description                                                                                       |
| ------------------ | ------- | ------------------------------------------------------------------------------------------------- |
| `RUN_MIGRATIONS`   | `true`  | Run migrations at container start (see [Migrations](#migrations))                                 |
| `PHP_MEMORY_LIMIT` | `128M`  | PHP `memory_limit` (see [Sizing](#sizing))                                                        |

Pass the build args at build time (adjust `ENGINE` to match your chosen engine):

```bash
# Gitlab CI

convox deploy --build-args "COMMIT_SHA=$CI_COMMIT_SHA" --build-args "GIT_TAG=$CI_COMMIT_TAG" --build-args "BRANCH=$CI_COMMIT_REF_NAME" --build-args "ENGINE=swoole"
```

`CI_COMMIT_TAG` is only set when the pipeline itself was triggered by a tag. A deploy from `master` leaves `GIT_TAG` empty, even if some older commit on that branch is tagged. That is what you want: the release should name the code you built, and a branch tip usually has no tag of its own.

Copy [`stubs/config/deployment.php`](stubs/config/deployment.php) to `config/deployment.php` in the app. It turns those variables into one release string: `package@version` when `GIT_TAG` is set (a leading `v` is stripped, so `v1.4.0` becomes `myapp@1.4.0`), and the bare commit SHA otherwise. For Sentry, use `config('deployment.release')`.

`env()` inside a config file is resolved when `config:cache` runs and then baked in, so it works in production. `env()` anywhere else returns `null` once the config is cached, which is why the release is read back through `config()`.

### Environment Scope

By default every service receives every variable set with `convox env set`. Limit each service to what `convox.yml` declares (rack 3.26.2+):

```bash
convox apps params set EnvironmentScope=service -a <app>
```

- A service receives only the top-level `environment:` and its own, as `KEY` or `KEY=default`. Convox's own variables (`APP`, `RELEASE`, `SERVICE`, `PORT`, …) and resource variables (`DB_URL`, `REDIS_URL`, …) are unchanged.
- Dockerfile `ARG`s still read the whole app environment. That is why `COMPOSER_AUTH` is not declared in `convox.yml`: set it with `convox env set`, the build gets it and no running container does.
- **Every variable the app sets must be declared**, or it disappears at the next deploy without an error and Laravel falls back to its config default (`MAIL_MAILER=log`, an empty Sentry DSN). This includes overrides of image defaults such as `OCTANE_OPTIONS` (see [Sizing](#web-app)): the image value wins silently.
- A KEDA trigger that reads `*FromEnv` (the `mysql` variant in [Queue on SQS](#queue-on-sqs)) needs that variable declared by its service.
- `convox env` still lists everything. `convox run` gets the service's variables plus `-e` values.
- Setting or changing the value rolls every pod once. `EnvironmentScope=app` restores the full environment.

---

## AWS Credentials (Pod Identity)

`convox.yml` passes `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` to every service: long-lived keys shared by all of them. On an AWS rack, [EKS Pod Identity](https://docs.convox.com/reference/primitives/app/service) gives each service its own IAM role with short-lived credentials instead.

1. **Enable it on the rack**, once per rack. It installs the AWS agent that hands credentials to pods. EKS only, default `false`:

   ```bash
   convox rack params set pod_identity_agent_enable=true -r <rack>
   ```

2. **Create an IAM policy** that allows only your bucket, once per environment, outside Convox (Terraform or the AWS console). Convox creates the role, but not the policy.

3. **Attach it to the services that use S3**, usually `app` and `queue`. Timers inherit their service's role.

   ```yaml
   services:
     app:
       accessControl:
         awsPodIdentity:
           policyArns:
             - ${S3_POLICY_ARN}
   ```

   An ARN names a policy; it is not a secret. `${S3_POLICY_ARN}` comes from the app environment (`convox env set`), so one `convox.yml` serves every environment. Convox resolves `${…}` at release time, but its docs don't confirm that for `accessControl`: check it on the first deploy, or write the ARN literally.

4. **Make the keys optional** with an empty default, then leave them unset where Pod Identity is on:

   ```yaml
   environment:
     - AWS_ACCESS_KEY_ID=
     - AWS_SECRET_ACCESS_KEY=
   ```

   Laravel passes `key`/`secret` to the S3 client only when both are non-empty. Otherwise the AWS SDK's default chain picks up the pod's credentials. No app change, as long as `aws/aws-sdk-php` is 3.289.0 or newer.

What to know:

- **Other racks ignore `accessControl`.** Local racks and non-AWS clouds skip the block, so set the keys there. Locally, compose keeps using keys (MinIO, RustFS).
- **The rack parameter is not checked at deploy.** With `pod_identity_agent_enable=false`, Convox still creates the role and links it, the deploy succeeds, and S3 calls fail at runtime for lack of credentials.
- **One role per service.** A service with no S3 access, such as a scheduler whose tasks don't touch files, gets no `accessControl` block.

---

## Security Context

Every service in `convox.yml` runs with a hardened `securityContext`. It is declared once under `x-shared` and aliased by every service. Convox ignores YAML merge keys (`<<:`): a service merged that way silently loses these settings, so alias each key.

| Setting | What it stops |
| --- | --- |
| `readOnlyRootFilesystem: true` | Code execution in the app cannot change the app: no edited `vendor/`, no script injected into `public/build`, no dropped binaries |
| `runAsNonRoot: true`, `runAsUser`/`runAsGroup: 65534` (`nobody`) | Kubernetes refuses to start the pod if the image ever runs as root, e.g. after a Dockerfile regression |
| `allowPrivilegeEscalation: false` | setuid and file-capability binaries cannot raise privileges |
| `capabilities.drop: [ALL]` | A process that still becomes root inside the container gets none of root's powers |
| `seccompProfile: RuntimeDefault` | Blocks kernel calls a web app never makes (`mount`, `unshare`, `bpf`, …), common in container escapes. Docker applies it by default; Kubernetes does not |

**Writable paths.** With a read-only root, only the `emptyDir` volumes can be written:

| Path | Why |
| --- | --- |
| `/tmp` | Uploads, `sys_get_temp_dir()`, the php-fpm socket, nginx and supervisord runtime files |
| `/app/storage` | Logs, compiled views, file cache and sessions, local disks, Octane state |
| `/app/bootstrap/cache` | `optimize` at container start |
| `/home/nobody` (`$HOME`) | Tinker's config and history. Without it Tinker stops with `Writing to directory … is not allowed` |

FrankenPHP also needs `/config` and `/data` (Caddy), as two more `emptyDir` entries.

**Ownership.** The production image keeps the code root-owned. The app user owns only `storage/` and `bootstrap/cache`. Where the root filesystem is writable (a plain `docker run`, another orchestrator), the app still cannot rewrite its own code.

An `emptyDir` belongs to one pod: it survives a container restart and is lost when the pod is replaced. It is disk, not memory, so it does not count against `scale.memory`.

**What changes for the app:**

- **Public files belong on S3.** `public/storage` is linked at build time, so `php artisan storage:link` is not needed (it fails on the read-only root). In local development the entrypoint runs it on boot instead, since `public/` is your bind-mounted project. The `public` disk still works, but each pod has its own and loses it on restart.
- **Run one-off commands with `--use-service-volume`.** `convox run` copies the service's `securityContext` but not its `emptyDir` volumes, so without the flag nothing is writable and artisan cannot boot. `convox exec` into a running process and Convox Timers need nothing.

  ```bash
  convox run app --use-service-volume php artisan tinker
  ```

- **No `composer`, `npm` or code edits in a running container.** They were never a fix that survived the next pod.
- **Files the app writes at runtime outside `storage/` and `bootstrap/cache`** fail with `Read-only file system`. Octane's own ones are handled at build time: RoadRunner's `.rr.yaml` and FrankenPHP's `public/frankenphp-worker.php`.

Local development is unaffected: `compose.yaml` runs the `development` image without any of this. Verified with section T of the verify skill (Docker equivalents, all four engines) and on a Convox local rack.

---

## Trusted Proxies

Both the local Caddy proxy and Convox's load balancer terminate TLS and forward the original scheme, host and client IP in `X-Forwarded-*` headers. Laravel ignores them until proxies are trusted. Containers are only ever reachable through the proxy, so we suggest trusting all proxies, locally and in Kubernetes:

```php
// bootstrap/app.php
->withMiddleware(function (Middleware $middleware) {
    $middleware->trustProxies(at: '*');
})
```

On Convox, the real client IP additionally requires PROXY protocol — otherwise `X-Forwarded-For` carries the load balancer's IP:

```bash
# One time command on the Convox rack

convox rack params set proxy_protocol=true -r <rack>
```

---

## Rack Parameters

[`rack.json`](rack.json) is a sample set of rack parameters for AWS: only values that differ from Convox's defaults. Azure, GCP and DigitalOcean racks support few of them (no `proxy_protocol`, network policies or pod security standards, for example), so review the file against your provider's parameters. On an existing AWS rack, some of them recreate resources:

- `high_availability` is install-time only.
- `proxy_protocol` recreates the load balancer: 5–10 minutes of downtime. It needs `disable_convox_resolver`, otherwise pods calling an app's public domain reach the router without the PROXY header and are rejected.
- `fast_image_pull_enable` and `ebs_volume_encryption_enabled` replace every node.
- `eks_access_entries` cannot be turned off again. `aws-auth` keeps working, so existing `kubectl` access is unchanged.
- `network_policy_enable` blocks calls between apps on their internal addresses. Calls through public domains still work.
- `app_rack_url_disable` drops `RACK_URL`, which carries the rack API password, from every app at its next deploy. An app that calls the Rack API needs its own `convox rack access` token set as `RACK_URL` first. Needs rack and CLI 3.26.1+: older racks remove the parameter with a notice.
- `build_imds_block_enabled` is meant to stop Dockerfile `RUN` steps from reading the node role through IMDS: a build that calls AWS (`aws s3 cp`, for example) needs credentials passed as build args.
- `deploy_progress_deadline` and `deploy_crash_restart_limit` turn on [Deploy Failure Detection](#deploy-failure-detection) for every app on the rack. An app whose containers exit while they wait (an entrypoint that exits on a busy migration lock, a boot that seeds for minutes) gets rolled back: give it its own `deployment` values in its `convox.yml`, or `crashRestartLimit: -1` to opt out. Needs rack 3.25.5+.
- `pod_security_standard: restricted` only warns (`pod_security_mode` defaults to `warn`). Set `enforce` only when every app on the rack hardens all its services like [`convox.yml`](convox.yml) and uses managed resources (`rds-*`, `elasticache-*`): containerized `mariadb`, `redis` and the like are rejected.

---

## Application Safeguards

Infrastructure settings like a fixed `scale.count` only cover the services defined in *this repo's* `convox.yml`, and rolling deploys briefly run old and new Processes side by side. For safety that travels with the application regardless of how it's hosted, enforce the guarantees inside `AppServiceProvider::boot()`.

This section isn't scheduler-specific — it's a home for any cross-cutting safeguard the app should enforce on its own, independent of the infrastructure running it:

```php
<?php

namespace App\Providers;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Queue\Worker;
use Illuminate\Support\Facades\Schedule;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    public function boot(): void
    {
        Model::shouldBeStrict(! $this->app->isProduction());

        Schedule::alwaysOnOneServer();

        Worker::$flushStickyConnections = true;
    }
}
```

On each database connection in `config/database.php` (`mysql`, `pgsql`, …), also read your own writes for the rest of that process:

```php
'sticky' => true,
```

- **`Model::shouldBeStrict()`** turns three silent Eloquent mistakes into exceptions outside production: lazy loading (N+1 queries), filling an attribute that isn't in `$fillable` (instead of silently dropping it), and reading an attribute that wasn't selected. Production keeps the lenient behavior, so a missed case degrades instead of failing a request.
- **`Schedule::alwaysOnOneServer()`** locks every task so only one Process runs it per tick, including the deploy overlap and any later scale-up.
  - `CACHE_STORE` must be shared (`redis` or `database`). `file` and `array` are per container, so every container takes its own lock and runs the task.
  - Maintenance mode and queue/schedule pauses use the same store: `convox.yml` leaves `APP_MAINTENANCE_STORE` empty, which falls back to `CACHE_STORE`.
  - Name every closure (`->name('...')`). Unnamed ones are skipped and run on every server.
- **`'sticky' => true`** sends later reads on that connection to the write host after a write, so the same process sees the row it just wrote. It only changes routing when the connection has a separate read host; with a single host it is a no-op. Octane clears the flag before every HTTP request.
- **`Worker::$flushStickyConnections = true`** (Laravel 13.36+) clears that same flag before every queued job. `queue:work` is one long-lived process, so without the reset a single job that writes sends every later job on that worker to the primary until the process is recycled — a deploy, `--max-jobs`, or a crash. A job that must read a row an earlier job just wrote belongs in a chain or a batch: once more than one worker is running, landing on the same process is not an ordering guarantee. The static property does not exist before 13.36, and assigning it fatals.

---

## Queue on SQS

The `queue` service scales to zero with [KEDA](https://keda.sh): no worker while the SQS queue is empty, one as soon as a message arrives, counting jobs already running so a worker is not removed mid-job. `count: 0-1` caps it at one worker. To run more, raise the maximum; `queueLength` is then the backlog each worker covers (`"10"` runs one worker per 10 messages).

Convox does not create the queue. Once per environment, outside Convox:

| Where       | What                                                                                                                                                                    |
| ----------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Queue       | Visibility timeout of at least 90 seconds. On SQS it replaces `retry_after`, so it must exceed `--timeout=60`                                                         |
| Dead letter | Optional. Its `maxReceiveCount` must be above `--tries` (3), or SQS moves a job there before Laravel records it in `failed_jobs`                                        |
| IAM         | `app` and `scheduler` dispatch jobs: `sqs:SendMessage`. `queue` runs them: `sqs:ReceiveMessage`, `sqs:DeleteMessage`, `sqs:ChangeMessageVisibility`, `sqs:GetQueueAttributes` |
| App env     | `convox env set SQS_PREFIX=https://sqs.eu-west-1.amazonaws.com/<account-id> SQS_QUEUE=<queue-name>`                                                                     |

The app needs `aws/aws-sdk-php`. `awsRegion` in the trigger is written out because Convox fills `${…}` only from `convox env`; keep it equal to the queue's region. SQS caps a dispatch delay at 15 minutes, so `->delay()` beyond that throws.

Inspecting jobs:

- **Failed jobs** stay in the `failed_jobs` table: `queue:failed`, `queue:retry` and `queue:flush` work as with any driver.
- **Pending jobs** cannot be listed, only counted: `php artisan queue:monitor sqs:default`, `aws sqs get-queue-attributes`, or CloudWatch `ApproximateNumberOfMessagesVisible`. `queue:clear` purges the queue. Avoid "Poll for messages" in the SQS console: it counts as a delivery and hides the job for the visibility timeout.

**Racks without KEDA** (anything but AWS, or `keda_enable=false`): Convox ignores `scale.autoscale` and runs the minimum of `count`, so `app` stays at one replica and `queue` at zero, with jobs never processed. There, use `scale.targets` on `app` (`cpu: 70`, `memory: 90`), give `queue` `count: 1` without `autoscale`, and set `QUEUE_CONNECTION` to `redis` or `database`, dropping `SQS_PREFIX` and `SQS_QUEUE`.

**Database queue instead of SQS** (undecided, not in `convox.yml`): KEDA's `mysql` scaler can count the `jobs` table instead. It keeps scale-to-zero without SQS, at the cost of one query every 30 seconds (`pollingInterval`), 2,880 a day per queue. The query is a count on the indexed `queue` column, and an awake worker already polls the same table every 3 seconds (`--sleep=3`). A higher `scale.autoscale.pollingInterval` means fewer queries, and the first job then waits longer for its worker.

```yaml
autoscale:
  custom:
    - type: mysql
      metadata:
        host: ${DB_HOST}
        port: "3306"
        dbName: ${DB_DATABASE}
        username: ${DB_USERNAME}
        passwordFromEnv: DB_PASSWORD
        query: SELECT COUNT(*) FROM jobs WHERE queue = 'default' AND available_at <= UNIX_TIMESTAMP()
        queryValue: "1"
```

- Running jobs stay in `jobs` until they finish, so they keep their worker. Delayed jobs don't wake it before they are due.
- `passwordFromEnv` reads the worker's own environment, so the password stays out of `convox.yml`. `${DB_*}` must come from `convox env set`, and with [Environment Scope](#environment-scope) the `queue` service must declare `DB_PASSWORD`.
- Needs a database outside the cluster, such as RDS, reachable from the nodes: the rack's network policies keep KEDA away from a containerized `db`.

---

## Scheduler

Laravel's scheduler needs `php artisan schedule:run` invoked continuously. There are three ways to wire that up in Kubernetes/Convox, from least to most complex:

| Option                                                        | Mechanism                                                                   | Container cost                             | Complexity | Used by this repo |
| -------------------------------------------------------------- | ---------------------------------------------------------------------------- | ------------------------------------------- | ---------- | ------------------ |
| **Service running `schedule:work`**                           | One long-lived Process loops in-memory and forks `schedule:run` every minute | One container, boots once                   | Low        | ✅ default          |
| **Timer running `schedule:run`**                               | A Convox Timer (Kubernetes `CronJob`) boots a fresh container every minute  | One container boot per minute (1,440/day)   | Medium     | —                   |
| **One Timer per task, generated from `schedule:list`**         | Each scheduled task becomes its own `CronJob`, bypassing the scheduler entirely | One container boot per task, per occurrence | High       | —                   |

All three are viable. The service is what's configured in this repo's `convox.yml` because it's the cheapest and has the fewest moving parts.

Whichever option you use, schedule jobs, not synchronous work. A task should dispatch onto the queue (`Schedule::job(...)`) and return; the `queue` service runs it. A command that does the work itself holds the scheduler for as long as it runs.

Don't use `runInBackground()`. A timer's `schedule:run` exits immediately and the container takes the background process with it. Under `schedule:work`, a deploy stops the scheduler without waiting for that process.

### Option 1 — Service running `schedule:work` (default)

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
- No `singleton: true`. It stops the old Process before starting the new one, so a minute boundary falling in that gap is skipped for good — the scheduler has no catch-up. The default rolling update starts the new Process first, so both run briefly; `Schedule::alwaysOnOneServer()` (see [Application Safeguards](#application-safeguards)) makes that overlap harmless by letting only one of them run each due task. `scale.count: 1` keeps it at one Process at rest.
- `--whisper` suppresses the "No scheduled commands are ready to run." line that `schedule:run` otherwise logs every single minute — most ticks have nothing due, and that line adds no value to a log aggregator.
- `schedule:work` also accepts `--run-output-file=<path>`, which redirects `schedule:run`'s output to a file instead of stdout. **Don't use it here** — this setup keeps all process output on stdout/stderr so container logs stay the single source of truth (see `LOG_CHANNEL=stderr`); writing to a file inside an ephemeral container just makes that output unreachable.
- The command prints `php artisan schedule:list` before starting, so the log shows which tasks this release scheduled and when each is next due. It prints each command's arguments too: pass secrets through config, not as task arguments. Convox splits `command` into arguments without a shell, hence the explicit `sh -c`; `exec` replaces the shell so `schedule:work` receives the stop signal itself.
- Sized smaller than the `queue` service; see [Sizing → Scheduler](#scheduler-1).

### Option 2 — Timer running `schedule:run`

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

### Option 3 — One Timer per task, generated from `schedule:list`

`php artisan schedule:list --json` dumps every defined task with its resolved cron expression. That output can drive a build-time script that emits one Convox `timers:` entry per task, each invoking its command directly on its own schedule — bypassing `schedule:run`/`schedule:work` (and Laravel's own due-check) entirely.

This is the most complex option and only worth it for very large or heterogeneous schedules:

- Every task gets its own `CronJob`, independently visible (`kubectl get cronjobs`) and independently sized/resourced.
- The source of truth for cron expressions moves outside `routes/console.php` into generated `convox.yml` entries, which have to be regenerated and redeployed whenever the schedule changes — a schedule change becomes a deploy, not just code picked up by the next `schedule:work` tick.
- `onOneServer()` / `alwaysOnOneServer()` lose most of their purpose, since each task already gets one `Job` per schedule tick from Kubernetes — but `withoutOverlapping()` is still relevant for tasks whose own duration can exceed their interval.

Not implemented in this repo — documented here as the natural next step if Option 1 ever becomes a bottleneck.

---

## Container Startup

`scripts/start-container.sh` is the entrypoint for every image. It installs dependencies in local only, runs migrations when `RUN_MIGRATIONS=true`, warms the caches in production, then prints `php artisan about` (environment, cache state, drivers) before handing off to the image's `CMD`. The `scheduler` service also prints its task list, from its own command (see [Scheduler](#scheduler)). The Dockerfiles default `RUN_MIGRATIONS=true`, preserving ordinary Docker and Sail behavior. The Convox example makes the policy explicit: `app` enables it; `queue` and `scheduler` set it to `false`.

### Migrations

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
fi
```

`migrate:status --pending=2` decides which of three paths a container takes. It exits `0` when nothing is pending, with the value you pass (`2`) when migrations are pending, and `1` when the `migrations` table does not exist. Its output (`No pending migrations`, or the list of pending ones) stays in the container log.

- **Nothing pending (`0`)** — the container boots without running `migrate` and without touching the lock. This is every boot except the first ones of a release that brings migrations: autoscaling, node rotation, an evicted pod, a deploy with no new migrations.
- **Pending (`2`)** — `migrate --isolated` runs, so concurrently booting containers don't migrate at the same time (details below).
- **No `migrations` table (`1`)** — a plain, unlocked `migrate` bootstraps the schema (details below).

Both `migrate` calls run with `-v`. From Laravel 13.46 each migration gets a `RUNNING` line as it starts and a second line with its duration and `DONE` or `FAIL` when it ends. Without it the log shows a migration only once it has finished, so a migration that hangs until the startup probe kills it leaves no trace of which one it was. `-v` also prints the exception trace of a failed migration. On older releases it only adds that trace.

`--isolated` takes a cache lock. The container that loses the lock **skips** the migration and exits with the value you pass. A bare `--isolated` exits `0`, and that container would boot against a database still mid-migration.

`75` is returned only when another container holds the lock, so the entrypoint waits and tries again every 2 seconds. When the winner finishes, the next attempt takes the lock, finds nothing pending, and the container boots. Waiting matters on Convox: an exit is a container restart, and the crash restart limit (see [Deploy Failure Detection](#deploy-failure-detection)) would read the restarts of every replica waiting out a long migration as a crash loop and roll the deploy back. Any other non-zero status (a failed migration, an unreachable database or cache store, which throw and exit `1`) stops the boot at once. There is no fallback to an unlocked `migrate`: retrying a failed migration without the lock is worse than a crash.

The wait has no limit of its own: the orchestrator sets it. On Convox the startup probe ends it.

**Known limitation: a stale lock blocks releases that migrate, for up to an hour.** A migration that throws releases the lock (Laravel's `finally`), so an ordinary failure rolls back in about 30 seconds and the next deploy starts clean. The lock is left behind only when the process dies without reaching that `finally`:

- the container is killed: OOMKill, node loss, the startup probe killing a migration that runs past its ~125 seconds, or a rollback stopping a migration in progress;
- PHP dies on a fatal error, for example `memory_limit` exhausted by a data migration.

Until the lock expires, one hour later (Laravel's default for `--isolated`), every container that has migrations pending waits on it, and each such deploy fails within about five minutes. Containers with nothing pending skip the lock, so the release that is serving keeps scaling, and a deploy without new migrations still goes through. Shortening the lifetime means overriding the framework's `migrate` command (`isolationLockExpiresAt()`), which was rejected as too invasive. Release it by hand from a pod that is already serving (`convox exec` skips the entrypoint; `convox run app` would wait on the same lock):

```bash
convox exec <app-pid> php artisan tinker --execute="Cache::lock('framework/command-migrate')->forceRelease()"
```

The unlocked path exists for one narrow case: a brand-new database has no `migrations` table yet, so there is also nothing for `--isolated` to lock against — taking the lock itself fails, regardless of cache store. The entrypoint then runs a plain `migrate --force`, bootstrapping the schema (including the `cache`/`cache_locks` tables, if `CACHE_STORE=database`) in one unlocked pass. Every later boot finds the table and takes one of the other two paths. This keeps first boot zero-config for local dev and fresh deploys alike, with two caveats:

- If the very first deploy starts with more than one replica, both can see the same missing table and race on the same bootstrap migration. Deploy the first release with a single replica.
- An exception (an unreachable database, for one) also exits `1`, so it takes the unlocked path too. Usually the `migrate` that follows fails the same way and stops the boot. Only a database that drops for the status check and is back for the `migrate`, while another container migrates under the lock, lets two migrations run at once. That window is accepted.

Running migrations at container start keeps this repo dependency-free, but every booting app container checks for them, and a migration has to finish inside the startup probe's budget (about two minutes from container start). Run a longer one before the deploy with `convox run`, or raise the probe's `failureThreshold` for that release. For stricter control, run them once per release from CI (`convox build` → `convox run app --use-service-volume php artisan migrate --force` → `convox releases promote`) and set `RUN_MIGRATIONS=false` for every service.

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

### Caches

`php artisan optimize` runs in production for every role. It writes `bootstrap/cache/*.php` on the container's **own** filesystem — it has nothing to do with `CACHE_STORE`, so there is no shared state to inherit and every app, queue, and scheduler container has to run it for itself.

`optimize:clear` is deliberately **not** run first. It includes `cache:clear`, and for the Redis store that is a `FLUSHDB` on the cache connection, not a prefix-aware delete — every booting pod would wipe the whole logical Redis database mid-rollout. Freshly written caches don't need clearing anyway, since the container starts with an empty `bootstrap/cache`.

> Stock Laravel keeps cache on the `cache` Redis connection (`REDIS_CACHE_DB=1`) and locks on `default` (`REDIS_DB=0`), which limits the blast radius. ElastiCache with cluster mode enabled only has database `0` (Valkey 9 can enable more, but only if `cluster-databases` was set when the cluster was created). On that setup a `cache:clear` also takes sessions, queued jobs and locks.

---

## Deploy Failure Detection

Without help, a broken release on Convox hangs for 50 minutes before the rollout times out: Kubernetes restarts the crashing containers with growing delays and nothing gives up. [`rack.json`](rack.json) turns on Convox's failure detection (rack 3.25.5+) for every app on the rack:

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

- **Migrations finish in about a minute and a half.** Entrypoint, migration and the first healthy `/up` must fit in the startup probe's ~125 seconds, counted from container start. A longer migration is killed partway (and leaves a stale lock, see [Migrations](#migrations)), so run it with `convox run` before the deploy, or raise the probe's `failureThreshold` for that release.
- **Waiting replicas do not restart.** The entrypoint waits for the migration lock instead of exiting (see [Migrations](#migrations)). An entrypoint that exits on a busy lock trips the restart limit on any migration longer than about 30 seconds.
- **The schema stays compatible with the previous release.** A rollback after a successful migration runs the old code on the new schema. Migrations that only add are safe; the ones that are not take the maintenance window in [Migrations](#migrations).

Caveats:

- The progress deadline also counts time a pod waits for a node. A deploy that needs the cluster to add a node (the new pods start beside the old ones, `deployment.maximum: 200`) usually gets one in one to three minutes, plus the image pull. Five minutes leaves room for that; a rack that is slower to scale needs a higher value.
- `queue:work` exits, and so restarts, on `--max-jobs` and `--max-time`. Two such recycles in one pod before the rollout ends would read as a crash; at 1,000 jobs per recycle that takes a very busy queue.
- On a rack without these parameters the checks are off: set the `deployment` keys above in `convox.yml` instead.

## Timeouts & Shutdown

Every time limit here sits inside a longer one. When an inner limit is longer than the layer around it, the outer layer cuts the work off first: the user gets a generic gateway error instead of Laravel's, a deploy kills a request mid-way, or a job runs twice. When you change one value, re-check its neighbours.

### Web Requests

| Layer   | Setting                                              | Value |
| ------- | ---------------------------------------------------- | ----- |
| PHP     | `max_execution_time` (`confs/php.ini`)               | 60    |
| php-fpm | `request_terminate_timeout` (`confs/php-fpm.conf`)   | 60s   |
| Octane  | `max_execution_time` (your app's `config/octane.php`) | 30    |
| nginx   | `fastcgi_read_timeout` (nginx default)               | 60s   |
| Convox  | `timeout` on the `app` service (Convox default)      | 60    |

On Linux, `max_execution_time` only counts time spent running PHP code. A request waiting on the database or an HTTP call can outlive it, so `request_terminate_timeout` is the wall-clock limit that actually ends a php-fpm request. The Octane engines use Octane's own `max_execution_time` instead; nginx's `proxy_read_timeout` in front of them is 3600 to keep WebSockets open, so the Octane setting is the only request limit there.

To allow longer requests, raise these together, then raise the shutdown values below so a deploy still waits for them.

### App Shutdown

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

### Queue Workers

| Setting             | Where                                                | Value |
| ------------------- | ---------------------------------------------------- | ----- |
| `--timeout`         | `queue` command in `convox.yml`                      | 60    |
| `termination.grace` | `queue` service in `convox.yml`                      | 70    |
| `retry_after`       | `config/queue.php` (Laravel default)                 | 90    |
| `--max-time`        | `queue` command in `convox.yml`                      | 86400 |
| `--max-jobs`        | `queue` command in `convox.yml`                      | 1000  |

On SIGTERM, `queue:work` finishes the job it is running and then exits. These are Laravel's own defaults (`--timeout` 60, `retry_after` 90), so only the grace period needs setting.

- `termination.grace` must be longer than `--timeout`. Otherwise Kubernetes kills a job that Laravel would still let finish.
- `retry_after` is how long the queue waits before handing a reserved job to another worker. It must also be longer than `--timeout`, or a slow job runs twice at the same time. Raise it with `DB_QUEUE_RETRY_AFTER` / `REDIS_QUEUE_RETRY_AFTER` if you raise `--timeout`. On SQS the queue's visibility timeout plays this role and is set on the queue itself.
- A job's own `$timeout` property overrides `--timeout`; keep it inside the same limits.

Like the app, the grace period is a ceiling: an idle worker exits immediately, and a deploy waits at most for the job in progress, 60 seconds in the worst case.

`--max-time=86400` and `--max-jobs=1000` recycle the process. Neither one interrupts the job already running. After that job finishes, or after an idle sleep, the worker checks the clock and the job count. Past either limit it returns exit code 0. `start-container.sh` `exec`s the command, so that process is PID 1: the container stops, and Convox starts a new one, which runs `optimize` again and then `queue:work`. Jobs waiting in the broker stay there.

That restart is the useful part. `queue:work` keeps the framework loaded for the life of the process, and PHP does not reliably hand memory back to the OS. `--max-jobs` covers a busy worker. `--max-time` covers a quiet one that would otherwise live until the next deploy. A day is long enough that the boot gap is rare. Replicas from the same deploy share a start time, so they reach the limit together; the sample runs one, so that is a single gap of one container boot.

**Memory** is sized in [Sizing → Queue Workers](#queue-workers-1).

The worker logs why it stops (`Worker STOPPED Maximum run time exceeded`, `Memory limit exceeded`, …), so each restart explains itself in the container logs.

`--timeout` is the other clock: an alarm around the current job. On Laravel 13 that alarm kills the worker (exit 1) after marking the job failed, and Convox restarts the container the same way. The 70-second grace period and the 90-second `retry_after` sit outside that 60 seconds, so a deploy can still finish the job and a second worker does not start it early.

The scheduler keeps `grace: 45`: its tasks should dispatch jobs and return (see [Scheduler](#scheduler)), so it never has long work to finish.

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

## Sizing

Developers assume a request or a job gets 128 MB, PHP's `memory_limit`. Sizing keeps that promise with the smallest pods that can hold it.

### How Convox Applies Limits

`scale.cpu` and `scale.memory` are what Kubernetes reserves on a node for each Process. `scale.limit.memory` defaults to `scale.memory`, so the reservation is also the hard ceiling. A process that crosses it is OOM-killed: SIGKILL, no PHP error in the logs, and whatever it was doing is lost. An oversized value is not safer either; it reserves node memory nothing uses.

The rule for every service: **PHP must hit its own `memory_limit` before the pod hits `scale.memory`.** Then a runaway request or job fails with `Allowed memory size exhausted`, which says what happened, instead of a silent OOMKill.

| Service     | `scale.cpu` | `scale.memory` | Count          | Sized for                                             |
| ----------- | ----------- | -------------- | -------------- | ----------------------------------------------------- |
| `app`       | 250         | 1024           | 1–30, autoscaled on CPU 70% / memory 90% | Concurrent requests (FPM children or Octane workers) |
| `queue`     | 250         | 320            | 0–1, KEDA wakes it on the first SQS message | One worker, one job at a time |
| `scheduler` | 120         | 256            | 1              | `schedule:work` plus one `schedule:run` child         |

### What a PHP Process Costs

Measured on these images with a fresh Laravel app:

- An idle `queue:work` uses about 55 MB of container memory.
- A process holding about 240 MB of PHP heap uses 252 MiB of container memory on Alpine and 270 MiB on FrankenPHP (Debian). The difference, about 10–30 MB, is the PHP runtime (binary, extensions, libraries), which `memory_limit` does not count.

So a pod needs the PHP limit of everything running in it, plus 64 MB per PHP process as runtime headroom. Real apps load more code than a fresh install; measure yours with `kubectl top pod` or `docker stats` under load and adjust.

### Web (`app`)

Memory scales with how many requests run at once, not with the limit of one:

- **PHP-FPM** — worst case is `pm.max_children` × `memory_limit`, plus OPcache's shared memory (`opcache.memory_consumption`, 128 MB) and nginx. The stock `pm.max_children = 50` is a ceiling for a large server: 50 × 128 MB is far above a 1024 MB pod. Real requests rarely use their whole limit, so size from the measured average: `pm.max_children` ≈ (`scale.memory` − 128 − 64) ÷ average request memory. Too many children against 250 CPU units also queue on CPU, so autoscaling (more pods) is the better way to absorb load than more children per pod.
- **Octane (RoadRunner, Swoole, FrankenPHP)** — each worker keeps the booted app in memory, so the pod needs workers × per-worker memory. Octane's default worker count follows the host's CPUs, not the pod's, so on a large node it starts far more workers than the pod can hold. Set the count explicitly with `--workers` through `OCTANE_OPTIONS` (see [Swoole](#swoole)), declared in the `app` service's `environment:` (see [Environment Scope](#environment-scope)).
- **FrankenPHP** — `GOMEMLIMIT` needs no setting. Caddy's `run` command, which Octane starts, sets it to 90% of the container's memory limit, so it follows `scale.memory`. A `GOMEMLIMIT` you set yourself wins. `php artisan` commands run through `frankenphp php-cli` and get no limit, which is fine: PHP's own memory is not Go heap.

### Queue Workers

A job gets 128 MB, the same as a web request. Three settings in the `queue` service make that true, all derived from that one budget:

| Setting            | Rule            | Value | Why                                                                                    |
| ------------------ | --------------- | ----- | -------------------------------------------------------------------------------------- |
| `--memory`         | budget          | 128   | The worker restarts between jobs once it holds more than this                          |
| `PHP_MEMORY_LIMIT` | 2 × budget      | 256M  | A job starts below 128 MB, so it always has another 128 MB before PHP stops it          |
| `scale.memory`     | 2 × budget + 64 | 320   | The PHP limit plus the runtime, so PHP stops a runaway job before the pod is OOM-killed |

- **Why two limits.** `--memory` is checked after each job: past it, the worker exits cleanly (code 12) without starting the next one, and the container restarts. `memory_limit` is enforced during the job: past it, PHP aborts the job halfway, and the job is retried after `retry_after`. With both at 128, the first could never fire, so a leaking worker would always end the second way.
- **Checked.** Section F7 of the verify skill fills a worker's 256M PHP limit inside a 320 MB container and expects PHP, not the kernel, to stop it.
- **Changing the budget.** Edit the three values in the `queue` service together. For 512 MB jobs: `--memory=512`, `PHP_MEMORY_LIMIT=1024M`, `scale.memory: 1088`. No single variable can drive all three: PHP's ini has no arithmetic and Convox `scale` does not read environment variables.
- **Only some jobs are heavy.** Don't raise every worker. Copy the `queue` service as `queue-heavy`, give it the larger budget and `--queue=heavy`, and send those jobs there with `->onQueue('heavy')`. Ordinary jobs keep the small pods.

### Scheduler

`schedule:work` stays small and starts one `schedule:run` child per minute under the default 128M limit. The child at its limit, the idle parent and two PHP runtimes come to roughly 220 MB, under 256. That only holds while tasks dispatch jobs instead of doing the work themselves (see [Scheduler](#scheduler)). A task that needs more memory belongs on the queue, not in a bigger scheduler.

---

## Things to Review

Before deploying, make sure to review these configuration values and adjust them for your project:

**Upload & body size limits** — These three values work together and should be kept in sync. If a user uploads a file larger than any of these, the request will be rejected at that layer.


| File                     | Setting                | Default | Notes                                                                                                                   |
| ------------------------ | ---------------------- | ------- | ----------------------------------------------------------------------------------------------------------------------- |
| `confs/php.ini`          | `upload_max_filesize`  | `50M`   | Max size of a single uploaded file                                                                                      |
| `confs/php.ini`          | `post_max_size`        | `60M`   | Max size of the entire POST body (should be slightly larger than`upload_max_filesize` to account for other form fields) |
| `confs/nginx/nginx.conf` | `client_max_body_size` | `50m`   | Nginx will reject requests larger than this before PHP even sees them                                                   |

**Content-Security-Policy** — In `confs/nginx/security-headers.conf`, there is a commented-out `Content-Security-Policy` header. If your application uses iframes or is embedded by other domains, uncomment it and replace `*.allowed-domain.com` with your actual allowed origins:

```nginx
# Uncomment to allow framing from subdomains (and optionally remove X-Frame-Options):
# add_header Content-Security-Policy "frame-ancestors 'self' *.allowed-domain.com" always;
```

This file is included at server level by both the PHP-FPM and Octane Nginx configs (through `confs/nginx/server-common.conf`) and again in every location that sets its own headers, so the change applies everywhere. Any new `location` with an `add_header` must include it too: nginx drops inherited headers from a location that declares its own.

**Static assets** — Files under `public/build/assets/` are Vite output with a content hash in the name, so nginx serves them with `Cache-Control: public, max-age=31536000, immutable`; a deploy changes the file names, not their content. `public/build/manifest.json` and other unhashed files in `public/` are not covered. Successful hits (2xx, 304) on those assets are left out of the access log together with `/up`, while 4xx/5xx under the same path are still logged. If a project serves unhashed files from `/build/assets/`, remove the `location /build/assets/` block.

**Build output** — Production images have no git, Node/npm or Composer. A `build` stage runs `npm run build` and `composer dump-autoload`, and `production` takes the whole app from it except `vendor/` and `node_modules`, so anything the build writes (`public/build`, an Inertia SSR bundle in `bootstrap/ssr`, …) ships without extra config. `vendor/` comes from the `dependencies` stage as its own layer, plus the regenerated autoloader, so a release re-uploads only the app. A build step that edits other files under `vendor/` is lost. This uses `COPY --exclude`, which needs BuildKit 0.25 or newer: Convox racks 3.23.1+ have it, and so does a current Docker (verified on Engine 29.7). Run `composer` and `npm` commands in development or CI, not in a running production container.

---

## Swoole

I recommend extending the octane command to set up a desired amount of workers.
Auto mode will base itself on the machine's CPU availability, colliding with whatever sizing you prepared for the container.

Issues of timeouts may appear especially on small machines due to extreme CPU splitting

---

## FrankenPHP

[FrankenPHP](https://frankenphp.dev/) has been a bit of a special child in this setup. It works, but there are things worth knowing before you adopt it.

**TL;DR** — FrankenPHP is in an awkward spot for the time being. Before adopting, make sure to read the [known issues](https://frankenphp.dev/docs/known-issues/) page.

### Key Differences

1. **Official image instead of Nginx proxy** — Unlike the other engines, FrankenPHP runs from the [official FrankenPHP Docker image](https://hub.docker.com/r/dunglas/frankenphp) instead of being proxied by Nginx.
2. **Port mapping** — Octane is exposed directly on port `8000`. I remapped it to `8080` for compatibility with the rest of the setup, but this breaks the silent convention that Octane runs on `8000`.
3. **No Alpine** — Alpine Linux images can't be used because [musl libc is slower with PHP ZTS mode](https://frankenphp.dev/docs/performance/#dont-use-musl). This only affects FrankenPHP because it requires ZTS (thread-safe) PHP. The other engines (FPM, RoadRunner, Swoole) run NTS (non-thread-safe) PHP, where musl's threading overhead is irrelevant.
4. **No supervisord** — Since FrankenPHP is exposed directly, there is no nginx and no process supervisor in the image. Development works exactly like the other engines minus nginx: `php artisan dev` is the container command and runs Octane plus the sidecars.
5. **Node.js from the official image** — Debian 13 (trixie) apt pins Node at 20.x, but `@laravel/multiplex` (which runs `php artisan dev`) requires ≥ 22.13. The image copies Node 24 from `node:24-trixie-slim` instead of installing the apt package.
6. **No nginx rules** — Octane's own Caddyfile serves the app, so what `confs/nginx/` adds on the other engines is missing: `X-Frame-Options` and `X-Content-Type-Options` (set them in a Laravel middleware), the deny rule for dotfiles in `public/`, `immutable` caching of `public/build/assets/`, and the access-log filter, so `/up` probes are logged too. A custom Caddyfile through Octane's `--caddyfile` option can add them; this repo doesn't ship one.

### Quirks

- **Composer + `php` binary** — There's an awkward issue where PHP is not properly referenced by Composer inside the FrankenPHP image. See: [Composer scripts referencing `php`](https://frankenphp.dev/docs/known-issues/#composer-scripts-referencing-php). The image installs that wrapper as `php`, with one change from the docs: it `exec`s FrankenPHP. The container command runs through it (`php artisan ...`), so without `exec` bash would be PID 1, ignore SIGTERM, and every stop would wait for the SIGKILL.
- **Composer with Xdebug** — Composer normally restarts PHP without Xdebug, through flags the wrapper cannot pass on. The development image sets `COMPOSER_ALLOW_XDEBUG=1` so Composer skips that restart and works, a little slower.
- **`octane:frankenphp` vs `octane:serve`** — The FrankenPHP docs suggest running `php artisan octane:frankenphp` directly instead of `php artisan octane:serve --server=frankenphp`. While functionally identical, the former does not load configuration from the standard `config/octane.php` file.
- **Double web server debate** — [Laravel Forge](https://forge.laravel.com/) appears to run FrankenPHP behind Nginx, similar to other Octane providers. Using a double web server can mask bugs, so this project uses the [official Docker approach recommended in the Laravel docs](https://laravel.com/framework/docs/master/octane#frankenphp-via-docker) instead. See also [this Octane issue](https://github.com/laravel/octane/issues/889) confirming Forge's Nginx setup.
- **Interactive Tinker does not work** — the `php artisan tinker` shell fails with `Call to undefined function cli_set_process_title()`. FrankenPHP embeds PHP as a library (ZTS build) and replaces the standard `php` binary with its own wrapper, which is incompatible with PsySH's interactive REPL. One-shot `php artisan tinker --execute="..."` works.

### Compose Volumes

The Caddy volumes below are **not** set by default, but they are needed in a single-server environment for HTTPS handling and other Caddy features. They persist the FrankenPHP container's **own** Caddy state (certs, ACME account) — unrelated to the local dev proxy, whose `caddy_data` volume the `caddy create` command already sets up. On Convox the load balancer terminates TLS, so they're unnecessary there.

```yaml
- caddy_data:/data
- caddy_config:/config
```

### What's Not Included


| Feature                                                                                     | Reason                                                                      |
| ------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------- |
| [Thread pool splitting](https://frankenphp.dev/docs/performance/#splitting-the-thread-pool) | Not configured — worth exploring for high-traffic workloads                |
| [X-Sendfile / large file serving](https://frankenphp.dev/docs/x-sendfile/)                  | Not needed in a Kubernetes setup where files are served from object storage |

> Most performance-related configuration is handled by the Octane server itself. See: [FrankenPHP Performance docs](https://frankenphp.dev/docs/performance/).

---

## TODO

- **PIE stays out of the Dockerfiles** (on hold). [PIE 1.5](https://thephp.foundation/blog/2026/10/07/pie-1-5-released/) (October 2026) installs several third-party extensions in one command and publishes a build-time binary image (`ghcr.io/php/pie:bin`). The old PHP 8.5 compile gap is also gone: `phpredis` 6.3, `swoole/swoole`, igbinary, and xdebug all publish PIE packages for 8.5. PIE still only installs Packagist `php-ext` packages. Bundled extensions (`ctype`, `curl`, `gd`, `intl`, `mbstring`, `pdo_mysql`, `zip`, FPM, and the rest of the Laravel set) stay on Alpine `apk` or FrankenPHP's `install-php-extensions`. Handing redis, igbinary, swoole, and xdebug to PIE beside that leaves two installers for four extensions, and on Alpine it throws away the prebuilt packages. Revisit only when one installer covers the whole set. `install-php-extensions` has not switched over ([mlocati/docker-php-extension-installer#1125](https://github.com/mlocati/docker-php-extension-installer/issues/1125) is still open).
- Stress test to find optimal/reference values in `convox.yml` (Kubernetes) and PHP-FPM/worker pool configurations (with tests on local rack). In particular `pm.max_children = 50`: it is high on purpose, so a traffic spike makes Convox scale pods instead of cutting requests off. A lower cap would queue requests in the FPM backlog rather than reject them, while 50 children above what a 1024 MB pod can hold gets the whole pod OOM-killed before autoscaling reacts. Measure the peak memory of a typical request and check `pm.max_children` ≈ (`scale.memory` − 128 OPcache − ~64) ÷ that peak (see [Sizing → Web](#web-app)).

---

## Additional Notes

- **Process supervision & restarts** — In the nginx-based images, supervisord manages each process with `autorestart=true`, `startsecs=1` and `startretries=10`. A process that crashes after running normally is restarted immediately and indefinitely. A process that keeps dying within a second of starting is retried 10 times with growing delays (1s, 2s, 3s…, about 55s total) and then left in `FATAL`. `stopasgroup` (nginx, php-fpm, dev) and `killasgroup` (all) send the stop and kill signals to the whole process group, so workers die with their master instead of keeping the socket or port. Octane gets `killasgroup` only: it stops its own workers on `TERM`, and a group-wide `TERM` would kill them mid-request. Stop signals and wait times are covered in [Timeouts & Shutdown](#app-shutdown).

  Those two settings work together and both are needed: `startretries` only counts crashes that happen inside `startsecs`, so the old `startretries=0` sent a process to `FATAL` on its first fast crash — a brief database outage could kill a process permanently while the container stayed up and the orchestrator saw nothing wrong.

  Reaching `FATAL` is intentional rather than a dead end. In production the `liveness` probe in `convox.yml` stops getting a healthy `/up` and Kubernetes replaces the pod, applying its own exponential backoff. Locally, `restart: unless-stopped` in `compose.yaml` covers the container exiting (which is how FrankenPHP fails, since it has no supervisord); a `FATAL` program under supervisord stays down until you restart the container, with the reason in the logs.

- **OPcache & FPM in production** — When running FPM in production, OPcache is enabled. This means that code changes made at runtime (e.g. via `docker exec`, even though you really should not do this) will not be reflected because PHP serves the cached opcodes. To force a full reload, gracefully restart the FPM master process:

```bash
kill -USR2 $(pgrep -o php-fpm)
```

This kills all FPM workers and respawns them with a clean OPcache state.

- [Laragear Preload](https://github.com/Laragear/Preload) did not seem worth the complexity in a Kubernetes environment.

---

## Special Thanks & Inspirations

- [Laravel Sail](https://github.com/laravel/sail)
- [TrafeX/docker-php-nginx](https://github.com/TrafeX/docker-php-nginx)
- [dunglas/symfony-docker](https://github.com/dunglas/symfony-docker)
