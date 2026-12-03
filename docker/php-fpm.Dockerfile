# Laravel on nginx + PHP-FPM: the classic production setup.
FROM php:8.5-fpm
COPY --from=mlocati/php-extension-installer /usr/bin/install-php-extensions /usr/local/bin/
COPY --from=composer:2 /usr/bin/composer /usr/local/bin/composer
RUN apt-get update && apt-get install -y --no-install-recommends nginx unzip curl \
    && rm -rf /var/lib/apt/lists/* \
    && install-php-extensions pdo_pgsql pcntl opcache \
    && cp "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"
COPY docker/php/opcache.ini $PHP_INI_DIR/conf.d/zz-bench.ini
COPY docker/php/fpm-pool.conf /usr/local/etc/php-fpm.d/zzz-bench.conf
COPY docker/php/nginx.conf /etc/nginx/nginx.conf
COPY docker/php/fpm-entrypoint.sh /usr/local/bin/fpm-entrypoint

WORKDIR /app
COPY apps/php/composer.json apps/php/composer.lock ./
RUN composer install --no-dev --no-scripts --no-autoloader --prefer-dist --no-interaction
COPY apps/php .
COPY apps/php/.env.bench .env
RUN composer dump-autoload --no-dev --classmap-authoritative \
    && php artisan optimize \
    && chown -R www-data:www-data storage bootstrap/cache
EXPOSE 8000
CMD ["fpm-entrypoint"]
