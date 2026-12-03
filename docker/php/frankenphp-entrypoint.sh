#!/bin/sh
set -e
# FrankenPHP's own default is 2 threads per CPU.
export FRANKENPHP_THREADS="${FRANKENPHP_THREADS:-$(( $(nproc) * 2 ))}"
# Opt-in tuning knobs; unset means stock PHP and Laravel settings.
if [ -n "$PHP_JIT" ]; then
    printf 'opcache.jit=%s\nopcache.jit_buffer_size=128M\n' "$PHP_JIT" > "$PHP_INI_DIR/conf.d/zzz-jit.ini"
fi
if [ -n "$DB_PERSISTENT" ]; then
    php artisan config:cache >/dev/null
fi
exec frankenphp run --config /etc/frankenphp/Caddyfile
