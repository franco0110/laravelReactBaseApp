# Contributing

## Supported development environment

Use Docker Compose v2 with Linux containers. Supported hosts are Linux and
Windows with Docker Desktop's WSL2 backend. PHP, Composer, Node.js, npm, and
database tools run in containers; do not install host runtimes to contribute.

Use one Docker daemon/context for a checkout. Check it with `docker context show`
and inspect the matching stack with `docker compose ps`. On Windows,
prefer Docker Desktop with WSL2 or the Dev Container, and do not run the same
checkout against a second Ubuntu WSL Docker daemon at the same time.
If the context is wrong, inspect `docker context ls` and select the Docker
Desktop context configured on that host.

The frontend uses npm and the committed `src/package-lock.json`. The supported
container runtime is Node.js 22.24.x and npm 10.9.x; Composer requirements are
declared in `src/composer.json`. Do not create a second lockfile or use pnpm
for dependency installation.

## Setup and daily commands

Run the root README's setup command once per checkout. It installs dependencies
from both lockfiles, builds frontend assets, and applies local database
migrations. Run it again after pulling changes to either lockfile; it refreshes
the dependency volumes without removing PostgreSQL or Redis data.

Use the Bash scripts on Linux/WSL or their PowerShell counterparts on Windows:

| Task | Bash | PowerShell |
| --- | --- | --- |
| Setup / refresh dependencies | `./scripts/setup.sh` | `.\scripts\setup.ps1` |
| Start development services | `./scripts/dev.sh` | `.\scripts\dev.ps1` |
| Run isolated tests | `./scripts/test.sh` | `.\scripts\test.ps1` |
| Diagnose the local stack | `./scripts/diagnose.sh` | `.\scripts\diagnose.ps1` |
| Build production images locally | `./scripts/build.sh` | `.\scripts\build.ps1` |

If PowerShell execution policy blocks a script, use the organization's
approved policy or run the Bash command inside WSL2/Dev Container. Do not
change machine-wide policy or bypass organization controls.

The ignored root `.env` configures Compose; `src/.env` configures Laravel in the
container. Never commit either file. Use unique `COMPOSE_PROJECT_NAME` and
`APP_PORT`, `VITE_PORT`, and `REVERB_PORT` values for parallel checkouts.

## Changes and review

- Keep changes focused and follow Laravel, React/TypeScript, and existing
  Docker conventions. Avoid generated code edits unless the generator is part
  of the change.
- Update tests and documentation when behavior or setup changes.
- Keep dependency changes and their lockfile updates in the same PR. Review
  automated dependency updates rather than merging them blindly.
- Do not add secrets to source, Compose defaults, Vite variables, image build
  arguments, logs, or PR artifacts.
- Keep production deployment in protected Linux GitHub Actions. Run production
  database operations only from an authorized Linux operator environment;
  local scripts are otherwise for development.
- PRs should describe the change, verification performed, configuration or
  migration impact, and any operational risk. Infrastructure and production
  changes require review from the repository's designated owners.

## CI expectations

Pull requests must pass Docker CI, automation lint, and Windows script/config
validation. Repository administrators should configure these checks as
required branch-protection statuses for `main` and `develop`, along with the
appropriate review requirements.

