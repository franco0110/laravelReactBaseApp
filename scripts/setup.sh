#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."

if [[ ! -f .env ]]; then
  cp .env.example .env
  echo "Created root .env. Set a unique DB_PASSWORD before continuing."
fi

compose_value() {
  local name="$1" default="$2" value
  value="${!name:-}"
  if [[ -z "${value}" ]]; then
    value="$(awk -F= -v key="${name}" '$1 == key { sub(/^[^=]*=/, ""); value=$0 } END { print value }' .env)"
  fi
  value="${value%\"}"
  value="${value#\"}"
  value="${value%\'}"
  value="${value#\'}"
  printf '%s' "${value:-${default}}"
}

db_password="$(compose_value DB_PASSWORD "")"
if [[ -z "${db_password}" || "${db_password}" == "change-this-local-password" ]]; then
  echo "Set DB_PASSWORD in the root .env to a non-empty local value before continuing." >&2
  exit 1
fi
unset db_password

if [[ ! -f src/artisan || ! -f src/composer.lock || ! -f src/package-lock.json ]]; then
  echo "Committed Laravel source and both lockfiles are required under src/." >&2
  exit 1
fi

docker_context="$(docker context show)"
echo "Docker context: ${docker_context}"
echo "Compose project: $(compose_value COMPOSE_PROJECT_NAME projectone)"

docker compose config -q
docker compose build setup
docker compose up -d postgres redis
LOCAL_UID="$(id -u)" LOCAL_GID="$(id -g)" docker compose --profile bootstrap run --rm setup
docker compose up -d --build

echo
echo "Application: http://localhost:$(compose_value APP_PORT 8080)"
echo "Vite:        http://localhost:$(compose_value VITE_PORT 5173)"
echo "Reverb:      ws://localhost:$(compose_value REVERB_PORT 6001)"
