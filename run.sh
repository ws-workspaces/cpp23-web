#!/usr/bin/env bash
# run.sh — run a command inside the cpp23-web workspace container.
# This is the ONLY sanctioned way to build, test, lint, or generate code for C++23 + web projects:
#   run.sh "scripts/build.sh debug"   (from the project root)
# Mounts the project at /work and $WS_ROOT at /ws (the container sees the shared root).
# Optional env vars:
#   WS_ROOT         — shared workspace root on host (default: $HOME/ws)
#   WS_DOCKER_ARGS  — extra docker run flags (e.g. "-p 127.0.0.1:20610:20610")
#   EM_CACHE        — Emscripten cache path inside container (default: pre-warmed image cache)
set -eu
WS_ROOT="${WS_ROOT:-$HOME/ws}"
IMG="ws-workspaces-cpp23-web:latest"
PROJ="$(pwd)"

EXTRA_ARGS=()
if [ -n "${WS_DOCKER_ARGS:-}" ]; then
    read -r -a EXTRA_ARGS <<< "$WS_DOCKER_ARGS"
fi

TTY=""
[ -t 0 ] && TTY="-t"

ENV_ARGS=(
    -e HOME=/tmp
    -e XDG_CACHE_HOME=/tmp/.cache
    -e PNPM_HOME=/tmp/.pnpm
    -e npm_config_cache=/tmp/.npm
    -e "EM_CACHE=${EM_CACHE:-/opt/emsdk/upstream/emscripten/cache}"
    -e WS_ROOT=/ws
    -e WS_WORKSPACE=cpp23-web
)

DOCKER_BASE=(
    docker run --rm --init --shm-size=1g
    --security-opt seccomp=unconfined
    -i ${TTY:+$TTY}
    --user "$(id -u):$(id -g)"
    -v "$PROJ":/work -v "$WS_ROOT":/ws
    "${ENV_ARGS[@]}"
    "${EXTRA_ARGS[@]}"
    "$IMG"
)

if [ "$#" -eq 0 ]; then
    exec "${DOCKER_BASE[@]}" /bin/bash
fi

exec "${DOCKER_BASE[@]}" bash -c "$*"
