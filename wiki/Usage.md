## Copy the Files

1. Install [Laravel Sail](https://laravel.com/docs/sail), which creates `compose.yaml`.
2. Copy `Dockerfile` (or `Dockerfile.frankenphp`), `confs/` and `scripts/` into your project root.
3. Copy `.dockerignore`, `.gitignore` and `.gitattributes` from `editor/` into your project root.
   - If your `.gitignore` lists `/resources/js/actions`, `/resources/js/routes` and `/resources/js/wayfinder` (Laravel's Inertia starter kits), keep those lines.
4. Merge this repo's `compose.yaml` into yours:
   - From Sail's `laravel.test`, remove `build.context`, `image`, `ports` and the `/var/www/html` volume.
   - Keep its other settings and your other services.
5. Copy `convox.yml` if you deploy on Convox. You adjust it in step 6.

## PHP Extensions

The images have drivers for MySQL and MariaDB only. Add what else you need to the list in the `base` stage of the `Dockerfile`:

| | `Dockerfile` | `Dockerfile.frankenphp` |
| --- | --- | --- |
| PostgreSQL | `php${PHP_VERSION}-pdo_pgsql` | `pdo_pgsql` |

## Private and Local Packages

- **Private Composer packages:** set `COMPOSER_AUTH` in your shell before `sail up`, and with `convox env set` for Convox.
- **Composer `path` repositories:** in the `dependencies` stage, `COPY` those folders next to `composer.*`, before `composer install`.

---

[Home](Home.md) | [Engines](Engines.md) →
