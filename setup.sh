#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$ROOT/termux-packages"
IMAGE="ghcr.io/termux/package-builder"
CONTAINER_NAME="termux-package-builder"

log()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
info() { printf '    %s\n' "$*"; }
die()  { printf '\n\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

# 1. Verify prerequisites
log "1/5 Checking prerequisites..."
command -v git >/dev/null 2>&1    || die "git is not installed. Install git and re-run."
command -v docker >/dev/null 2>&1 || die "docker is not installed. Install Docker Engine and re-run."
if ! docker info >/dev/null 2>&1; then
    die "Cannot talk to the Docker daemon. Ensure Docker is running and your user is in the 'docker' group (sudo usermod -aG docker \$USER, then re-login)."
fi
info "git OK, Docker $(docker info --format '{{.ServerVersion}}') OK"

# 2. Clone (or optionally update) termux-packages
log "2/5 Preparing termux-packages..."
FRESH_CLONE=0
if [ ! -d "$REPO/.git" ]; then
    info "Cloning termux/termux-packages (shallow)..."
    git clone --depth 1 https://github.com/termux/termux-packages.git "$REPO"
    FRESH_CLONE=1
elif [ "${1:-}" = "--update" ]; then
    info "Updating termux-packages to latest master..."
    git -C "$REPO" fetch --depth 1 origin
    git -C "$REPO" reset --hard origin/master
else
    info "termux-packages already present (pass --update to refresh)"
fi

# 3. Install FFmpeg recipe & build script
log "3/5 Setting up FFmpeg (ffmpeg-socialdl)..."
cp -f "$ROOT/scripts/build_ffmpeg.sh" "$REPO/build_ffmpeg.sh"
chmod +x "$REPO/build_ffmpeg.sh"
FFMPEG_VER="$("$ROOT/scripts/stage_ffmpeg_recipe.sh" "$REPO")"
info "Installed trimmed recipe: packages/ffmpeg-socialdl (FFmpeg ${FFMPEG_VER:-unknown})"
info "Installed build script:   build_ffmpeg.sh"

# 4. Install Node.js build script & apply host-side shell patch
log "4/5 Setting up Node.js..."
cp -f "$ROOT/scripts/build_node.sh" "$REPO/build_node.sh"
chmod +x "$REPO/build_node.sh"
NODE_VER="$(sed -n 's/^TERMUX_PKG_VERSION="\?\([^"]*\)"\?/\1/p' "$REPO/packages/nodejs/build.sh" | head -1)"
info "Installed build script:   build_node.sh (Node.js ${NODE_VER:-unknown})"
info "Patching Node.js recipe so child_process uses /system/bin/sh instead of Termux's sh..."
( cd "$REPO" && PREP_ONLY=1 ./build_node.sh )

# 5. Pull Termux builder image & initialize/start the container
log "5/5 Starting $CONTAINER_NAME Docker container..."
if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
    info "Pulling $IMAGE (~5 GB, one-time download)..."
    docker pull "$IMAGE"
else
    info "Docker image $IMAGE already cached locally"
fi

# Recreate container if termux-packages was freshly cloned (new inode) or mounted to a different path
if docker container inspect "$CONTAINER_NAME" >/dev/null 2>&1; then
    MOUNT_SRC="$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/home/builder/termux-packages"}}{{.Source}}{{end}}{{end}}' "$CONTAINER_NAME" 2>/dev/null || true)"
    if [ "$FRESH_CLONE" = "1" ] || [ "$MOUNT_SRC" != "$REPO" ]; then
        info "Removing stale $CONTAINER_NAME container (mount changed or repo re-cloned)..."
        docker rm -f "$CONTAINER_NAME" >/dev/null
    elif [ "$(docker inspect -f '{{.State.Running}}' "$CONTAINER_NAME" 2>/dev/null || echo false)" = "true" ] && \
         ! docker exec "$CONTAINER_NAME" test -d /home/builder/termux-packages >/dev/null 2>&1; then
        info "Removing broken $CONTAINER_NAME container (stale mount inode)..."
        docker rm -f "$CONTAINER_NAME" >/dev/null
    fi
fi

info "Starting container (sudo may prompt once on Ubuntu/Debian to load AppArmor profile)..."
( cd "$REPO" && ./scripts/run-docker.sh echo "Container ready" )

mkdir -p "$ROOT/ffmpeg" "$ROOT/node" "$ROOT/logs"

log "Setup complete! Ready to build:"
info "./build_all.sh              # FFmpeg (${FFMPEG_VER:-?}) + Node.js (${NODE_VER:-?}), all 4 ABIs"
info "./build_all.sh ffmpeg       # FFmpeg only"
info "./build_all.sh node         # Node.js only"
info "./build_all.sh <all|ffmpeg|node> <arch...>  # specific ABI(s): aarch64 (arm64-v8a), arm (armeabi-v7a), i686 (x86), x86_64"
info "  e.g. ./build_all.sh ffmpeg aarch64         # FFmpeg for arm64-v8a only"
