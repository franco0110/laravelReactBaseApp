#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."

echo "== Docker versions =="
docker version
docker compose version

echo "== Compose validation =="
docker compose config -q

echo "== Services =="
docker compose ps -a

echo "== Recent logs =="
docker compose logs --tail=80 setup app nginx vite postgres redis horizon reverb scheduler || true

if [[ -f src/artisan ]]; then
  echo "== Laravel =="
  docker compose exec -T app php artisan about || true
  echo "== Migration status =="
  docker compose exec -T app php artisan migrate:status || true
fi
