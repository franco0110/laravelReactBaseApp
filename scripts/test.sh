#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."
docker compose -f docker-compose.yml -f docker-compose.test.yml \
  --profile test run --build --rm tests
