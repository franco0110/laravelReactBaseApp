#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."

if [[ ! -f .env ]]; then
  echo "Root .env is missing. Run ./scripts/setup.sh first and set DB_PASSWORD."
  exit 1
fi

DEPENDENCY_STATUS="$(docker compose run --rm --no-deps app php -r \
  "echo is_file('vendor/autoload.php') ? 'autoload-present' : 'autoload-missing';")"
if [[ "$DEPENDENCY_STATUS" == "autoload-missing" ]]; then
  echo "Composer dependencies are missing; running the one-time bootstrap..."
  ./scripts/setup.sh
elif [[ "$DEPENDENCY_STATUS" != "autoload-present" ]]; then
  echo "Could not determine Composer dependency status: ${DEPENDENCY_STATUS}" >&2
  exit 1
fi

docker compose up -d --build
docker compose ps
