## Which One

| Where | Engine | Why |
| --- | --- | --- |
| Development | `fpm` | Octane takes a moment to reload after every save, even with `--watch` |
| Production | `roadrunner` | The most stable Octane engine in our experience |

`swoole` and `frankenphp` also work. Read [FrankenPHP](FrankenPHP.md) before choosing it. OpenSwoole is not supported.

## Setup

1. **Development:** set `ENGINE` under `build.args` in `compose.yaml`: `fpm`, `swoole`, `roadrunner` or `frankenphp`.
2. **Production:** pass it as a [build argument](Environment-Variables.md#build-arguments). Without it you get `fpm`.

For an Octane engine, also:

1. [Install Octane](https://laravel.com/docs/octane#installation) and choose the same engine.
2. Delete `OCTANE_SERVER` from `.env`. The image sets it, and with `fpm` in development it would start the wrong server.
3. Set the [number of workers](#octane-workers) for production.
4. If you also use it in development, install what `--watch` needs: `npm install --save-dev chokidar`.

## Octane Workers

By default Octane starts one worker per CPU of the server, not of the container. Add the number to the `app` service in `convox.yml`:

```yaml
environment:
  - OCTANE_OPTIONS=--workers=4
```

The memory they need is in [Sizing](Sizing.md#web-app).

---

← [Usage](Usage.md) | [Home](Home.md) | [FrankenPHP](FrankenPHP.md) →
