# syntax=docker/dockerfile:1.7@sha256:a57df69d0ea827fb7266491f2813635de6f17269be881f696fbfdf2d83dda33e

FROM node:22-bookworm-slim@sha256:c88745c2d38bc82ba20d2bdfdb18423b1d2b8968dbcfc6dbae140044ed14b31e AS node-source
FROM composer:2@sha256:e9b7acaf51666397cca0df2e570b7e1bf01a3bb8154737244025b6e215baaa0e AS composer-source

FROM php:8.6-fpm-bookworm@sha256:fe7829b20fac2aa8cf4465eb1f8405f786ed6d597fba7e53040c0c74de3225fd AS php-base

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    git curl unzip zip libpq-dev libicu-dev libzip-dev \
    libpng-dev libjpeg62-turbo-dev libfreetype6-dev \
    libonig-dev libxml2-dev libcurl4-openssl-dev \
    && docker-php-ext-configure gd --with-freetype --with-jpeg \
    && docker-php-ext-install -j"$(nproc)" \
       bcmath curl exif gd intl mbstring opcache pcntl \
       pdo_pgsql pgsql zip \
    && pecl install redis \
    && docker-php-ext-enable redis \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /var/www/html

# Development image: PHP, Composer, Node.js, and npm for the container workflow.
FROM php-base AS development

COPY --from=node-source /usr/local/bin/node /usr/local/bin/node
COPY --from=node-source /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -sf /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -sf /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

COPY --from=composer-source /usr/bin/composer /usr/local/bin/composer

COPY docker/php/php.ini /usr/local/etc/php/conf.d/99-app.ini
COPY docker/php/opcache.ini /usr/local/etc/php/conf.d/10-opcache.ini
COPY docker/scripts/bootstrap.sh /opt/docker/bootstrap.sh
RUN sed -i 's/\r$//' /opt/docker/bootstrap.sh \
    && chmod +x /opt/docker/bootstrap.sh

CMD ["php-fpm"]

# Production PHP dependencies.
FROM php-base AS vendor-build

COPY --from=composer-source /usr/bin/composer /usr/local/bin/composer
COPY src/ /var/www/html/

RUN composer install \
    --no-dev \
    --no-interaction \
    --prefer-dist \
    --no-progress \
    --optimize-autoloader \
    && composer clear-cache

# Production frontend assets.
FROM php-base AS frontend-build

WORKDIR /var/www/html
COPY --from=node-source /usr/local/bin/node /usr/local/bin/node
COPY --from=node-source /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -sf /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -sf /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx
COPY --from=vendor-build /var/www/html/ /var/www/html/
ARG VITE_APP_NAME=ProjectOne
ARG VITE_REVERB_APP_KEY
ARG VITE_REVERB_HOST
ARG VITE_REVERB_PORT=443
ARG VITE_REVERB_SCHEME=https

RUN npm ci --no-audit --no-fund \
    && npm run build \
    && rm -rf node_modules

# Production PHP-FPM runtime.
FROM php-base AS production

ENV APP_ENV=production
WORKDIR /var/www/html

COPY --from=vendor-build --chown=www-data:www-data /var/www/html/ /var/www/html/
COPY --from=frontend-build --chown=www-data:www-data /var/www/html/public/build/ /var/www/html/public/build/

COPY docker/php/php.ini /usr/local/etc/php/conf.d/99-app.ini
COPY docker/php/opcache.ini /usr/local/etc/php/conf.d/10-opcache.ini

RUN mkdir -p storage/framework/cache storage/framework/sessions \
    storage/framework/views storage/logs bootstrap/cache \
    && chown -R www-data:www-data storage bootstrap/cache \
    && chmod -R ug+rwX storage bootstrap/cache

USER www-data
CMD ["php-fpm"]

# Nginx production image contains only public assets, not application secrets/source.
FROM nginx:1.28-alpine@sha256:a8b39bd9cf0f83869a2162827a0caf6137ddf759d50a171451b335cecc87d236 AS nginx-production

COPY docker/nginx/production.conf /etc/nginx/conf.d/default.conf
COPY --from=frontend-build /var/www/html/public/ /var/www/html/public/
