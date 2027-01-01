# Production-Ready Docker Images for Laravel

Stateless, performant Laravel images designed for Kubernetes and deployed via [Convox](https://convox.com/).

Includes an ideal local environment by leveraging [Laravel Sail](https://github.com/laravel/sail) and tries to address its known minor issues.

**Local development is opinionated towards MacOS**, optimized for both simplicity and parity with the production environment.

This repository is **not interactive**: copy the `Dockerfile` (or `Dockerfile.frankenphp`) and the configs you need into your project, and review them for your use case.

## Documentation

The guide lives in the **[wiki](https://github.com/TimeZHero/laravel-production-ready/wiki)**. Its source is the [`wiki/`](wiki/) folder of this repository, published on every push to `main`.

- [Usage](wiki/Usage.md): what to copy into your project
- [Laravel best practices](wiki/Application-Safeguards.md): safeguards, dependency cooldowns, startup and migrations, scheduler, timeouts, sizing, hardening. They apply on any platform
- [Local development](wiki/Local-Development.md): Sail, `php artisan dev`, `https://<project>.localhost` domains, tooling, test defaults
- [Engines](wiki/Engines.md): PHP-FPM, RoadRunner, Swoole or FrankenPHP
- [Deploying on Convox](wiki/Deploying-on-Convox.md): rack and app settings, [credentials without stored keys](wiki/AWS-Pod-Identity.md) (Pod Identity on AWS, OIDC tokens elsewhere), SQS queue, deploy failure detection, dev environments that sleep when idle

| Engine     | Dockerfile              | Proxy |
| ---------- | ----------------------- | ----- |
| fpm        | `Dockerfile`            | nginx |
| roadrunner | `Dockerfile`            | nginx |
| swoole     | `Dockerfile`            | nginx |
| frankenphp | `Dockerfile.frankenphp` | Caddy |

Each engine has a `production` and a `development` build target.
