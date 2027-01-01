Needs Pest 5 from [Tooling](Tooling.md).

## Setup

1. Copy [`stubs/tests/TestCase.php`](https://github.com/TimeZHero/laravel-production-ready/blob/main/stubs/tests/TestCase.php) to `tests/TestCase.php`.
2. Copy [`stubs/tests/Pest.php`](https://github.com/TimeZHero/laravel-production-ready/blob/main/stubs/tests/Pest.php) to `tests/Pest.php`, or merge it into yours. In it:
   - Uncomment `RefreshDatabase` if your tests use the database.
   - Change the default branch if it is not `main`.
3. Copy [`stubs/tests/Unit/ArchTest.php`](https://github.com/TimeZHero/laravel-production-ready/blob/main/stubs/tests/Unit/ArchTest.php) to `tests/Unit/ArchTest.php`.
4. Delete Laravel's two `ExampleTest.php` files. Convert any other PHPUnit test, or Test Impact Analysis won't run:

   ```bash
   sail composer require --dev pestphp/pest-plugin-drift
   sail pest --drift
   ```

5. Check that `phpunit.xml` uses the same kind of database as production, not SQLite. Sail creates `testing` by itself:

   ```xml
   <env name="DB_CONNECTION" value="mysql"/>
   <env name="DB_DATABASE" value="testing"/>
   ```

6. In CI, run `vendor/bin/pest --ci --parallel`. `--ci` ignores a forgotten `->only()`.

**Never set `APP_ENV` or `DB_*` in `compose.yaml`.** Container variables win over `phpunit.xml`: tests would run as `local`, or wipe your development database.

## Blocked in Tests

A test fails when it does one of these for real:

| Blocked | Fake it with |
| --- | --- |
| HTTP requests | `Http::fake([...])` |
| Shell commands | `Process::fake([...])` |
| Sleeps, including `retry()`, HTTP retries and waiting for a lock | `Sleep::fake()` |

- Allow it in one test with `Http::allowStrayRequests()` or `Sleep::preventStraySleeping(false)`.
- `Http::retry()` needs `Sleep::fake()` as well as `Http::fake()`.
- PHP's own `sleep()` can't be blocked, so `ArchTest.php` forbids it in the app's code.
- `email:dns` and `active_url` accept any well-formed domain. To test a rejected one, call `Validator::fakeDnsLookups(false)`.
- Only `tests/Feature` has these guards. A test that needs Laravel belongs there.

## Test Impact Analysis

Locally, `sail pest` runs only the tests your changes affect. CI always runs them all.

- It is experimental and can miss a broken test. Run everything with `sail pest --no-tia`, or `sail pest --fresh` to rebuild its data too.
- In a git worktree it is off, and the full suite runs.

## Good to Know

The stubs keep config, events, commands and database connections between tests for speed. So:

- **Changing an environment variable, or writing a listener or command file, has no effect inside a test.** Use a base class without the `WithCached…` traits. `config([...])` works as usual.
- **Some database state survives the rollback:** session variables (`SET ...`), MySQL temporary tables, PostgreSQL advisory locks. Clean them up in the test that creates them.
- **`WithCachedRoutes` is left out on purpose**: with it, Test Impact Analysis passes tests that a route change broke.

---

← [Tooling](Tooling.md) | [Home](Home.md) | [Application Safeguards](Application-Safeguards.md) →
