Pest defaults that make a test fail when it reaches the network, a shell or a real sleep, and that keep the suite fast.

Requires Laravel **13.50 or newer** (`composer.json`: `"laravel/framework": "^13.50"`): on older versions the missing traits are a fatal error. Install Pest first (see [Tooling](Tooling.md)).

1. Copy [`stubs/tests/TestCase.php`](https://github.com/TimeZHero/laravel-production-ready/blob/main/stubs/tests/TestCase.php) to `tests/TestCase.php`.
2. Copy [`stubs/tests/Pest.php`](https://github.com/TimeZHero/laravel-production-ready/blob/main/stubs/tests/Pest.php) to `tests/Pest.php`, or merge it into yours. If the default branch is not `main`, change it there.
3. Copy [`stubs/tests/Unit/ArchTest.php`](https://github.com/TimeZHero/laravel-production-ready/blob/main/stubs/tests/Unit/ArchTest.php) to `tests/Unit/ArchTest.php`.
4. Delete Laravel's two sample tests (`tests/Feature/ExampleTest.php` and `tests/Unit/ExampleTest.php`) and convert any other PHPUnit class with `sail composer require --dev pestphp/pest-plugin-drift` and `sail pest --drift`: Test Impact Analysis refuses to run next to them.
5. In CI, run `vendor/bin/pest --ci --parallel`. `--ci` ignores a forgotten `->only()`, which would otherwise pass the build after running a single test.

## Keep `APP_ENV` in `.env`

Laravel's own `phpunit.xml` sets `APP_ENV=testing`, and it works as it is, as long as `APP_ENV` lives in `.env`. Do not add it to `environment` in `compose.yaml`: a container variable wins over `phpunit.xml`, even with `force="true"`, so the suite would run as `local` and every POST without a CSRF token would return 419.

The same goes for any other variable. Be careful with `DB_*`: set on the container, it sends `RefreshDatabase` to your development database.

## Use the Production Database Engine

Laravel's `phpunit.xml` tests on SQLite in memory. The images have no SQLite driver, and SQLite accepts things MySQL and PostgreSQL refuse. Point the suite at a separate database on the server you already run locally:

```xml
<env name="DB_CONNECTION" value="mysql"/>
<env name="DB_DATABASE" value="testing"/>
```

Host and credentials still come from `.env`. Sail's database services create `testing` by themselves the first time they start.

## Nothing Real by Accident

Each guard throws, naming what was attempted. Fake it in the test that needs it:

| Guard                              | Blocks                                                                                       | In a test                                     |
| ---------------------------------- | -------------------------------------------------------------------------------------------- | --------------------------------------------- |
| `Http::preventStrayRequests()`     | Requests through the `Http` client                                                           | `Http::fake([...])`                           |
| `Process::preventStrayProcesses()` | Commands through the `Process` facade                                                        | `Process::fake([...])`                        |
| `Sleep::preventStraySleeping()`    | `Sleep`, and what uses it: HTTP retry delays, `retry()`, waiting for a cache lock or limiter | `Sleep::fake()`, then `Sleep::assertSlept...` |

- **`Http::fake()` does not skip retry delays**: a test of `Http::retry(3, 200)` needs `Sleep::fake()` too.
- **`Process::fake([])`** fakes nothing by itself: it switches the facade to fake mode, the only mode in which Laravel applies the prevention. Without it real commands still run.
- **`Validator::fakeDnsLookups()`** makes the `email:dns` and `active_url` rules skip the real lookup and accept any well-formed domain. Otherwise they need a network, and they reject the `example.com` addresses factories generate. To test a rejected domain, call `Validator::fakeDnsLookups(false)` in that test.
- **`auth.timebox_duration`** is `0` in tests. Laravel makes every failed login take 200 ms, so response time does not reveal whether an account exists. It does that with a sleep, so the sleep guard would fail every wrong-password test. Only tests change: production keeps the 200 ms.
- **`withoutVite()`** lets pages render without built assets, as on a CI job that runs no `npm run build`.
- **Opt out** in a single test with `Sleep::preventStraySleeping(false)` or `Http::allowStrayRequests()`.
- **Native `sleep()`** is not covered by the guard. `ArchTest.php` forbids it in the app's code, so sleeps go through `Sleep` and can be faked. Packages are not checked. It sits in `tests/Unit` because the stock `phpunit.xml` runs only `tests/Unit` and `tests/Feature`.

Pest binds this `TestCase` to `tests/Feature` only (`tests/Pest.php`). Unit tests run without the app and without the guards: a test that needs Laravel belongs in `Feature`.

## Faster Tests

| What                                  | Gain measured                                                              |
| ------------------------------------- | -------------------------------------------------------------------------- |
| Cached config, events and commands    | 400 tests, 80 commands, 80 listeners: about 2.1 s → 0.65 s (routes cached too) |
| Cached database connections           | 400 tests creating a user: PostgreSQL 4.4 s → 1.6 s, MySQL 2.2 s → 1.8 s      |
| `--parallel`                          | The same database tests: PostgreSQL 1.1 s, MySQL 1.3 s with 4 processes      |
| Test Impact Analysis, locally         | Only the tests your change affects run                                     |

### Cached Boot

Laravel boots again for every test. `WithCachedConfig`, `WithCachedEvents` and `WithCachedCommands` resolve those once per process and reuse them, in parallel runs too. Most of the gain is the config.

They are therefore the same for the whole run. `config([...])` inside a test still works and does not leak into the next one, but a test that changes an environment variable or writes a listener or command file sees no effect. Give that test a base class without the traits.

`WithCachedRoutes` is left out on purpose: with it, Test Impact Analysis links the route files only to the first test that loads them, and then reports a pass for tests that a route change broke. It would save about 1.4 ms per test with 300 routes.

### Cached Connections

With `RefreshDatabase` (uncomment it in `tests/Pest.php`), `WithCachedConnections` keeps the database connection open between tests instead of reconnecting for each one. Every test still runs in a transaction that is rolled back.

A rollback does not undo everything on a connection: session variables (`SET ...`), MySQL temporary tables and PostgreSQL session advisory locks now survive into the next test. Clean them up in the test that creates them.

### Test Impact Analysis

`tests/Pest.php` turns it on locally only. `sail pest` records which files each test uses, then runs the tests affected by your changes and replays the last result of the others. Its data is in `storage/framework/testing/tia`, so it survives a recreated container. It needs a coverage driver: the development image has Xdebug with `coverage` mode.

It is a shortcut for local feedback, not proof. Pest still calls it experimental, and we saw it miss a broken test after a failed run followed by an undo.

- Run everything with `sail pest --no-tia`, or `sail pest --fresh` to rebuild the data too.
- CI always runs the full suite, thanks to `--ci`.
- In a git worktree the container sees no repository, so the stub leaves it off and the full suite runs.

---

← [Tooling](Tooling.md) | [Home](Home.md) · Local development
