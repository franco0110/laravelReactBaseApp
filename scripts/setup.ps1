$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")

if (-not (Test-Path ".env")) {
    Copy-Item ".env.example" ".env"
    Write-Host "Created root .env. Set a unique DB_PASSWORD before continuing."
}

$passwordLine = Get-Content ".env" |
    Where-Object { $_ -match '^DB_PASSWORD=' } |
    Select-Object -Last 1
$dbPassword = if ($passwordLine) { $passwordLine -replace '^DB_PASSWORD=', '' } else { "" }
$dbPassword = $dbPassword.Trim().Trim('"').Trim("'")
if ([string]::IsNullOrWhiteSpace($dbPassword) -or $dbPassword -eq "change-this-local-password") {
    throw "Set DB_PASSWORD in the root .env to a non-empty local value before continuing."
}

if (-not (Test-Path "src/artisan" -PathType Leaf) -or
    -not (Test-Path "src/composer.lock" -PathType Leaf) -or
    -not (Test-Path "src/package-lock.json" -PathType Leaf)) {
    throw "Committed Laravel source and both lockfiles are required under src/."
}

function Get-DotEnvValue([string]$Name, [string]$Default) {
    $environmentValue = [Environment]::GetEnvironmentVariable($Name)
    if (-not [string]::IsNullOrWhiteSpace($environmentValue)) { return $environmentValue }

    $line = Get-Content ".env" |
        Where-Object { $_ -match "^\s*$([regex]::Escape($Name))=" } |
        Select-Object -Last 1
    if (-not $line) { return $Default }
    return (($line -replace "^\s*$([regex]::Escape($Name))=", "").Trim().Trim('"').Trim("'"))
}

Write-Host "Docker context: $(docker context show)"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$composeProject = Get-DotEnvValue "COMPOSE_PROJECT_NAME" "projectone"
Write-Host "Compose project: $composeProject"

docker compose config -q
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

docker compose build setup
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

docker compose up -d postgres redis
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$env:LOCAL_UID = if ($env:LOCAL_UID) { $env:LOCAL_UID } else { "1000" }
$env:LOCAL_GID = if ($env:LOCAL_GID) { $env:LOCAL_GID } else { "1000" }
docker compose --profile bootstrap run --rm setup
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

docker compose up -d --build
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$appPort = Get-DotEnvValue "APP_PORT" "8080"
$vitePort = Get-DotEnvValue "VITE_PORT" "5173"
$reverbPort = Get-DotEnvValue "REVERB_PORT" "6001"

Write-Host ""
Write-Host "Application: http://localhost:$appPort"
Write-Host "Vite:        http://localhost:$vitePort"
Write-Host "Reverb:      ws://localhost:$reverbPort"
