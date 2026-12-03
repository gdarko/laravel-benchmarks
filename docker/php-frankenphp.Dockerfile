# Laravel on FrankenPHP in classic mode: no Octane, so the framework boots on every
# request like PHP-FPM, but Caddy and PHP run in one process with no FastCGI hop.
FROM dunglas/frankenphp:1-php8.5
COPY --from=composer:2 /usr/bin/composer /usr/local/bin/composer
RUN apt-get update && apt-get install -y --no-install-recommends unzip curl \
    && rm -rf /var/lib/apt/lists/* \
    && install-php-extensions pdo_pgsql pcntl opcache \
    && cp "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"
COPY docker/php/opcache.ini $PHP_INI_DIR/conf.d/zz-bench.ini
COPY docker/php/Caddyfile.classic /etc/frankenphp/Caddyfile
COPY docker/php/frankenphp-entrypoint.sh /usr/local/bin/frankenphp-entrypoint

WORKDIR /app
COPY apps/php/composer.json apps/php/composer.lock ./
RUN composer install --no-dev --no-scripts --no-autoloader --prefer-dist --no-interaction
COPY apps/php .
COPY apps/php/.env.bench .env
RUN composer dump-autoload --no-dev --classmap-authoritative \
    && php artisan optimize
EXPOSE 8000
CMD ["frankenphp-entrypoint"]
