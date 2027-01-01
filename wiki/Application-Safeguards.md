Guarantees the application enforces on its own, whatever runs it: strict models, no destructive database commands, one scheduler run per task, and reading your own writes.

Infrastructure settings like a fixed `scale.count` only cover the services defined in *this repo's* `convox.yml`, and rolling deploys briefly run old and new Processes side by side. For safety that travels with the application regardless of how it's hosted, enforce the guarantees inside `AppServiceProvider::boot()`.

This section isn't scheduler-specific — it's a home for any cross-cutting safeguard the app should enforce on its own, independent of the infrastructure running it:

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

On each database connection in `config/database.php` (`mysql`, `pgsql`, …):

```php
'sticky' => true,
'mask_bindings_in_exception_messages' => ! env('APP_DEBUG', false),
```

On each connection in `config/queue.php`, change the stock `false`:

```php
'after_commit' => true,
```

In `bootstrap/app.php`:

```php
->withMiddleware(function (Middleware $middleware): void {
    $middleware->authenticateSessions();
})
->withExceptions(function (Exceptions $exceptions): void {
    $exceptions->dontReportDuplicates();
})
```

What each one does:

- **`Date::use(CarbonImmutable::class)`** makes `now()` and model dates immutable, so `$order->created_at->addDay()` returns a new date instead of silently changing the model. In an existing app, first look for date calls whose result is not assigned: they stop having any effect.
- **`Model::shouldBeStrict()`** turns three silent Eloquent mistakes into exceptions outside production: lazy loading (N+1 queries), filling an attribute that isn't in `$fillable` (instead of silently dropping it), and reading an attribute that wasn't selected. Production keeps the lenient behavior, so a missed case degrades instead of failing a request.
- **`FormRequest::failOnUnknownFields()`** rejects, outside production, a body field that has no rule in the form request: a normal 422 validation error, so a forgotten rule shows up in development and in tests. Query parameters, `_token` and `_method` are ignored. Production keeps accepting the request and leaves the field out of `validated()`. For a field checked elsewhere, such as a CAPTCHA token read by a middleware, add a rule or put `#[FailOnUnknownFields(false)]` on the form request.
- **`DB::prohibitDestructiveCommands()`** makes `migrate:fresh`, `migrate:refresh`, `migrate:reset`, `migrate:rollback` and `db:wipe` refuse to run in production, `--force` included.
  - `php artisan migrate` is not affected: a migration that drops a column or a table still runs on deploy.
  - `migrate:rollback` is blocked too. To undo a migration in production, ship a new one that reverses it.
- **`Password::defaults()`** sets the production rule behind `Password::default()`, following the [OWASP recommendations](https://cheatsheetseries.owasp.org/cheatsheets/Authentication_Cheat_Sheet.html): length instead of required symbols, and no password found in a known breach.
  - 15 characters is for a password used alone. With mandatory MFA, 8 is enough.
  - `uncompromised()` calls the Have I Been Pwned API, sending only the first 5 characters of the password's hash. If the API is down, the password is accepted.
  - It applies only where a validation rule uses `Password::default()`, and only to new passwords. Outside production Laravel's 8-character default stays, so seeded passwords keep working.
- **`Schedule::alwaysOnOneServer()`** locks every task so only one Process runs it per tick, including the deploy overlap and any later scale-up.
  - `CACHE_STORE` must be shared (`redis` or `database`). `file` and `array` are per container, so every container takes its own lock and runs the task.
  - Maintenance mode and queue/schedule pauses use the same store: `convox.yml` leaves `APP_MAINTENANCE_STORE` empty, which falls back to `CACHE_STORE`.
  - Name every closure (`->name('...')`). Unnamed ones are skipped and run on every server.
- **`'sticky' => true`** sends later reads on that connection to the write host after a write, so the same process sees the row it just wrote. It only changes routing when the connection has a separate read host; with a single host it is a no-op. Octane clears the flag before every HTTP request.
  - It covers one request only. If you do have a read replica, the page opened right after a save can still read old data. Add `$middleware->web(append: PreventStaleDatabaseReads::class)` (`Illuminate\Foundation\Http\Middleware`): for 2 seconds after a write, that user's session reads from the write host too. It covers the default connection, and only routes with a session.
- **`mask_bindings_in_exception_messages`** keeps query values out of database error messages (`where email = ?`), and so out of logs and Sentry, whenever debug is off. The stock `config/database.php` lacks this key, so setting `DB_MASK_BINDINGS` alone has no effect. The database's own text is not masked: MySQL still prints the value in `Duplicate entry '…'`.
- **`'after_commit' => true`** sends a job dispatched inside a transaction only once the transaction commits. With the stock `false`, a worker can pick it up before the row it needs exists, and a rollback leaves the job queued for data that was never saved. It also covers queued listeners, mail and notifications. Outside a transaction nothing changes.
- **`authenticateSessions()`** logs a user out of their other sessions when their password changes, so a stolen session does not survive a reset. The session that made the change stays logged in. Use Laravel 13.50 or newer: before it, a session restored from the "remember me" cookie was not logged out.
- **`dontReportDuplicates()`** reports the same exception object once, for code that calls `report($exception)` and then rethrows it.
- **`Worker::$flushStickyConnections = true`** (Laravel 13.36+) clears that same flag before every queued job. `queue:work` is one long-lived process, so without the reset a single job that writes sends every later job on that worker to the primary until the process is recycled — a deploy, `--max-time`, or a crash. A job that must read a row an earlier job just wrote belongs in a chain or a batch: once more than one worker is running, landing on the same process is not an ordering guarantee. The static property does not exist before 13.36, and assigning it fatals.

---

[Home](Home.md) · Laravel best practices | [Dependency Cooldowns](Dependency-Cooldowns.md) →
