#!/bin/sh
set -eu

# An empty volume mounted over storage/ hides the folders Laravel expects
mkdir -p storage/app/private storage/app/public storage/framework/cache/data \
    storage/framework/sessions storage/framework/testing storage/framework/views storage/logs

if [ "${DEV_SETUP:-false}" = "true" ]; then
    if [ ! -f "vendor/autoload.php" ]; then
        composer install --no-interaction
    fi

    # Production links it at build
    if [ ! -L "public/storage" ]; then
        php artisan storage:link
    fi

    if [ ! -d "node_modules" ]; then
        npm install
    fi
fi

if [ "${RUN_MIGRATIONS:-true}" = "true" ]; then
    pending=0
    php artisan migrate:status --pending=2 || pending=$?
    case "$pending" in
        0)
            # Skip the lock, so a stale one cannot block scaling
            ;;
        2)
            # 75: another container holds the lock. Wait: a restart counts toward the crash restart limit
            until php artisan migrate --force --isolated=75 -v; do
                status=$?
                [ "$status" -eq 75 ] || exit "$status"
                sleep 2
            done
            ;;
        *)
            # No migrations table: nothing to lock against
            php artisan migrate --force -v
            ;;
    esac
elif [ "${RUN_MIGRATIONS:-true}" = "wait" ]; then
    # Another container migrates: don't run new code on the old schema
    until php artisan migrate:status --pending=2; do
        sleep 5
    done
fi

if [ "${DEV_SETUP:-false}" != "true" ] && [ "${APP_ENV:-production}" = "production" ]; then
    php artisan optimize --quiet
    # Uncomment if you use Filament (https://filamentphp.com)
    # php artisan filament:optimize --quiet
fi

php artisan about || true

exec "$@"