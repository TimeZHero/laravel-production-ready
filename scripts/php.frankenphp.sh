#!/usr/bin/env bash
# https://frankenphp.dev/docs/known-issues/#composer-scripts-referencing-php
# php-cli does not accept -d. Only PHP's own are dropped, not the script's (composer -d <dir>)
while [ $# -gt 0 ]; do
    case "$1" in
        -d) shift; [ $# -eq 0 ] || shift ;;
        -d?*) shift ;;
        *) break ;;
    esac
done

exec /usr/local/bin/frankenphp php-cli "$@"
