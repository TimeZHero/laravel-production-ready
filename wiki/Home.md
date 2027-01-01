Best practices for running Laravel in production, plus an opinionated local development setup that enhances [Laravel Sail](https://github.com/laravel/sail) (macOS).

Supports PHP-FPM and the Octane engines, with a sample [Convox](https://convox.com/) (Kubernetes) configuration.

This guide targets the latest Laravel release: check each feature against the version your app runs.

Follow the steps in order, and skip what you don't need.

## 1. [Copy the Files](Usage.md)

## 2. Choose the Engine

- [Pick one and set it up](Engines.md)
- [Check what changes with FrankenPHP](FrankenPHP.md)

## 3. Set Up Local Development

- [Run the app with Sail](Local-Development.md)
- [Give it an HTTPS domain](Local-Domains.md)
- [Add code style and static analysis](Tooling.md)
- [Set up the tests](Testing.md)

## 4. Configure the App

- [Turn on Laravel's safeguards](Application-Safeguards.md)
- [Trust the proxies](Trusted-Proxies.md)
- [Delay new dependency releases](Dependency-Cooldowns.md)
- [Set the variables and the release name](Environment-Variables.md)
- [Tune Redis](Redis.md)

## 5. Prepare for Production

Change only what your app needs.

- [Set the upload limits and headers](Production-Image.md)
- [See what a container does at start](Container-Startup.md)
- [Plan the migrations](Migrations.md)
- [Run scheduled tasks](Scheduler.md)
- [Set the time limits](Timeouts-and-Shutdown.md)
- [Size CPU and memory](Sizing.md)
- [Work with a read-only filesystem](Security-Context.md)

## 6. Deploy on Convox

- [Prepare the rack and the app](Deploying-on-Convox.md)
- [Update a rack already in use](Rack-Parameters.md)
- [Limit which variables each service gets](Environment-Scope.md)
- [Replace stored AWS keys](AWS-Pod-Identity.md)
- [Create the queue](Queue-on-SQS.md)
- [Roll back broken releases](Deploy-Failure-Detection.md)
- [Let development environments sleep](Development-Environments.md)
