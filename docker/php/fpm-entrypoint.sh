#!/bin/sh
set -e
export FPM_CHILDREN="${FPM_CHILDREN:-$(( $(nproc) * 4 ))}"
# Opt-in tuning knobs; unset means stock PHP and Laravel settings.
if [ -n "$PHP_JIT" ]; then
    printf 'opcache.jit=%s\nopcache.jit_buffer_size=128M\n' "$PHP_JIT" > "$PHP_INI_DIR/conf.d/zzz-jit.ini"
fi
if [ -n "$DB_PERSISTENT" ]; then
    php artisan config:cache >/dev/null
    chown -R www-data:www-data bootstrap/cache
fi
php-fpm -D
exec nginx -g 'daemon off;'
