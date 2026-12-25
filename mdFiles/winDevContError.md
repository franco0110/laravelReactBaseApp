# RCA: Windows / WSL Dev Container Startup Failure

## Incident Summary

VS Code Dev Containers could not start the Laravel development container on 2026-12-25. Startup stopped when the Docker CLI tried to contact the Docker Engine. In the WSL session shown in the log, the Docker CLI selected the `default` context and could not connect to `unix:///var/run/docker.sock` because the socket did not exist.

The available evidence establishes that Docker Engine was not reachable from the environment used by Dev Containers. It does not distinguish whether Docker Desktop was stopped, its Linux engine was still starting, or Docker Desktop's WSL integration for Ubuntu was disabled or unhealthy.

## Impact

- The Dev Container did not start, so the development workspace was not opened inside the configured `app` service.
- The log ends at Docker availability checking. It contains no Compose build/start result and no Laravel container startup result.
- This is an environment/daemon connectivity failure, not evidence of an application, PHP, Laravel, or Dockerfile failure.

## Evidence

### From the Dev Containers log

- The selected WSL distro was `Ubuntu`.
- The project path was translated to `/mnt/c/Users/Franco/Documents/GitHub/laravelProject`.
- WSL reported the user as `franco` and home directory as `/home/franco`.
- Docker CLI reported version `29.10.2` and context `default`.
- `docker version` failed with:
  `failed to connect to the docker API at unix:///var/run/docker.sock ... no such file or directory`
- Dev Containers then reported `Docker returned an error code 1` during its Docker availability check.
- The log does not show a subsequent Compose build or container creation.

### Follow-up environment checks

- `wsl -l -v` reported Ubuntu as `Running`, version `2`.
- A Docker check from the current Windows PowerShell environment reported context `desktop-linux`, but failed because `//./pipe/dockerDesktopLinuxEngine` did not exist.
- These checks support the conclusion that the Docker Linux engine was unavailable at the time of those checks as well. They do not prove which Docker Desktop setting or service state caused it.

## Root Cause

**Docker Engine was unavailable to the Dev Containers extension.** The Docker client executable was present, but its configured endpoint had no listening daemon/socket. Dev Containers requires a reachable Docker Engine before it can process the Compose-based container configuration, so startup stopped at this prerequisite.

The precise underlying cause remains unconfirmed. The most likely causes to check are:

1. Docker Desktop was not running or its Linux engine had not finished starting.
2. Docker Desktop's WSL 2 engine or Ubuntu WSL integration was disabled or had become unhealthy.
3. Docker Desktop or WSL had been restarted/upgraded and the WSL integration had not re-established the Docker socket.

## Contributing Symptoms (Not the Root Cause)

### Slow WSL path translation

The `wslpath -u` operation translating the Windows workspace path took approximately 79 seconds. The repository is on the Windows filesystem and was accessed from WSL through `/mnt/c`. This can make filesystem-heavy development workflows slower, but the log shows the operation eventually completed. It did not cause the Docker socket error.

### Slow shell environment probe

The `loginInteractiveShell` probe exceeded its 10-second warning threshold. The process tree showed a login Bash shell, and the probe completed after approximately 24 seconds. A slow or blocking shell startup script can delay Dev Containers environment discovery; it is separate from the Docker daemon failure.

### VS Code server file checks

Several checks for an existing VS Code server installation returned exit code 1. These were availability checks for candidate server paths and were followed by Dev Containers setup. They are not the fatal error in this log.

## Project Configuration Review

The repository has a Dev Container definition in `.devcontainer/devcontainer.json`. It combines the root `docker-compose.yml` with `.devcontainer/docker-compose.devcontainer.yml`, targets the `app` service, and configures `/workspace` as the VS Code workspace folder. The Dev Container override mounts the repository at `/workspace`; the base Compose file mounts `src/` at `/var/www/html` for the application.

Nothing in the reviewed Dev Container configuration explains the missing Docker socket. Compose parsing/building was not reached in the captured failure.

## Follow-up Finding: WSL Relay Mirrors Another Project's Ports

Windows showed `wslrelay` listening on `127.0.0.1:8080` and `127.0.0.1:8081`. Inspection inside Ubuntu WSL identified the services behind those listeners:

- `bestdealshub-nginx-1`, from the separate `laravelReact_app` project, is running with `127.0.0.1:8080->80`.
- `bestdealshub-reverb-1` from that project is running with `127.0.0.1:8081->8080`.

WSL's localhost forwarding exposes these WSL-side Docker port bindings on Windows through `wslrelay`; `wslrelay` is not an independently configurable port assignment. The inspected WSL settings have no per-port relay remapping option. Disabling localhost forwarding would affect all forwarded WSL services and is not an appropriate fix.

This repository's Nginx is configured to use host port `8080` by default. To keep it there, the other project's Nginx mapping was changed to `127.0.0.1:9090:80`, its Dev Container forwarding and `APP_URL` defaults were updated to `9090`, and only its Nginx container was recreated. Its Reverb listener remains on `8081`, which does not conflict with this Nginx binding. `projectone-nginx-1` then started on host port `8080`, and a Windows request to `http://127.0.0.1:8080/` returned HTTP 200.

## Scheduler and Related Service Errors

In the `projectone` Compose project, `projectone-scheduler-1` and `projectone-nginx-1` were in `Created` state, not running, and had no logs. The `horizon` and `reverb` containers were restarting with `Failed opening required '/var/www/html/vendor/autoload.php'`. The same file is absent from the app container, and `src/vendor/autoload.php` is absent from the checkout. This is a separate dependency/bootstrap issue; once the scheduler starts, it will also need Laravel's Composer dependencies.

The development setup script runs the one-shot `setup` service, which installs dependencies into the shared `composer_vendor` volume and performs initial setup. On a fresh checkout, complete that documented setup before expecting Scheduler, Horizon, or Reverb to run. Do not delete database volumes as part of this recovery.

## Earlier Finding: Compose Requires a Root `.env`

An earlier validation found a separate, reproducible configuration blocker: the root `.env` file was absent, so Compose interpolation of the required `DB_PASSWORD` failed with:

`DB_PASSWORD is missing a value: Set DB_PASSWORD in root .env`

This occurs during Compose interpolation, before image builds or container startup, and is independent of the Docker socket failure. The root `.env` is now present; retain its local credentials and ensure `DB_PASSWORD` is non-empty. Do not overwrite it with `.env.example`.

If setting up a fresh checkout, create the ignored root `.env` from `.env.example` and replace its placeholder password with a unique local-development password. Do not copy real credentials into this report. Then validate both Compose files together:

```powershell
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
notepad .env
docker compose -f docker-compose.yml -f .devcontainer/docker-compose.devcontainer.yml config --quiet
```

## Volume and Linux-Script Assessment

The Dev Container Compose override mounts the repository at `/workspace`; the base Compose file separately mounts `src/` at `/var/www/html` and uses named volumes for `vendor` and `node_modules`. These are distinct mount targets and do not conflict. The Dev Container uses `/workspace` as its VS Code workspace folder, while Laravel commands and the application run from `/var/www/html`.

The bootstrap script is copied into the Linux image and invoked there with Bash. It is not executed by Windows, so its Linux commands are expected. The project being under `/mnt/c` can make filesystem operations slower, but the reviewed mounts and scripts do not explain either the missing Docker socket or the missing `DB_PASSWORD`.

## Recovery Procedure

1. Ensure the repository-root `.env` exists and defines a unique, non-empty local `DB_PASSWORD`; see the Compose validation command above.
2. The other project's Nginx now uses `9090`; confirm host port `8080` is available from Windows before starting this project's Nginx.
3. Start Docker Desktop and wait for its engine status to indicate it is running.
4. In Docker Desktop settings, confirm **Use the WSL 2 based engine** is enabled.
5. Under **Resources > WSL Integration**, enable integration for **Ubuntu**, then apply/restart if prompted.
6. From PowerShell, restart WSL if integration still appears stale:

   ```powershell
   wsl --shutdown
   ```

   Reopen Ubuntu after Docker Desktop is running.

7. In an Ubuntu/WSL terminal, verify Docker can reach both client and server:

   ```bash
   docker version
   ```

   The output must include a **Server** section. If it only prints the client or reports a missing socket, Dev Containers will still fail; revisit Docker Desktop's engine and WSL integration state.

8. Run the project's documented first-time setup so the shared Composer dependency volume is populated. Once that succeeds, in VS Code run **Dev Containers: Rebuild and Reopen in Container**.

Do not use `docker compose down -v` as a troubleshooting step; it can delete named database and dependency volumes.

## Verification / Exit Criteria

- `docker version` in Ubuntu displays both Client and Server sections.
- `docker compose -f docker-compose.yml -f .devcontainer/docker-compose.devcontainer.yml config --quiet` exits successfully from the repository root.
- The development app responds at `http://localhost:8080`; Nginx binds the host port configured by `APP_PORT`.
- VS Code Dev Containers proceeds past the Docker availability check.
- Compose builds/starts the configured services and VS Code opens the `app` service.
- If startup fails again, capture the new log beginning at the first error; distinguish Docker connectivity errors from Compose interpolation, image-build, environment, or application errors.

## Preventive Improvements

- Keep Docker Desktop running and Ubuntu WSL integration enabled before reopening the Dev Container.
- Consider keeping active repositories in the Ubuntu filesystem (for example, under `/home/franco/`) to avoid Windows-mounted filesystem latency. This is a performance improvement, not a requirement for Docker connectivity.
- Review Ubuntu shell startup files (`~/.bashrc`, `~/.profile`, and related scripts) for prompts, network calls, or commands that wait for input when investigating slow environment probes.
