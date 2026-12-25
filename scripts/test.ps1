$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")

docker compose -f docker-compose.yml -f docker-compose.test.yml --profile test run --build --rm tests
exit $LASTEXITCODE
