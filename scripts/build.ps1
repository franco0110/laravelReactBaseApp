$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")

if (-not (Test-Path "src/artisan")) {
    Write-Error "Laravel source is missing. Run .\scripts\setup.ps1 first."
}

$imageApp = if ($env:IMAGE_APP) { $env:IMAGE_APP } else { "projectone-app:local" }
$imageNginx = if ($env:IMAGE_NGINX) { $env:IMAGE_NGINX } else { "projectone-nginx:local" }
$viteAppName = if ($env:VITE_APP_NAME) { $env:VITE_APP_NAME } else { "ProjectOne" }
$viteReverbAppKey = if ($env:VITE_REVERB_APP_KEY) { $env:VITE_REVERB_APP_KEY } else { "" }
$viteReverbHost = if ($env:VITE_REVERB_HOST) { $env:VITE_REVERB_HOST } else { "" }
$viteReverbPort = if ($env:VITE_REVERB_PORT) { $env:VITE_REVERB_PORT } else { "443" }
$viteReverbScheme = if ($env:VITE_REVERB_SCHEME) { $env:VITE_REVERB_SCHEME } else { "https" }

$buildArgs = @(
    "--build-arg", "VITE_APP_NAME=$viteAppName",
    "--build-arg", "VITE_REVERB_APP_KEY=$viteReverbAppKey",
    "--build-arg", "VITE_REVERB_HOST=$viteReverbHost",
    "--build-arg", "VITE_REVERB_PORT=$viteReverbPort",
    "--build-arg", "VITE_REVERB_SCHEME=$viteReverbScheme"
)

docker build @buildArgs --target production -f docker/php/Dockerfile -t $imageApp .
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

docker build @buildArgs --target nginx-production -f docker/php/Dockerfile -t $imageNginx .
exit $LASTEXITCODE
