$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")

Write-Host "== Docker versions =="
docker version
docker compose version

Write-Host "== Compose validation =="
docker compose config -q

Write-Host "== Services =="
docker compose ps -a

Write-Host "== Recent logs =="
docker compose logs --tail=80 setup app nginx vite postgres redis horizon reverb scheduler

if (Test-Path "src/artisan") {
    Write-Host "== Laravel ==" 
    docker compose exec -T app php artisan about
    Write-Host "== Migration status ==" 
    docker compose exec -T app php artisan migrate:status
}
