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

## When Redis Goes Down

Convox's containerized `redis` has one replica and no option for more. When its node is lost, Redis is gone for minutes and comes back empty.

**Cache, locks and rate limits** can fall back to the database with Laravel's `failover` store. In `config/cache.php`, put Redis first:

```php
'failover' => [
    'driver' => 'failover',
    'stores' => ['redis', 'database', 'array'],
],
```

In `config/database.php`, on both the `default` and `cache` Redis connections, add timeouts and change the stock `3` retries to `0`:

```php
'timeout' => 0.5,
'read_timeout' => 0.5,
'max_retries' => env('REDIS_MAX_RETRIES', 0),
```

Then set `CACHE_STORE=failover`. The timeouts are not optional: Redis connections have none by default, and a page then hung for more than 20 seconds instead of falling back. With them, a page with one cache write, one rate limit and one lock took:

| Redis                                              | Time per page |
| -------------------------------------------------- | ------------- |
| Up                                                 | 6 ms          |
| Refusing connections, once Kubernetes sees it gone | 9 ms          |
| Not answering, the first moments of a lost node    | about 6 s     |

- The database needs the stock `cache` and `cache_locks` tables, and takes the whole cache load meanwhile.
- The two stores are not in sync. Counters restart, a lock held in Redis is not seen in the database, and an entry left in the database by an earlier outage can be served again until it expires. Give entries a TTL.
- Cache tags don't work on the database store.
- `read_timeout` must stay above `block_for` if you also use Redis as a queue.

**Redis as a data store** (sets, sorted sets, streams, queues, Horizon, sessions you care about) has no fallback: nothing can replace data that only Redis had. Use a managed one with replicas, such as `elasticache-redis`.

---

← [Sizing](Sizing.md) | [Home](Home.md) · Laravel best practices | [Trusted Proxies](Trusted-Proxies.md) →
