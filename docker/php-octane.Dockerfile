# Laravel Octane on FrankenPHP (worker mode): the fastest first-party way to run Laravel on PHP.
FROM dunglas/frankenphp:1-php8.5
COPY --from=composer:2 /usr/bin/composer /usr/local/bin/composer
RUN apt-get update && apt-get install -y --no-install-recommends unzip curl \
    && rm -rf /var/lib/apt/lists/* \
    && install-php-extensions pdo_pgsql pcntl opcache \
    && cp "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"
COPY docker/php/opcache.ini $PHP_INI_DIR/conf.d/zz-bench.ini
COPY docker/php/octane-entrypoint.sh /usr/local/bin/octane-entrypoint

WORKDIR /app
COPY apps/php/composer.json apps/php/composer.lock ./
RUN composer install --no-dev --no-scripts --no-autoloader --prefer-dist --no-interaction
COPY apps/php .
COPY apps/php/.env.bench .env
RUN composer dump-autoload --no-dev --classmap-authoritative \
    && php artisan optimize
EXPOSE 8000
CMD ["octane-entrypoint"]
