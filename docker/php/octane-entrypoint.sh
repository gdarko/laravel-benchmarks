#!/bin/sh
set -e
# Opt-in tuning knob; unset means stock PHP settings.
if [ -n "$PHP_JIT" ]; then
    printf 'opcache.jit=%s\nopcache.jit_buffer_size=128M\n' "$PHP_JIT" > "$PHP_INI_DIR/conf.d/zzz-jit.ini"
fi
exec php artisan octane:frankenphp --host=0.0.0.0 --port=8000 \
    --workers="${OCTANE_WORKERS:-auto}" --max-requests="${OCTANE_MAX_REQUESTS:-500}"
