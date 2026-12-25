$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")

if (-not (Test-Path ".env" -PathType Leaf)) {
    Write-Error "Root .env is missing. Run .\scripts\setup.ps1 first and set DB_PASSWORD."
}

$dependencyStatus = docker compose run --rm --no-deps app php -r "echo is_file('vendor/autoload.php') ? 'autoload-present' : 'autoload-missing';"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$dependencyStatus = ($dependencyStatus | Out-String).Trim()

if ($dependencyStatus -eq "autoload-missing") {
    Write-Host "Composer dependencies are missing; running the one-time bootstrap..."
    & .\scripts\setup.ps1
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} elseif ($dependencyStatus -ne "autoload-present") {
    Write-Error "Could not determine Composer dependency status: $dependencyStatus"
}

docker compose up -d --build
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

docker compose ps
exit $LASTEXITCODE
