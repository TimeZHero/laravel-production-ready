Choose between PHP-FPM, RoadRunner, Swoole and FrankenPHP, and configure Compose for it.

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
> - **Production** — If you don't have a strong preference, go with `roadrunner`. It's the most stable and reliable Octane driver in my experience — mature, predictable under load, and with fewer surprises than the alternatives. FrankenPHP has a few rough edges and may not be mature enough for every workload yet (see the [FrankenPHP section](FrankenPHP.md)).

> **Why not OpenSwoole?**
>
> There were enough rough edges that I decided not to support it.

## Swoole

I recommend extending the octane command to set up a desired amount of workers.
Auto mode will base itself on the machine's CPU availability, colliding with whatever sizing you prepared for the container.

Issues of timeouts may appear especially on small machines due to extreme CPU splitting

Worker counts and the memory they need are in [Sizing](Sizing.md#web-app).

---

[Home](Home.md) · Engines | [FrankenPHP](FrankenPHP.md) →
