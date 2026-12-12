Run the app locally with Sail and `php artisan dev`: one container serves the app and runs the queue, scheduler, Vite and log tailing.

## Sail Setup

1. Install [Laravel Sail](https://laravel.com/framework/docs/master/sail) in your project and publish the assets.
2. Publish the Sail binary. This lets new developers skip running `composer install` right after cloning just to get Sail working. It should be updated every time the Sail version is updated.

```bash
php artisan vendor:publish --provider="Laravel\\Sail\\SailServiceProvider" --tag=sail-bin
chmod +x sail
```

3. Add this to your `composer.json` to automate updating the binary on every `composer update`:

```json
{
    "scripts": {
        "post-update-cmd": [
            "@php artisan vendor:publish --provider=\"Laravel\\Sail\\SailServiceProvider\" --tag=sail-bin --force 2>/dev/null || true",
            "chmod +x sail 2>/dev/null || true"
        ]
    }
}
```

4. Update the alias in your shell config (`~/.zshrc` for Zsh, `~/.bashrc` for Bash) so it picks up the local binary when available:

```bash
alias sail='bash $([ -f sail ] && echo sail || echo vendor/bin/sail)'
```

## Dev Processes

The dev command is [`php artisan dev`](https://laravel.com/docs/artisan#the-dev-command), automatically running queue, scheduler, Vite dev server and Pail log tailing.

Use Laravel **13.36 or newer**. `php artisan dev` itself runs from 13.16, and 13.25 selects inline output when the process has no TTY. 13.36 is the floor for this guide: [Application Safeguards](Application-Safeguards.md) sets `Worker::$flushStickyConnections`, which does not exist before that release.

Create a `DevServiceProvider`, register it in `bootstrap/providers.php`, and register whatever your project needs in `boot()` (`reverb:start`, `horizon:listen`, `stripe listen ...`)

The following configuration is compatible for whatever engine (PHP runtime) you decide to use. Feel free to simplify it if you do not want to support all engines in your code

```php
use Illuminate\Foundation\DevCommands;
use Illuminate\Support\Facades\App;

if (App::isLocal()) {
    $engine = env('OCTANE_SERVER');

    if ($engine) {
        $port = env('OCTANE_PORT', 8000);
        DevCommands::artisan("octane:start --watch --server={$engine} --port={$port}", 'server');
    } else {
        // | cat: php-fpm can't open /dev/stderr when stderr is a socket (multiplex)
        DevCommands::register('php-fpm -F 2>&1 | cat', 'server');
    }

    DevCommands::artisan('schedule:work', 'scheduler');
}
```

The `server` registration overrides the framework's default single-threaded `php artisan serve`.

---

[Home](Home.md) · Local development | [Local Domains](Local-Domains.md) →
