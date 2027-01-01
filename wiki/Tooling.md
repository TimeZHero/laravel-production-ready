Pest, Pint and Larastan, with one `lint` command.

Pest for tests (defaults in [Testing](Testing.md)), Pint for code style, Larastan for static analysis:

```bash
sail composer require pestphp/pest --dev --with-all-dependencies
sail pest --init
sail composer require --dev larastan/larastan laravel/pint
```

- **Pest with Test Impact Analysis** — locally Pest runs only the tests affected by your changes; CI runs the full suite. Setup and limits are in [Testing](Testing.md#test-impact-analysis). It needs a coverage driver: the development image runs Xdebug with `xdebug.mode=debug,coverage` ([`confs/xdebug.ini`](https://github.com/TimeZHero/laravel-production-ready/blob/main/confs/xdebug.ini)).
- **Larastan** — copy [`stubs/phpstan.neon`](https://github.com/TimeZHero/laravel-production-ready/blob/main/stubs/phpstan.neon) to the project root.
- **Pint** — run it on the whole project (`sail pint`). `--dirty` works only in the main checkout: in a git worktree, `.git` is a pointer to a host path the container cannot see, so git-based options fail inside it.

Run both checks with one command by adding a `lint` script to `composer.json`, then `sail composer lint`:

```json
{
    "scripts": {
        "lint": [
            "@php vendor/bin/pint --test",
            "@php vendor/bin/phpstan analyse --memory-limit=1G"
        ]
    }
}
```

---

← [Local Domains](Local-Domains.md) | [Home](Home.md) · Local development | [Testing](Testing.md) →
