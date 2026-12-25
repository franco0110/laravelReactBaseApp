# Backend Startup Error: Horizon, Reverb, and Scheduler

## Summary

Horizon, Reverb, and the scheduler repeatedly exited while bootstrapping Laravel.
Their logs show PHP failing to load `/var/www/html/vendor/autoload.php` from
`artisan`:

```text
Failed opening required '/var/www/html/vendor/autoload.php'
```

The affected services all run Laravel commands from the same application
directory and mount the same `composer_vendor` volume at `vendor/`. The app
container was reported healthy at the same time the three workers were
restarting.

## Root cause

The one-shot bootstrap did not complete. The captured setup output showed:

```text
/opt/docker/bootstrap.sh: line 2: set: pipefail\r: invalid option name
```

The checked-out `docker/scripts/bootstrap.sh` used Windows CRLF line endings.
When Bash read the `set -Eeuo pipefail` line, the trailing carriage return
became part of the `pipefail` option, so the script exited immediately before
running `composer install`. The shared `composer_vendor` named volume was
therefore left without `vendor/autoload.php`, and each Laravel worker failed
when it tried to load `artisan`.

The Compose healthcheck for `app` only tested whether PHP-FPM accepted a
connection. PHP-FPM can be listening while Laravel dependencies are absent, so
Compose incorrectly considered the app ready and allowed Horizon, Reverb, and
the scheduler to launch. This healthcheck gap exposed the incomplete bootstrap
as worker restart loops; it was not the original cause.

## Fix applied

1. `.gitattributes` now enforces LF line endings for shell scripts, and the
   development image normalizes the copied bootstrap script before running it.
   This prevents CRLF checkout settings from aborting bootstrap.
2. The app healthcheck now requires both the PHP-FPM listener and
   `vendor/autoload.php`. Compose will not consider the app ready for dependent
   application services until Composer dependencies are present.
3. The Bash and PowerShell development launch scripts check the shared volume
   before starting the stack. If the autoloader is missing, they run the
   existing bootstrap setup, which installs dependencies and then starts the
   services. Unexpected Docker errors are surfaced rather than treated as a
   missing dependency.

## Recovery

From the repository root, ensure `.env` exists and `DB_PASSWORD` is set, then
run the matching development script:

```powershell
.\scripts\dev.ps1
```

```bash
./scripts/dev.sh
```

The script will detect the missing autoloader and run setup before bringing up
the app services. To run the bootstrap explicitly instead:

```powershell
docker compose build setup
docker compose up -d postgres redis
docker compose --profile bootstrap run --rm setup
docker compose up -d
```

Verify readiness and worker state:

```powershell
docker compose ps
docker compose exec -T app php -r "echo is_file('vendor/autoload.php') ? 'autoload-present' : 'autoload-missing';"
docker compose logs --tail=50 horizon reverb scheduler
```

The autoloader check should print `autoload-present`, the app should become
healthy, and the workers should remain running. If setup fails, inspect its
output; the `--rm` option removes the one-shot setup container after it exits.
Do not remove the PostgreSQL or Redis volumes as a dependency-recovery step.

## Verification performed

After normalizing the bootstrap script and rerunning setup:

- `vendor/autoload.php` was present in the app container.
- `php artisan about` completed successfully.
- The app was healthy, and Horizon, Reverb, and scheduler were running.
- Scheduler emitted its normal idle message. A Redis hostname lookup briefly
  failed while services were restarting; subsequent resolution returned the
  Redis container address and `redis-cli ping` returned `PONG`. No continuing
  Redis/DNS failure was observed.
- The host PowerShell execution policy blocked direct `.ps1` invocation during
  recovery, so the equivalent Compose commands above were run without changing
  the machine's policy.

Docker retains logs from earlier container restarts, so old
`vendor/autoload.php` errors can still appear in `docker compose logs`. Check
current container status and recent log entries rather than treating retained
startup history as a current failure.

## Prevention and scope

- Complete the one-time setup after creating or checking out a fresh development
  environment; the development scripts now also catch an empty Composer volume.
- Do not use `docker compose down -v` to fix this error. That command deletes
  named data volumes, including the database.
- This RCA concerns the missing PHP Composer autoloader. It does not diagnose
  unrelated service errors such as a separate Vite or port-binding failure.

## Follow-up: localhost rendering error

The browser continued to show the autoloader error even after the Docker Desktop
stack was healthy. Windows `localhost:8080` was reaching a separate Ubuntu WSL
Docker engine through `wslrelay`; that engine had its own `projectone` containers
and its own empty `projectone_composer_vendor` volume. The WSL containers mount
this checkout at `/mnt/c/Users/Franco/Documents/GitHub/laravelProject`, so the
bootstrap was run against the WSL engine using both Compose files from the
Dev Container configuration. The WSL app then had `vendor/autoload.php` and
`php artisan about` succeeded.

That exposed a second rendering failure: Laravel returned HTTP 500 with
`touch(): Utime failed: Operation not permitted` while compiling Blade views.
The compiled-view cache was under `storage/framework/views` on the Windows
`/mnt/c` bind mount. DrvFS reports those files as owned by the host user, while
PHP-FPM runs as `www-data`; group write permission does not allow PHP-FPM to set
an arbitrary source timestamp on a file it does not own.

The development `app` service now mounts `storage/framework/views` as a
container-local `tmpfs`. Blade compiled views are disposable, so this keeps
their timestamp updates off the cross-OS bind mount; PHP-FPM creates fresh
cache files with the correct ownership. Other application source and storage
remain bind-mounted as before.

Recovery was performed in the WSL Dev Container Compose project:

```bash
cd /mnt/c/Users/Franco/Documents/GitHub/laravelProject
docker compose -f docker-compose.yml -f .devcontainer/docker-compose.devcontainer.yml build setup
docker compose -f docker-compose.yml -f .devcontainer/docker-compose.devcontainer.yml up -d postgres redis
docker compose -f docker-compose.yml -f .devcontainer/docker-compose.devcontainer.yml --profile bootstrap run --rm setup
docker compose -f docker-compose.yml -f .devcontainer/docker-compose.devcontainer.yml up -d
docker compose -f docker-compose.yml -f .devcontainer/docker-compose.devcontainer.yml restart nginx
```

Docker Desktop and the Ubuntu WSL engine are separate Docker environments, so
their named volumes and container state are not shared. Use the engine that
owns the host port being tested; in this case `wslrelay` forwarded `localhost:8080`
to the WSL `projectone-nginx-1` container.

After applying the bootstrap recovery and tmpfs cache fix to both Compose
environments, verification showed:

- Windows `http://localhost:8080/` returned HTTP 200 with no PHP warning or
  fatal error.
- `http://localhost:5173/@vite/client` returned HTTP 200.
- The WSL app had `vendor/autoload.php`, passed `php artisan about`, and was
  healthy; Horizon, Reverb, scheduler, and Vite were running.

## Follow-up: black screen from Vite's advertised host

The page HTML referenced Vite assets at `http://0.0.0.0:5173`. The Vite server
binds to `0.0.0.0` so containers can reach it, but `0.0.0.0` is a wildcard
listen address, not a usable destination for a browser. Chromium reported
`net::ERR_ADDRESS_INVALID` for the JavaScript and CSS requests; consequently,
the Inertia/React app did not mount and the page appeared black. The Vite server
itself was responding successfully on `localhost:5173`.

`vite.config.ts` now sets `server.hmr.host` to `localhost`, while Compose
continues to bind Vite on `0.0.0.0` inside the container. The generated
`public/hot` URL and all Vite asset URLs now use `http://localhost:5173`.

After the change, the browser rendered the Laravel welcome page. The Vite
client, React entry point, page module, and stylesheet each returned HTTP 200.

## Follow-up: HTTP 500 after deterministic setup

The new repeatable bootstrap completed, but the first request after rebuilding
the Docker Desktop stack returned HTTP 500. Laravel logged
`tempnam(): file created in the system's temporary directory` while compiling
a Blade view. PHP-FPM runs as `www-data`; the compiled-view `tmpfs` had mounted
as `root:root` with mode `0775`, so the worker could not create its temporary
view file. A root-run PHP permission check had initially hidden the mismatch.

The `app` service now mounts the disposable compiled-view cache with explicit
`uid=33,gid=33,mode=0750`, matching Debian's `www-data` account. PHP-FPM can
write the tmpfs while compiled views remain off the Windows bind mount.

The same validation also exposed that a second WSL Docker daemon was still
publishing the default localhost ports. Its containers were stopped, without
removing its volumes, and Docker Desktop's `desktop-linux` context was retained
for this checkout. Do not start the same checkout on both daemons.

Verification after the permission fix: writing the view cache as `www-data`
succeeded, Laravel and Vite returned HTTP 200, Reverb accepted TCP connections,
and the app, Horizon, Reverb, scheduler, and supporting services were running.
