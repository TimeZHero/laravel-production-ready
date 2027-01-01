## Sail

1. Publish the `sail` binary into the project, so a fresh clone can start without `composer install`:

   ```bash
   php artisan vendor:publish --provider="Laravel\\Sail\\SailServiceProvider" --tag=sail-bin
   chmod +x sail
   ```

2. Keep it updated: append these two lines to `post-update-cmd` in `composer.json`:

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

3. Point your shell alias (`~/.zshrc` or `~/.bashrc`) at it:

   ```bash
   alias sail='bash $([ -f sail ] && echo sail || echo vendor/bin/sail)'
   ```

4. In `compose.yaml`, your database mounts a `create-testing-database` script from `vendor/`. Copy that file into the project, for example in `docker/`, and mount the copy. On a fresh clone `vendor/` does not exist yet, and the database would fail to start.

## Dev Processes

The container runs [`php artisan dev`](https://laravel.com/docs/artisan#the-dev-command): app server, queue, scheduler, Vite and logs together.

1. Create the provider:

   ```bash
   php artisan make:provider DevServiceProvider
   ```

2. Import `Illuminate\Foundation\DevCommands` and `Illuminate\Support\Facades\App`, and put this in `boot()`. It works with every engine:

   ```php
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

- Add your own processes the same way: `reverb:start`, `horizon:listen`, `stripe listen ...`
- No frontend? Add `DevCommands::except('vite')`.

Start the app at the end of the next page, [Local Domains](Local-Domains.md).

---

← [FrankenPHP](FrankenPHP.md) | [Home](Home.md) | [Local Domains](Local-Domains.md) →
