# Team Base Application Recommendations

## Status and intent

This document records the initial assessment and implementation roadmap. The
follow-up applies the Docker-first workflow, deterministic setup, team
governance, and CI recommendations. Production architecture and
repository-level branch/environment protections remain deployment-owner
decisions.

Implemented foundations include lockfile-based setup, npm/Node metadata,
cross-platform onboarding, root formatting policy, contribution and ownership
templates, ShellCheck/Actionlint CI, and Windows script/Compose validation.

## Current baseline

The repository contains Laravel 13 / PHP 8.3, React / TypeScript with Inertia,
PostgreSQL, Redis, Horizon, Reverb, Vite, Nginx, Docker Compose, a Dev Container,
GitHub Actions CI, and an OCI deployment workflow. Laravel lives in `src/`;
infrastructure and team scripts live at the repository root and under `docker/`.

Existing strengths to retain:

- Separate development, test, and production Compose configurations.
- A multi-stage PHP image and a separate production Nginx image.
- Locked Composer and npm dependencies; isolated test database and Redis.
- CI runs application checks, tests, and production image builds.
- Actions and base images are digest/SHA pinned; production deployment uses
  image digests and emits SBOM/provenance.
- Dependabot, deployment approval guidance, backup/archive verification, and
  operational troubleshooting are already present.
- Bash and PowerShell developer entry points and a Dev Container are available.

Relevant starting points: [README](./README.md),
[development Compose](./docker-compose.yml),
[test Compose](./docker-compose.test.yml),
[production Compose](./docker-compose.prod.yml),
[Dev Container](./.devcontainer/devcontainer.json),
[CI workflow](./.github/workflows/ci.yml), and
[deployment workflow](./.github/workflows/deploy.yml).

## Prioritized recommendations

### P0 — Define one supported local Docker environment

This is the highest-priority team issue. Docker Desktop and the Ubuntu WSL
Docker engine are separate daemons with separate containers and named volumes.
Both have run a `projectone` stack on the same ports. The resulting
`wslrelay` routing sent `localhost:8080` to a different stack than the one
being inspected from Windows. This has already caused confusing dependency and
rendering incidents; see [backendError.md](./backendError.md).

Recommended team contract:

1. Support Linux Docker Engine and Windows Docker Desktop with its WSL2 backend.
   Use Linux containers on both platforms; do not require Windows containers or
   host PHP/Composer/Node.
2. Choose one Docker daemon/context per checkout. For Dev Container work, run
   Compose commands in the same WSL/Dev Container workflow that owns the
   containers. Avoid concurrently running the same project in Docker Desktop
   and a separately managed Ubuntu Docker daemon.
3. Make the supported engine/context and terminal explicit in onboarding.
   Include `docker context show` and `docker compose ps` in troubleshooting.
4. Use a distinct Compose project name per checkout and allow local port
   overrides. Development ports now bind to loopback; PostgreSQL and Redis stay
   private to the Compose network.
5. Keep `APP_PORT`, `VITE_PORT`, and `REVERB_PORT` configurable in the ignored
   local `.env`; document how to identify and resolve a real port conflict
   rather than stopping unrelated containers.

### P0 — Make bootstrap deterministic and repeatable

The initial review found a one-shot bootstrap that scaffolded Laravel when
`src/artisan` was missing and could add Composer/Echo packages during setup.
That mixed one-time generation with repeatable team onboarding and could mutate
manifests or lockfiles. The follow-up requires committed source and lockfiles,
installs with `composer install` and `npm ci`, and keeps migrations local.
Re-running setup refreshes dependency volumes without deleting database data.

Resulting lifecycle:

- Scaffold the starter kit once, pin/document its version, and commit the
  resulting application source and both lockfiles.
- Make regular setup a deterministic install from committed manifests:
  Composer's lockfile and npm's lockfile are authoritative. Package additions
  should happen in reviewed PRs, not as a side effect of starting the stack.
- Provide a deliberate dependency-refresh operation for lockfile changes that
  updates `composer_vendor` and `node_modules` without deleting database or
  Redis data.
- Keep database migration behavior distinct for local development, tests, and
  production. The production release path should remain explicit and reviewed.
- State clearly which `.env` is for Compose at the repository root and which
  `src/.env` is Laravel's runtime environment. Never ask teammates to share
  either local secret file.

### P1 — Standardize cross-platform entry points

The documented Bash and PowerShell scripts provide a start, but they are
separate implementations and PowerShell execution policy can block unsigned
scripts. Production deployment is intentionally Bash/Linux through GitHub
Actions; the local workflows have both shell variants.

Recommendations:

- Define a small, stable command contract (`setup`, `dev`, `test`, `diagnose`,
  `build`) and keep Bash/PowerShell wrappers behaviorally equivalent.
- Treat Docker Compose as the common execution layer. Keep PHP, Composer, Node,
  npm, Artisan, and database tools inside the containers rather than depending
  on host installations.
- Use the Dev Container or WSL2 Linux shell as the canonical Bash environment
  on Windows. Document PowerShell execution-policy requirements without
  recommending machine-wide policy bypasses.
- Ensure wrappers preserve native command exit codes, quote paths with spaces,
  report actionable errors, and do not silently interpret infrastructure
  failures as missing dependencies.
- Retain LF endings for shell and PowerShell scripts. A root EditorConfig now
  governs line endings and formatting across infrastructure and source files.
- Keep production operations in the Linux CI/release path unless a Windows
  production workflow is explicitly required and parity-tested.

### P1 — Keep application organization conventional and domain-led

The current `src/app` organization follows Laravel conventions and is still
small. Avoid a broad move or a generic repository/service layer before the
business domains justify it.

For new work:

- Keep controllers focused on HTTP orchestration; put input validation in Form
  Requests and authorization in policies/gates.
- Use Actions for discrete business use cases, consistent with the existing
  Fortify actions. Add domain services only when logic is reused or has a clear
  domain responsibility.
- Group larger feature areas consistently across backend code, feature tests,
  and Inertia pages, for example `Settings`, `Billing`, or `Projects`. Keep
  shared UI components separate from feature-specific components.
- Keep Laravel page component names aligned with their Inertia page modules.
  Treat generated Wayfinder output as generated code and do not hand-edit it.
- Add tests alongside behavior: unit tests for isolated logic and feature tests
  for authorization, validation, database behavior, and HTTP/Inertia
  responses. The current Pest feature/unit split is a good baseline.
- Package metadata and the repository link in application navigation now use
  the ProjectOne identity.

### P1 — Select and enforce one JavaScript package manager

Decision: npm remains the sole supported package manager. The unused
`pnpm-workspace.yaml` has been removed; `package.json` records supported npm
and Node versions, and `CONTRIBUTING.md` documents the install policy. Do not
introduce another package manager without migrating setup, scripts, and CI
together.

### P1 — Strengthen team review and CI gates

The current CI already tests on Linux, validates Compose, runs application
checks/tests, and builds production images. Preserve Linux as the authoritative
container integration environment.

Implemented gates:

- A Windows CI job parses PowerShell scripts and validates development and
  production Compose configuration. Full Linux-container integration remains
  on Linux.
- Automation CI runs ShellCheck for Bash and Actionlint for workflows; Docker
  CI validates Compose and builds application images.
- Keep dependency and type/lint/test checks required before merge. Verify that
  CI fails on lockfile drift and on a failed production build.
- Use least-privilege workflow permissions, protect the production environment,
  require reviewers, and restrict deploys to protected branches. Current
  workflow permissions and digest-based deployment are good foundations.
- `CONTRIBUTING.md`, a pull request template, and `CODEOWNERS` establish review
  expectations. CODEOWNERS uses the repository owner as an initial fallback;
  replace it with team aliases when those are known.
- Consider BuildKit/GitHub Actions caching after correctness and cross-platform
  behavior are stable; do not weaken test isolation just to reduce build time.

### P1 — Keep infrastructure boundaries clear

Retain the current separation between development, test, and production Compose
files and the multi-stage Dockerfile. Do not move files solely to make the tree
look cleaner; first establish naming, ownership, and a single source of truth.

- Keep local-only settings in the ignored root `.env`, production values in a
  protected secret file/environment, and examples in tracked `*.example`
  files. Never place secrets in Vite variables or image build arguments.
- Maintain separate, private test databases/Redis and never run test
  migrations against a developer or production database.
- Keep production database and Redis ports unpublished. Expose only the
  reverse-proxy entry point, with firewall/TLS configuration owned by the
  deployment environment.
- Preserve dependency-aware health checks. Distinguish process liveness from
  application readiness (including required Composer dependencies).
- Keep disposable, OS-sensitive runtime caches off Windows/WSL bind mounts.
  The compiled Blade cache now uses `tmpfs`; retain and document that boundary.
- Define who owns schema changes, environment variables, secrets, image tags,
  and Compose updates. Prefer changing shared defaults once rather than
  duplicating values across scripts.

### P1 — Make release and database recovery expectations explicit

The current deploy workflow builds tested commits, publishes digest-addressed
images with provenance/SBOM, deploys through a protected production
environment, and has an image rollback path. These are strong practices.

Important team policies:

- Treat GitHub Actions on Linux as the canonical production release mechanism;
  do not encourage manual deployment from developer laptops.
- Confirm the OCI host architecture. The Buildx workflow currently relies on
  the runner's default platform; explicitly build/test each required platform
  if production may run ARM as well as AMD64.
- Understand that image rollback does not reverse database migrations.
  Design schema changes using expand/contract steps and separate destructive
  cleanup into later releases.
- Keep local archive verification, but also schedule encrypted off-host backups
  and test restores. A local VM dump is not disaster recovery.
- Choose one supported operator path for production backups. The Bash script
  enforces POSIX file modes; Windows ACLs are not equivalent. Production
  secret handling and permission checks should remain on Linux/CI unless the
  PowerShell path is explicitly brought to and tested at parity.
- Document observability ownership: health endpoints, structured logs,
  retention, alert routing, and who responds to failed deployments.

## Suggested repository conventions

Keep the existing major boundaries and grow them deliberately:

```text
src/
  app/                 Laravel application code
  resources/js/        Inertia pages and React UI
  routes/              HTTP and console routes
  tests/               Pest unit and feature tests
docker/                Dockerfiles, Nginx, container bootstrap
scripts/               Local wrappers and Linux release helpers
.devcontainer/         VS Code container configuration
.github/workflows/     CI and protected release automation
docs/                  Team onboarding, decisions, operations (future)
```

As the team grows, add domain folders within these boundaries rather than
creating a second application architecture. Keep operational incident notes
useful, but promote durable onboarding and operating procedures into the
contributor documentation so new members do not need incident history to run
the project.

## Remaining implementation sequence

1. Configure required PR status checks, branch protection, and protected
   production Environment reviewers in GitHub repository settings.
2. Confirm OCI host architecture and rehearse backup restore and
   migration-safe rollback.
3. Adopt expand/contract migrations before production schema changes and
   define observability ownership.
4. Organize application code by real domains as features grow; move existing
   files only when there is a concrete maintainability benefit.

## Completion criteria

- A new Linux or Windows contributor follows the root README and
  `CONTRIBUTING.md` without host PHP/Node setup.
- The selected Compose engine is clear; local URLs resolve to its containers.
- Normal setup does not scaffold or mutate tracked dependency manifests, and
  lockfile refresh preserves database volumes.
- CI provides Linux application checks, automation lint, and Windows
  script/configuration validation; branch protection requires the relevant
  status checks.
- Application code, tests, and frontend pages follow an agreed feature
  organization without unnecessary abstractions.
- Production release, secret handling, supported image architecture, backup,
  restore, and migration rollback limitations are documented and rehearsed.
