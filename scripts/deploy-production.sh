#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."

COMPOSE_FILE="${COMPOSE_FILE:-docker-compose.prod.yml}"
RELEASE_FILE="${RELEASE_FILE:-.release-images}"
IMAGE_PATTERN='^ghcr\.io/[a-z0-9._/-]+@sha256:[a-f0-9]{64}$'

if [[ ! -r .env.production ]]; then
  echo "Production environment file .env.production is missing or unreadable." >&2
  exit 1
fi

if [[ "$(stat -c '%a' .env.production)" != 600 && \
      "$(stat -c '%a' .env.production)" != 400 ]]; then
  echo ".env.production must have mode 600 or 400." >&2
  exit 1
fi

if [[ ! -r "$RELEASE_FILE" ]]; then
  echo "Release image file $RELEASE_FILE is missing or unreadable." >&2
  exit 1
fi

mapfile -t RELEASE_IMAGES < "$RELEASE_FILE"
NEW_APP="${RELEASE_IMAGES[0]:-}"
NEW_NGINX="${RELEASE_IMAGES[1]:-}"
if [[ ! "$NEW_APP" =~ $IMAGE_PATTERN || ! "$NEW_APP" =~ -app@sha256: ]] || \
   [[ ! "$NEW_NGINX" =~ $IMAGE_PATTERN || ! "$NEW_NGINX" =~ -nginx@sha256: ]]; then
  echo "Release image file must contain valid GHCR app and Nginx digest references." >&2
  exit 1
fi

export IMAGE_APP="$NEW_APP"
export IMAGE_NGINX="$NEW_NGINX"
COMPOSE=(docker compose -f "$COMPOSE_FILE")

OLD_APP=""
OLD_NGINX=""
APP_CONTAINER="$("${COMPOSE[@]}" ps -q app)"
NGINX_CONTAINER="$("${COMPOSE[@]}" ps -q nginx)"
if [[ -n "$APP_CONTAINER" ]]; then
  OLD_APP="$(docker inspect --format '{{.Config.Image}}' "$APP_CONTAINER")"
fi
if [[ -n "$NGINX_CONTAINER" ]]; then
  OLD_NGINX="$(docker inspect --format '{{.Config.Image}}' "$NGINX_CONTAINER")"
fi

DEPLOYMENT_STARTED=0
STATE_TEMP=""
cleanup_state_temp() {
  if [[ -n "$STATE_TEMP" ]]; then
    rm -f -- "$STATE_TEMP"
  fi
}
trap cleanup_state_temp EXIT

rollback_on_error() {
  local status="$?"
  trap - ERR

  if (( DEPLOYMENT_STARTED )); then
    if [[ -n "$OLD_APP" && -n "$OLD_NGINX" ]]; then
      echo "Deployment failed; restoring the previous app and Nginx images." >&2
      export IMAGE_APP="$OLD_APP"
      export IMAGE_NGINX="$OLD_NGINX"
      "${COMPOSE[@]}" up -d --wait --wait-timeout 180 --remove-orphans || \
        echo "Automatic image rollback failed; operator intervention is required." >&2
    else
      echo "Initial deployment failed; stopping the incomplete Compose stack." >&2
      "${COMPOSE[@]}" down --remove-orphans || \
        echo "Could not stop the incomplete stack; operator intervention is required." >&2
    fi
  fi

  exit "$status"
}
trap rollback_on_error ERR

echo "Starting production database and Redis..."
"${COMPOSE[@]}" up -d --wait --wait-timeout 180 postgres redis

echo "Creating and archive-checking a local PostgreSQL backup..."
bash scripts/backup-production.sh

echo "Pulling release images..."
"${COMPOSE[@]}" pull app nginx horizon reverb scheduler

echo "Applying database migrations with the release image..."
"${COMPOSE[@]}" run --rm --no-deps app php artisan migrate --force

echo "Updating production services and waiting for health checks..."
DEPLOYMENT_STARTED=1
"${COMPOSE[@]}" up -d --wait --wait-timeout 180 --remove-orphans

STATE_TEMP="$(mktemp .deploy-images.XXXXXX)"
printf '%s\n%s\n' "$NEW_APP" "$NEW_NGINX" > "$STATE_TEMP"
chmod 600 "$STATE_TEMP"
mv -- "$STATE_TEMP" .deploy-images
STATE_TEMP=""

DEPLOYMENT_STARTED=0
trap - ERR
rm -f -- "$RELEASE_FILE"
echo "Production deployment completed and passed health checks."
