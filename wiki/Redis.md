## Setup

In `config/database.php`, add these two lines to `redis.options`. They make stored values smaller, and the images support both:

```php
'serializer' => Redis::SERIALIZER_IGBINARY,
'compression' => Redis::COMPRESSION_LZ4,
```

On an app already in production, empty Redis when you deploy this: the old values can't be read. That also logs users out and drops queued jobs, if you keep those in Redis.

`compose.yaml` and `convox.yml` already set `REDIS_PERSISTENT=true`, so each worker keeps its connection open between requests.

## When Redis Goes Down

Convox's containerized Redis has one replica and no disk: if its server is lost, it is gone for minutes and comes back empty.

- **Queues, sessions and data you can't lose:** use a managed Redis with replicas, such as `elasticache-redis`.
- **Cache, locks and rate limits** can fall back to the database:

  1. In `config/cache.php`, put Redis first:

     ```php
     'failover' => [
         'driver' => 'failover',
         'stores' => ['redis', 'database', 'array'],
     ],
     ```

  2. In `config/database.php`, on the `default` and `cache` Redis connections. `max_retries` is already there, change its default:

     ```php
     'timeout' => 0.5,
     'read_timeout' => 0.5,
     'max_retries' => env('REDIS_MAX_RETRIES', 0),
     ```

  3. Set `CACHE_STORE=failover`, and keep Laravel's `cache` and `cache_locks` tables.

## Good to Know

- **Without the timeouts there is no fallback:** pages hang for more than 20 seconds. With them, a page takes about 6 seconds in the first moments of an outage, then goes back to normal.
- **The two stores are not in sync.** During an outage counters restart and locks held in Redis are not seen. Give every cache entry a TTL, or an old one can come back in the next outage.
- **Cache tags don't work** on the database store.
- **If Redis is also your queue**, keep `read_timeout` above `block_for`.

---

← [Environment Variables](Environment-Variables.md) | [Home](Home.md) | [Production Image](Production-Image.md) →
