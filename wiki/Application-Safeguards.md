Guarantees the application enforces on its own, whatever runs it: strict models, one scheduler run per task, and reading your own writes.

Infrastructure settings like a fixed `scale.count` only cover the services defined in *this repo's* `convox.yml`, and rolling deploys briefly run old and new Processes side by side. For safety that travels with the application regardless of how it's hosted, enforce the guarantees inside `AppServiceProvider::boot()`.

This section isn't scheduler-specific — it's a home for any cross-cutting safeguard the app should enforce on its own, independent of the infrastructure running it:

```php
<?php

namespace App\Providers;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Queue\Worker;
use Illuminate\Support\Facades\Schedule;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    public function boot(): void
    {
        Model::shouldBeStrict(! $this->app->isProduction());

        Schedule::alwaysOnOneServer();

        Worker::$flushStickyConnections = true;
    }
}
```

On each database connection in `config/database.php` (`mysql`, `pgsql`, …), also read your own writes for the rest of that process:

```php
'sticky' => true,
```

- **`Model::shouldBeStrict()`** turns three silent Eloquent mistakes into exceptions outside production: lazy loading (N+1 queries), filling an attribute that isn't in `$fillable` (instead of silently dropping it), and reading an attribute that wasn't selected. Production keeps the lenient behavior, so a missed case degrades instead of failing a request.
- **`Schedule::alwaysOnOneServer()`** locks every task so only one Process runs it per tick, including the deploy overlap and any later scale-up.
  - `CACHE_STORE` must be shared (`redis` or `database`). `file` and `array` are per container, so every container takes its own lock and runs the task.
  - Maintenance mode and queue/schedule pauses use the same store: `convox.yml` leaves `APP_MAINTENANCE_STORE` empty, which falls back to `CACHE_STORE`.
  - Name every closure (`->name('...')`). Unnamed ones are skipped and run on every server.
- **`'sticky' => true`** sends later reads on that connection to the write host after a write, so the same process sees the row it just wrote. It only changes routing when the connection has a separate read host; with a single host it is a no-op. Octane clears the flag before every HTTP request.
- **`Worker::$flushStickyConnections = true`** (Laravel 13.36+) clears that same flag before every queued job. `queue:work` is one long-lived process, so without the reset a single job that writes sends every later job on that worker to the primary until the process is recycled — a deploy, `--max-jobs`, or a crash. A job that must read a row an earlier job just wrote belongs in a chain or a batch: once more than one worker is running, landing on the same process is not an ordering guarantee. The static property does not exist before 13.36, and assigning it fatals.

---

[Home](Home.md) · Laravel best practices | [Dependency Cooldowns](Dependency-Cooldowns.md) →
