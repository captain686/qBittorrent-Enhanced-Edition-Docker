# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

This repo is not a source-code project: it packages upstream prebuilt `qbittorrent-nox` static binaries from `c0re100/qBittorrent-Enhanced-Edition` into a minimal Docker image supporting `linux/amd64` and `linux/arm64`. The only code is a multi-stage `Dockerfile`, three shell scripts (`script/upgrade.sh`, `script/start.sh`, `check.sh`), a preconfiguration file, and two GitHub Actions workflows. There are no unit tests; CI runs shellcheck, a build, smoke tests, and a runtime health test.

## Commands

```bash
# Build latest upstream release
docker build -t qbittorrent-ee .

# Build against a pinned upstream tag (must be an upstream git tag, e.g. release-5.2.1.10)
docker build --build-arg QBITTORRENT_RELEASE=release-5.2.1.10 -t qbittorrent-ee .

# Smoke tests
docker run --rm qbittorrent-ee qbittorrent-nox -v
docker run --rm -e PUID=$(id -u) -e PGID=$(id -g) qbittorrent-ee qbittorrent-nox -v

# Version check (requires bash + curl + jq; GITHUB_TOKEN optional)
bash check.sh
GITHUB_TOKEN=... bash check.sh

# Lint the shell scripts
shellcheck check.sh script/start.sh script/upgrade.sh

# Run the published image
docker compose up -d
```

## Architecture

- `script/upgrade.sh <target_dir> [release] [arch]` runs in the `downloader` build stage. It maps `amd64`/`x86_64` to `x86_64` and `arm64`/`aarch64` to `aarch64` (falling back to `uname -m` when the arch arg is empty), selects `qbittorrent-enhanced-nox_<arch>-linux-musl_static.zip` from GitHub Releases, downloads with retries/timeouts/HTTPS-only, verifies the zip with `unzip -t`, extracts to `<target_dir>`, and marks `qbittorrent-nox` executable. `latest` uses `/releases/latest/download/`; anything else is a tag via `/releases/download/<tag>/`.
- `Dockerfile` has three stages, with base images pinned by digest:
  - `downloader` (`alpine:3.22`, `TARGETARCH` passed to `upgrade.sh`) fetches the binary into `/qbittorrent`.
  - `runtime-tools` (`alpine:3.22`) installs `ca-certificates`, `su-exec`, `tzdata`.
  - The final `busybox:1.37.0-musl` stage copies the binary, certs, the target-arch loader via `/lib/ld-musl-*.so.1` wildcard, `su-exec`, `/usr/share/zoneinfo`, `script/start.sh`, and the bundled `qBittorrent.conf` template. It defines OCI labels, sets `TZ=UTC`, adds a `qbittorrent` user/group at UID/GID 1000, and installs the template to `/usr/local/share/qbittorrent/qBittorrent.conf`. `HEALTHCHECK` hits `${QBITTORRENT_HEALTHCHECK_URL}` (default `http://127.0.0.1:8080`); any HTTP response (including `401`) counts as healthy.
- `script/start.sh` is the `ENTRYPOINT` (busybox `/bin/sh`). It validates numeric `PUID`/`PGID` and a 3-4 digit octal `UMASK`. For lossless upgrades, when `QBITTORRENT_CONFIG_DIR` is the default `/home/qbittorrent` but that location has no `qBittorrent.conf` and either `/root/.config/qBittorrent/qBittorrent.conf` exists or `/root` is a bind mount (old compose layout), it falls back to `config_dir=/root` (old image layout) so existing host `./root:/root` mounts keep working. It then derives `XDG_CONFIG_HOME`/`XDG_CACHE_HOME` from the chosen `QBITTORRENT_CONFIG_DIR` when unset, creates config/download/cache dirs, copies the bundled `qBittorrent.conf` into `$XDG_CONFIG_HOME/qBittorrent/qBittorrent.conf` **only if absent** (and only if the template exists), applies `UMASK`, exports `HOME`/`XDG_CONFIG_HOME`/`XDG_CACHE_HOME`. If both `PUID` and `PGID` are non-zero it recursively chowns config/cache/config-dir trees, chowns the download dir recursively only when its top-level owner does not already match (so steady-state restarts do not walk large download libraries), then re-execs via `/sbin/su-exec`. If both are zero it runs as root; if only one is set it warns to stderr and runs as root. `CMD` is `qbittorrent-nox --confirm-legal-notice`.
- Key env vars: `QBITTORRENT_HOME` (binary dir, on `PATH`), `QBITTORRENT_CONFIG_DIR` (default `/home/qbittorrent`, mounted as `./root`), `QBITTORRENT_DOWNLOAD_DIR` (default `/opt/download`, mounted as `./downloads`), `QBITTORRENT_DEFAULT_CONFIG_FILE` (override for bundled template path), `QBITTORRENT_HEALTHCHECK_URL`, `PUID`/`PGID`/`UMASK`/`TZ`.
- `qBittorrent.conf` is the bundled default WebUI/BitTorrent preconfiguration (WebUI port 8080, torrent port 55320, legal notice accepted).
- `qbittorrent-nox_version` is a single-line file holding the current upstream release tag; CI writes the tag detected by `check.sh` and commits it.
- `docker-compose.yml` mirrors the GHCR image `ghcr.io/captain686/qbittorrent:latest`, is interpolated from `.env` (see `.env.example` for `IMAGE`, `CONTAINER_NAME`, `PUID`, `PGID`, `UMASK`, `TZ`, `CONFIG_PATH`, `DOWNLOAD_PATH`, `WEBUI_PORT`, `TORRENT_PORT`; `.env` is git/docker-ignored), and adds `restart: unless-stopped`, 30s stop grace, `no-new-privileges`, and json-file log rotation. `.gitignore` ignores `/root/`, `/downloads/`, `/run/`, `/ci/`; `.dockerignore` excludes docs, CI metadata, env files, version check files, and those runtime dirs.

## Versions check (`check.sh`)

`check.sh` (bash, requires `curl` and `jq`) fetches `/repos/c0re100/qBittorrent-Enhanced-Edition/releases/latest`, parses with `jq` (adds `Authorization` header when `GITHUB_TOKEN` is set), validates both `x86_64` and `aarch64` static assets exist and return HTTP 200, then compares the tag with `qbittorrent-nox_version`. Output is a single stdout string: `true` (writes new tag to the version file) or `false`; any API/asset failure writes an error to stderr and exits non-zero, which fails the CI check job instead of being silently treated as "no update".

## CI / release flow

- `.github/workflows/Docker_Image_Build.yml` (schedule daily 02:00 UTC + `workflow_dispatch`, `contents: write` + `packages: write`, concurrency group):
  1. `check-update` job runs `bash check.sh`, exposes `update` and `version` outputs.
  2. `build` job runs only when `update == 'true'`: sets up QEMU + Buildx, logs in to GHCR with `GITHUB_TOKEN`, builds with `platforms: linux/amd64,linux/arm64`, passes `build-args: QBITTORRENT_RELEASE=<version>` so the built binary matches the version file, pushes `ghcr.io/<owner>/qbittorrent:latest` and `:...<version>`, adds OCI source/revision/version labels, then commits and pushes `qbittorrent-nox_version` (only that file) with message `🚀 <tag>` using the built-in token.
- `.github/workflows/CI.yml` (push to `main`, pull requests, `workflow_dispatch`): `lint` runs `shellcheck`; `build-test` builds a pinned `linux/amd64` image, runs root/non-root `qbittorrent-nox -v` smoke tests, then starts the container with mounted dirs and asserts health becomes `healthy`, the bundled config was seeded, and WebUI returns `401`.
