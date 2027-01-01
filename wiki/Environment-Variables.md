## Build Arguments

```bash
# Gitlab CI

convox deploy --build-args "COMMIT_SHA=$CI_COMMIT_SHA" --build-args "GIT_TAG=$CI_COMMIT_TAG" --build-args "BRANCH=$CI_COMMIT_REF_NAME" --build-args "ENGINE=roadrunner"
```

| Argument | Value |
| --- | --- |
| `ENGINE` | `fpm`, `swoole`, `roadrunner`, `frankenphp` |
| `COMMIT_SHA` | The commit being built |
| `GIT_TAG` | The tag being built. Empty on a branch deploy |
| `BRANCH` | The branch being built |

All except `ENGINE` are also environment variables in the container.

## Runtime Variables

Set per service in `convox.yml`:

| Variable | Default | Effect |
| --- | --- | --- |
| `RUN_MIGRATIONS` | `true` | `true` runs them at start, `wait` waits for another container to run them, `false` does neither. See [Migrations](Migrations.md) |
| `PHP_MEMORY_LIMIT` | `128M` | See [Sizing](Sizing.md) |
| `OCTANE_OPTIONS` | empty | Extra `octane:start` options. See [Engines](Engines.md#octane-workers) |

## Release Name

1. Copy [`stubs/config/deployment.php`](https://github.com/TimeZHero/laravel-production-ready/blob/main/stubs/config/deployment.php) to `config/deployment.php`.
2. For Sentry, in `config/sentry.php`:

   ```php
   'release' => config('deployment.release'),
   ```

With `APP_NAME=MyApp`, tag `v1.4.0` becomes `myapp@1.4.0`. Without a tag it is the commit SHA.

## Frontend Variables

`VITE_*` variables are read when the image is built, and `.env` is not in the image. For each one you use:

1. Add `ARG VITE_APP_NAME` to the `build` stage of the `Dockerfile`, before `npm run build`.
2. Set its value with `convox env set`.

## Good to Know

- **`env()` works only inside config files** in production: elsewhere it returns `null`, because the config is cached.
- **`GIT_TAG` is empty on a branch even if its last commit is tagged**: GitLab sets it only for pipelines started by a tag.

---

← [Dependency Cooldowns](Dependency-Cooldowns.md) | [Home](Home.md) | [Redis](Redis.md) →
