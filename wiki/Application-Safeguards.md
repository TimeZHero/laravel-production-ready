## Setup

1. `app/Providers/AppServiceProvider.php`:

```php
<?php

namespace App\Providers;

use Carbon\CarbonImmutable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Queue\Worker;
use Illuminate\Support\Facades\Date;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schedule;
use Illuminate\Support\ServiceProvider;
use Illuminate\Validation\Rules\Password;

class AppServiceProvider extends ServiceProvider
{
    public function boot(): void
    {
        Date::use(CarbonImmutable::class);

        Model::shouldBeStrict(! $this->app->isProduction());

        FormRequest::failOnUnknownFields(! $this->app->isProduction());

        DB::prohibitDestructiveCommands($this->app->isProduction());

        Password::defaults(fn (): ?Password => $this->app->isProduction()
            ? Password::min(15)->max(64)->uncompromised()
            : null);

        Schedule::alwaysOnOneServer();

        Worker::$flushStickyConnections = true;
    }
}
```

2. `config/database.php`, on each connection:

```php
'sticky' => true,
'mask_bindings_in_exception_messages' => ! env('APP_DEBUG', false),
```

3. `config/queue.php`, on each connection:

```php
'after_commit' => true,
```

4. `bootstrap/app.php`. Add these lines inside the existing calls:

```php
->withMiddleware(function (Middleware $middleware): void {
    $middleware->authenticateSessions();
})
->withExceptions(function (Exceptions $exceptions): void {
    $exceptions->dontReportDuplicates();
})
```

5. Set `CACHE_STORE` to a store all containers share (`redis`, `database` or [`failover`](Redis.md#when-redis-goes-down)), not `file` or `array`.

## What Each One Does

| Setting | Effect |
| --- | --- |
| `Date::use(CarbonImmutable::class)` | `$order->created_at->addDay()` returns a new date instead of changing the model |
| `Model::shouldBeStrict()` | Outside production, throws on N+1 queries, on attributes missing from `$fillable` and on attributes that were not selected |
| `FormRequest::failOnUnknownFields()` | Outside production, a field without a rule is a 422 |
| `DB::prohibitDestructiveCommands()` | Blocks `migrate:fresh`, `migrate:refresh`, `migrate:reset`, `migrate:rollback` and `db:wipe` in production, even with `--force` |
| `Password::defaults()` | [OWASP rules](https://cheatsheetseries.owasp.org/cheatsheets/Authentication_Cheat_Sheet.html) in production: long, and not in a known breach |
| `Schedule::alwaysOnOneServer()` | A scheduled task runs once, even while a deploy runs two schedulers |
| `Worker::$flushStickyConnections` | A job that writes does not send the worker's later jobs to the primary database |
| `sticky` | With a read replica, a request reads back what it just wrote |
| `mask_bindings_in_exception_messages` | Keeps query values out of logs and Sentry |
| `after_commit` | A job dispatched in a transaction waits for the commit, and is dropped on rollback |
| `authenticateSessions()` | Changing the password logs out the user's other sessions |
| `dontReportDuplicates()` | An exception reported and then rethrown is logged once |

## Good to Know

- **Immutable dates in an existing app:** first look for date calls whose result is not assigned. They stop having any effect.
- **Fields checked outside the form request**, such as a CAPTCHA token: add a rule, or put `#[FailOnUnknownFields(false)]` on the request.
- **Migrations that drop columns or tables still run** on deploy. To undo one in production, ship a new migration.
- **`Password::default()` must be in your validation rules**, or nothing changes. With mandatory MFA, 8 characters are enough. If the breach check (Have I Been Pwned) is down, the password is accepted.
- **Scheduled closures need a name** (`->name('...')`), or they run on every server.
- **The page opened right after a save can still read old data** from a replica: `sticky` covers one request. Add `$middleware->web(append: PreventStaleDatabaseReads::class)` (`Illuminate\Foundation\Http\Middleware`).
- **A job that needs what an earlier job wrote** belongs in a chain or a batch.
- **`DB_MASK_BINDINGS` alone does nothing**: Laravel's stock config has no such key. MySQL also still prints the value in `Duplicate entry '…'`.

---

← [Testing](Testing.md) | [Home](Home.md) | [Trusted Proxies](Trusted-Proxies.md) →
