#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."

if [[ ! -f src/artisan ]]; then
  echo "Laravel source is missing. Run ./scripts/setup.sh first."
  exit 1
fi

: "${IMAGE_APP:=projectone-app:local}"
: "${IMAGE_NGINX:=projectone-nginx:local}"

BUILD_ARGS=(
  --build-arg "VITE_APP_NAME=${VITE_APP_NAME:-ProjectOne}"
  --build-arg "VITE_REVERB_APP_KEY=${VITE_REVERB_APP_KEY:-}"
  --build-arg "VITE_REVERB_HOST=${VITE_REVERB_HOST:-}"
  --build-arg "VITE_REVERB_PORT=${VITE_REVERB_PORT:-443}"
  --build-arg "VITE_REVERB_SCHEME=${VITE_REVERB_SCHEME:-https}"
)

docker build "${BUILD_ARGS[@]}" --target production -f docker/php/Dockerfile -t "$IMAGE_APP" .
docker build "${BUILD_ARGS[@]}" --target nginx-production -f docker/php/Dockerfile -t "$IMAGE_NGINX" .
