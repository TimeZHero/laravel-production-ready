Build arguments and runtime settings the images read, and how a release names the code it was built from.

The production image exposes the following environment variables:

| Variable     | Build Arg    | Description                                                    |
| ------------ | ------------ | -------------------------------------------------------------- |
| `COMMIT_SHA` | `COMMIT_SHA` | The Git commit SHA used to build the image                     |
| `GIT_TAG`    | `GIT_TAG`    | The Git tag used to build the image. Empty on a branch deploy  |
| `BRANCH`     | `BRANCH`     | The Git branch used to build the image                         |
| `ENGINE`     | `ENGINE`     | The engine to use:`fpm`, `swoole`, `roadrunner`, `frankenphp`  |

Runtime settings, set per service in `convox.yml`:

| Variable           | Default | Description                                                                                       |
| ------------------ | ------- | ------------------------------------------------------------------------------------------------- |
| `RUN_MIGRATIONS`   | `true`  | `true`: run migrations at container start. `wait`: start only once another container has run them. `false`: neither (see [Migrations](Migrations.md)) |
| `DEV_SETUP`        | unset   | Set to `true` by the development image only: installs missing dependencies at start and skips `optimize` |
| `PHP_MEMORY_LIMIT` | `128M`  | PHP `memory_limit` (see [Sizing](Sizing.md))                                                        |

Pass the build args at build time (adjust `ENGINE` to match your chosen engine):

```bash
# Gitlab CI

convox deploy --build-args "COMMIT_SHA=$CI_COMMIT_SHA" --build-args "GIT_TAG=$CI_COMMIT_TAG" --build-args "BRANCH=$CI_COMMIT_REF_NAME" --build-args "ENGINE=swoole"
```

`CI_COMMIT_TAG` is only set when the pipeline itself was triggered by a tag. A deploy from `master` leaves `GIT_TAG` empty, even if some older commit on that branch is tagged. That is what you want: the release should name the code you built, and a branch tip usually has no tag of its own.

Copy [`stubs/config/deployment.php`](https://github.com/TimeZHero/laravel-production-ready/blob/main/stubs/config/deployment.php) to `config/deployment.php` in the app. It turns those variables into one release string: `package@version` when `GIT_TAG` is set (a leading `v` is stripped, so `v1.4.0` becomes `myapp@1.4.0`), and the bare commit SHA otherwise. For Sentry, use `config('deployment.release')`.

`env()` inside a config file is resolved when `config:cache` runs and then baked in, so it works in production. `env()` anywhere else returns `null` once the config is cached, which is why the release is read back through `config()`.

---

← [Dependency Cooldowns](Dependency-Cooldowns.md) | [Home](Home.md) · Laravel best practices | [Container Startup](Container-Startup.md) →
