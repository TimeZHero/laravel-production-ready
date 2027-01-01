## Install

1. Pest 5, which brings its own PHPUnit. Its defaults are in [Testing](Testing.md):

   ```bash
   sail composer remove --dev phpunit/phpunit
   sail composer require --dev "pestphp/pest:^5.0" --with-all-dependencies
   sail pest --init
   ```

2. Larastan and Pint:

   ```bash
   sail composer require --dev larastan/larastan laravel/pint
   ```

3. Copy [`stubs/phpstan.neon`](https://github.com/TimeZHero/laravel-production-ready/blob/main/stubs/phpstan.neon) to the project root.
4. Add one command for both checks to `composer.json`, then run `sail composer lint`:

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

## Good to Know

- **`sail pint --dirty` fails in a git worktree**: the container cannot see the repository. Run `sail pint` there.

---

← [Local Domains](Local-Domains.md) | [Home](Home.md) | [Testing](Testing.md) →
