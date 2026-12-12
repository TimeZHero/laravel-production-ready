Persistent connections, igbinary and lz4.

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

← [Sizing](Sizing.md) | [Home](Home.md) · Laravel best practices | [Trusted Proxies](Trusted-Proxies.md) →
