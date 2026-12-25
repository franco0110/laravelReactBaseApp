$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")

$composeFile = if ($env:COMPOSE_FILE) { $env:COMPOSE_FILE } else { "docker-compose.prod.yml" }
$backupDir = if ($env:BACKUP_DIR) { $env:BACKUP_DIR } else { ".\backups" }
$timestamp = (Get-Date).ToUniversalTime().ToString("yyyyMMddTHHmmssZ")
$imagePattern = "^ghcr\.io/[a-z0-9._/-]+@sha256:[a-f0-9]{64}$"

if (-not (Test-Path ".env.production" -PathType Leaf)) {
    throw "Production environment file .env.production is missing."
}

$imageApp = $env:IMAGE_APP
$imageNginx = $env:IMAGE_NGINX
if (-not $imageApp -or -not $imageNginx) {
    if (-not (Test-Path ".deploy-images" -PathType Leaf)) {
        throw "Set IMAGE_APP and IMAGE_NGINX or deploy the stack before backing it up."
    }

    $deployedImages = Get-Content ".deploy-images"
    $imageApp = if ($imageApp) { $imageApp } else { $deployedImages[0] }
    $imageNginx = if ($imageNginx) { $imageNginx } else { $deployedImages[1] }
}

if (-not ($imageApp -match $imagePattern) -or -not ($imageApp -match "-app@sha256:")) {
    throw "Production app image reference is missing or invalid."
}
if (-not ($imageNginx -match $imagePattern) -or -not ($imageNginx -match "-nginx@sha256:")) {
    throw "Production Nginx image reference is missing or invalid."
}

$env:IMAGE_APP = $imageApp
$env:IMAGE_NGINX = $imageNginx

New-Item -ItemType Directory -Force $backupDir | Out-Null
$backupFile = Join-Path $backupDir "postgres-$timestamp.dump"
$tempFile = Join-Path $backupDir ".postgres-$timestamp.tmp"

docker compose -f $composeFile exec -T postgres sh -eu -c 'PGPASSWORD="$POSTGRES_PASSWORD" pg_dump --format=custom --no-owner --no-acl --username="$POSTGRES_USER" --dbname="$POSTGRES_DB"' > $tempFile
if ($LASTEXITCODE -ne 0) { Remove-Item $tempFile -Force -ErrorAction SilentlyContinue; exit $LASTEXITCODE }

$archiveCommand = 'docker compose -f "{0}" exec -T -i postgres pg_restore --list - < "{1}"' -f $composeFile, $tempFile
cmd.exe /d /c $archiveCommand
if ($LASTEXITCODE -ne 0) { Remove-Item $tempFile -Force -ErrorAction SilentlyContinue; exit $LASTEXITCODE }

Move-Item $tempFile $backupFile
Write-Host "PostgreSQL backup created and archive-checked: $backupFile"
