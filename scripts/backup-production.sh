#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."

COMPOSE_FILE="${COMPOSE_FILE:-docker-compose.prod.yml}"
BACKUP_DIR="${BACKUP_DIR:-./backups}"
TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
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

if [[ -z "${IMAGE_APP:-}" || -z "${IMAGE_NGINX:-}" ]]; then
  if [[ ! -r .deploy-images ]]; then
    echo "Set IMAGE_APP and IMAGE_NGINX or deploy the stack before backing it up." >&2
    exit 1
  fi

  mapfile -t DEPLOYED_IMAGES < .deploy-images
  IMAGE_APP="${IMAGE_APP:-${DEPLOYED_IMAGES[0]:-}}"
  IMAGE_NGINX="${IMAGE_NGINX:-${DEPLOYED_IMAGES[1]:-}}"
fi

if [[ ! "$IMAGE_APP" =~ $IMAGE_PATTERN || ! "$IMAGE_APP" =~ -app@sha256: ]] || \
   [[ ! "$IMAGE_NGINX" =~ $IMAGE_PATTERN || ! "$IMAGE_NGINX" =~ -nginx@sha256: ]]; then
  echo "Production image references are missing or invalid." >&2
  exit 1
fi

export IMAGE_APP IMAGE_NGINX
COMPOSE=(docker compose -f "$COMPOSE_FILE")

umask 077
mkdir -p "$BACKUP_DIR"
BACKUP_FILE="${BACKUP_DIR%/}/postgres-${TIMESTAMP}.dump"
TEMP_FILE="$(mktemp "${BACKUP_DIR%/}/.postgres-${TIMESTAMP}.XXXXXX")"
trap 'rm -f -- "$TEMP_FILE"' EXIT

# Keep variable expansion inside the PostgreSQL container.
# shellcheck disable=SC2016
"${COMPOSE[@]}" exec -T postgres sh -eu -c \
  'PGPASSWORD="$POSTGRES_PASSWORD" pg_dump --format=custom --no-owner --no-acl --username="$POSTGRES_USER" --dbname="$POSTGRES_DB"' \
  > "$TEMP_FILE"

"${COMPOSE[@]}" exec -T postgres pg_restore --list - \
  < "$TEMP_FILE" > /dev/null

mv -- "$TEMP_FILE" "$BACKUP_FILE"
chmod 600 "$BACKUP_FILE"
echo "PostgreSQL backup created and archive-checked: $BACKUP_FILE"
