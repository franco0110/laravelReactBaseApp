#!/usr/bin/env bash
set -Eeuo pipefail

APP_DIR="${APP_DIR:-/var/www/html}"
if [[ ! -f "${APP_DIR}/artisan" || ! -f "${APP_DIR}/composer.lock" || \
      ! -f "${APP_DIR}/package-lock.json" ]]; then
    echo "ERROR: ${APP_DIR} must contain the committed Laravel source and lockfiles." >&2
    echo "Scaffold the application once, commit it, then run setup." >&2
    exit 1
fi
cd "${APP_DIR}"

for required_file in config/horizon.php config/reverb.php routes/channels.php; do
    if [[ ! -f "${required_file}" ]]; then
        echo "ERROR: Required application file ${required_file} is missing." >&2
        exit 1
    fi
done
if ! grep -q 'configureEcho' resources/js/app.tsx; then
    echo "ERROR: React Echo setup is missing from resources/js/app.tsx." >&2
    exit 1
fi

if [[ ! -f .env ]]; then
    cp .env.example .env
fi

echo "==> Installing PHP dependencies..."
composer install --no-interaction --prefer-dist

if ! grep -q '^APP_KEY=base64:' .env; then
    php artisan key:generate --force
fi

echo "==> Installing frontend dependencies..."
npm ci --no-audit --no-fund

echo "==> Building frontend assets..."
npm run build

echo "==> Waiting for PostgreSQL..."
# PHP reads container environment variables; the shell must not expand them.
# shellcheck disable=SC2016
until php -r '
$host=getenv("DB_HOST") ?: "postgres";
$port=(int)(getenv("DB_PORT") ?: 5432);
$s=@fsockopen($host,$port,$errno,$errstr,2);
if (!$s) exit(1);
fclose($s);
'; do
    sleep 2
done

echo "==> Running database migrations..."
php artisan migrate --force

echo "==> Clearing stale cached configuration..."
php artisan optimize:clear

if [[ "${LOCAL_UID:-}" =~ ^[0-9]+$ && "${LOCAL_GID:-}" =~ ^[0-9]+$ ]]; then
    chown "${LOCAL_UID}:${LOCAL_GID}" "${APP_DIR}"
    find "${APP_DIR}" -mindepth 1 -maxdepth 1 \
        ! -name vendor ! -name node_modules \
        -exec chown -R "${LOCAL_UID}:${LOCAL_GID}" {} +
    chown -R "${LOCAL_UID}:www-data" "${APP_DIR}/storage" "${APP_DIR}/bootstrap/cache"
    chmod -R g+rwX "${APP_DIR}/storage" "${APP_DIR}/bootstrap/cache"
fi

echo "==> Bootstrap completed successfully."
