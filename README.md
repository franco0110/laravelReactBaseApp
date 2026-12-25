# ProjectOne Laravel + React Docker Boilerplate

Docker-first Laravel 13 + official React starter kit with PostgreSQL, Redis,
Horizon, Reverb, Vite, Nginx, isolated tests, Dev Container and OCI CI/CD templates.

## Requirements

- Docker Engine and Docker Compose v2
- Git
- VS Code (optional; Dev Containers extension recommended)
- Windows development uses Docker Desktop with its WSL2 backend and Linux
  containers.

No host PHP, Composer, Node.js or npm installation is required.

Use **one Docker daemon/context per checkout**. On Windows, choose Docker
Desktop's WSL2 backend or a WSL-owned Dev Container workflow; do not run the
same checkout against Docker Desktop and a separate Ubuntu WSL Docker daemon
at the same time. Check the selected daemon with `docker context show`; use
`docker context ls` and `docker context use <name>` if you need to select the
Docker Desktop context configured on your machine.

## First-time setup

Copy the Compose example and set a non-empty local database password. Choose a
unique `COMPOSE_PROJECT_NAME` and host ports if running multiple checkouts.
The root `.env` is for Compose; `src/.env` is Laravel's container environment.
Neither file should be committed or shared.

### Bash

```bash
cp .env.example .env
# Edit .env: set DB_PASSWORD and, if needed, a unique project name and ports.
chmod +x scripts/*.sh docker/scripts/*.sh
./scripts/setup.sh
```

### Windows PowerShell

```powershell
Copy-Item .env.example .env
# Edit .env: set DB_PASSWORD and, if needed, a unique project name and ports.
.\scripts\setup.ps1
```

Setup requires the committed Laravel source and both lockfiles under `src/`.
The one-shot `setup` service installs Composer dependencies from
`src/composer.lock` and npm dependencies from `src/package-lock.json`, builds
frontend assets, waits for PostgreSQL, and applies local migrations. It does
not scaffold the project, add packages, or modify dependency manifests during
normal startup. Re-run the setup script after pulling lockfile changes; this
refreshes dependency volumes without deleting PostgreSQL or Redis data.

Open http://localhost:8080.

PowerShell scripts follow the current execution policy. If your policy blocks
them, use the organization's approved policy or run the Bash command inside
WSL2/Dev Container; do not bypass organization controls or change machine-wide
policy.

## Daily development

### Bash

```bash
./scripts/dev.sh
docker compose logs -f app
docker compose ps
```

### Windows PowerShell

```powershell
.\scripts\dev.ps1
docker compose logs -f app
docker compose ps
```

- Laravel/Nginx: http://localhost:8080
- Vite HMR: http://localhost:5173
- Reverb: ws://localhost:6001

Published development ports bind to loopback. PostgreSQL and Redis remain
private on the Compose network. If a port is already in use, change
`APP_PORT`, `VITE_PORT`, or `REVERB_PORT` in the ignored root `.env`.

## Tests

Tests use separate PostgreSQL and Redis services and do not use the development
database:

### Bash

```bash
./scripts/test.sh
```

### Windows PowerShell

```powershell
.\scripts\test.ps1
```

## Production image build

Run after setup, using the committed application source and lockfiles:

### Bash

```bash
./scripts/build.sh
```

### Windows PowerShell

```powershell
.\scripts\build.ps1
```

The production PHP image contains PHP-FPM and production Composer dependencies.
The separate Nginx image contains only public assets and the Nginx configuration.
Pass `VITE_REVERB_APP_KEY` and `VITE_REVERB_HOST` (and optionally the other
`VITE_REVERB_*` settings) as build arguments for production. These values are
public client configuration and are compiled into the frontend; do not pass
Reverb secrets as Vite variables.

## OCI deployment preparation

1. Provision a separate production database/Redis strategy or use the included
   Compose services for a small single-VM deployment.
2. Copy `.env.production.example` to `/opt/projectone/.env.production` on the VM
   and fill every placeholder. Never commit the real file.
3. Set Laravel `APP_KEY`, `APP_ENV=production`, `APP_DEBUG=false`,
   `APP_URL`, database credentials, Redis settings, and Reverb credentials.
4. Configure GitHub repository variables `VITE_REVERB_APP_KEY` and
   `VITE_REVERB_HOST` for the public WebSocket client. Configure OCI/GHCR
   Actions secrets:
   `OCI_HOST`, `OCI_USER`, `OCI_APP_DIR`, `OCI_SSH_PRIVATE_KEY`,
   `OCI_KNOWN_HOSTS`, `GHCR_READ_TOKEN`.
5. Set GitHub branch protection for `main` and configure a protected
   `production` Environment with required reviewers. The deploy workflow only
   runs after a successful `Docker CI` push workflow on `main`.
6. On the VM, restrict `.env.production` to mode `600` or `400`. Configure
   `TRUSTED_PROXIES` to the actual edge proxy IPs/CIDRs,
   `REVERB_ALLOWED_ORIGINS` to the application hostname, an actual production
   mail transport, and `HORIZON_ADMIN_EMAILS` if operators need Horizon access.
   The example disables public registration and enables secure session cookies.
7. Ensure the VM has Docker Engine/Compose, outbound GHCR access, a firewall,
   and TLS at a trusted edge. Do not publish PostgreSQL or Redis ports publicly.

After CI succeeds on `main`, the deployment workflow builds and publishes
commit-SHA-tagged images with SBOM/provenance, then deploys the exact Buildx
image digests. It copies the Compose file and release helper scripts to the VM.
The helper creates and archive-checks a local PostgreSQL dump, runs migrations
using the new image, updates the stack, waits for health checks, and restores
the prior app/Nginx images if rollout health fails. It does not reverse database
migrations. A local dump is not an off-host backup: schedule encrypted off-host
copies and test restores before production use.

## Important operational rules

- Commit `src/`, `src/composer.lock`, and `src/package-lock.json`. Do not
  regenerate the starter kit as part of onboarding or deployment.
- npm is the only supported JavaScript package manager. The container metadata
  declares Node.js 22.24.x and npm 10.9.x; do not create a pnpm lockfile or use
  pnpm to install project dependencies.
- Use `docker context show` and `docker compose ps` when diagnosing which
  daemon owns the local stack.
- After a successful deployment, `bash scripts/backup-production.sh` uses the
  private, ignored `.deploy-images` state file to create an archive-checked
  local PostgreSQL backup. Configure secure off-host retention and include
  uploaded files; regularly exercise a restore. Run production backup
  operations from the Linux deployment host or an authorized Linux/WSL
  operator environment, not from a native Windows PowerShell session.
- Do not use `docker compose down -v` unless you intend to delete named data volumes.
- Docker base/service images and GitHub Actions are digest/SHA pinned and
  Dependabot is configured to propose updates. Review and test those updates.
- The deploy job requires the repository's `production` Environment to be
  configured with approval/branch protection; workflow YAML cannot create those
  repository-level controls.
- For zero-downtime releases, use a deployment platform/orchestrator or a
  blue-green strategy; basic Compose replacement is not zero downtime.
- Reverb is routed through the Nginx production configuration at `/app/` and
  `/apps/`. Validate the public WebSocket URL and TLS/Cloudflare settings.
- Horizon and Reverb require their respective Laravel packages/configuration,
  which are already part of the committed dependency manifests.
- `CONTRIBUTING.md` describes team workflow and review expectations.
- Configure branch protection to require Docker CI, automation lint, and
  Windows script/config validation. Configure production Environment reviewers
  in GitHub settings; workflow files cannot enforce repository-level policy.

## Troubleshooting

### Bash

```bash
docker context show
docker compose ps
./scripts/diagnose.sh
docker compose logs -f setup
docker compose logs -f postgres redis
docker compose exec app php artisan about
docker compose exec app php artisan migrate:status
```

### Windows PowerShell

```powershell
.\scripts\diagnose.ps1
docker context show
docker compose ps
docker compose logs -f setup
docker compose logs -f postgres redis
docker compose exec app php artisan about
docker compose exec app php artisan migrate:status
```

See [basAppDoc.md](./basAppDoc.md) for the initial assessment and implementation
roadmap, and [backendError.md](./backendError.md) for prior incident root-cause
analyses.

If you need to reset only the app dependencies, remove the `composer_vendor`
or `node_modules` volume deliberately. Do not remove `postgres_data` or
`redis_data` to solve dependency problems.
