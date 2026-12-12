Stateless, performant Docker images for Laravel, designed for Kubernetes and deployed via [Convox](https://convox.com/). Local development runs on [Laravel Sail](https://github.com/laravel/sail) and smooths over its known rough edges.

**Local development is opinionated towards macOS**, optimized for both simplicity and parity with the production environment.

This is not an application. It is a set of Dockerfiles, configs and snippets you copy into your own Laravel project. Most pages explain *why* a setting is the way it is, so you can keep it, change it, or drop it knowingly.

## Pick a Path

Each path is a short walkthrough: pages link to the next one at the bottom, and every page also stands on its own.

**New here?** Read [Getting Started](Getting-Started.md) first.

### Laravel Best Practices

Platform-agnostic: they apply wherever your containers run. Start here if you only want the good defaults.

1. [Application Safeguards](Application-Safeguards.md): strict models, one scheduler run per task, reading your own writes
2. [Dependency Cooldowns](Dependency-Cooldowns.md): keep compromised releases out of Composer and npm lock files
3. [Environment Variables](Environment-Variables.md): build args, runtime settings, release identity for Sentry
4. [Container Startup](Container-Startup.md): what the entrypoint does, and why it never clears caches
5. [Migrations](Migrations.md): migrating at boot without races, maintenance windows for breaking changes
6. [Scheduler](Scheduler.md): running `schedule:work` as a service, and the alternatives
7. [Timeouts and Shutdown](Timeouts-and-Shutdown.md): nested time limits and graceful drains for requests and jobs
8. [Sizing](Sizing.md): memory that lets PHP fail loudly before the pod is OOM-killed
9. [Redis](Redis.md): persistent connections, igbinary and lz4
10. [Trusted Proxies](Trusted-Proxies.md): the real scheme, host and client IP behind a proxy
11. [Security Context](Security-Context.md): read-only root, non-root user, no capabilities
12. [Production Image](Production-Image.md): values to review before the first deploy

### Local Development

1. [Local Development](Local-Development.md): Sail and `php artisan dev`
2. [Local Domains](Local-Domains.md): `https://<project>.localhost` through one shared Caddy proxy
3. [Tooling](Tooling.md): Pest, Pint and Larastan

### Engines

1. [Engines](Engines.md): PHP-FPM, RoadRunner, Swoole or FrankenPHP
2. [FrankenPHP](FrankenPHP.md): differences and known rough edges

### Deploying on Convox

1. [Deploying on Convox](Deploying-on-Convox.md): what `convox.yml` runs
2. [Rack Parameters](Rack-Parameters.md): rack-wide settings and which ones disrupt a live rack
3. [Environment Scope](Environment-Scope.md): each service gets only the variables it declares
4. [AWS Pod Identity](AWS-Pod-Identity.md): per-service IAM roles instead of shared keys
5. [Queue on SQS](Queue-on-SQS.md): a worker that scales to zero with KEDA
6. [Deploy Failure Detection](Deploy-Failure-Detection.md): roll back a broken release in seconds

### Project

- [Roadmap](Roadmap.md): open items and decisions on hold

## Special Thanks & Inspirations

- [Laravel Sail](https://github.com/laravel/sail)
- [TrafeX/docker-php-nginx](https://github.com/TrafeX/docker-php-nginx)
- [dunglas/symfony-docker](https://github.com/dunglas/symfony-docker)
