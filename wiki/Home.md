Best practices for running Laravel in production, plus an opinionated local development setup that enhances [Laravel Sail](https://github.com/laravel/sail) (macOS).

Supports PHP-FPM and the Octane engines, with a sample [Convox](https://convox.com/) (Kubernetes) configuration.

Copy what you need into your project: most pages explain *why* a setting is the way it is, so you can keep, change or drop it knowingly.

## Table of Contents

- [Usage](Usage.md)

### Laravel Best Practices

1. [Application Safeguards](Application-Safeguards.md)
2. [Dependency Cooldowns](Dependency-Cooldowns.md)
3. [Environment Variables](Environment-Variables.md)
4. [Container Startup](Container-Startup.md)
5. [Migrations](Migrations.md)
6. [Scheduler](Scheduler.md)
7. [Timeouts and Shutdown](Timeouts-and-Shutdown.md)
8. [Sizing](Sizing.md)
9. [Redis](Redis.md)
10. [Trusted Proxies](Trusted-Proxies.md)
11. [Security Context](Security-Context.md)
12. [Production Image](Production-Image.md)

### Local Development

1. [Local Development](Local-Development.md)
2. [Local Domains](Local-Domains.md)
3. [Tooling](Tooling.md)
4. [Testing](Testing.md)

### Engines

1. [Engines](Engines.md)
2. [FrankenPHP](FrankenPHP.md)

### Deploying on Convox

1. [Deploying on Convox](Deploying-on-Convox.md)
2. [Rack Parameters](Rack-Parameters.md)
3. [Environment Scope](Environment-Scope.md)
4. [AWS Pod Identity](AWS-Pod-Identity.md)
5. [Queue on SQS](Queue-on-SQS.md)
6. [Deploy Failure Detection](Deploy-Failure-Detection.md)
7. [Development Environments](Development-Environments.md)

---

[Roadmap](Roadmap.md): open items and decisions on hold
