#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$ROOT/termux-packages"
CONTAINER_NAME="termux-package-builder"

log() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
die() { printf '\n\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

[ -d "$REPO" ] || die "$REPO not found. Run ./setup.sh first."

TARGET="${1:-all}"
shift || true
ARCHES=("$@")
if [ "${#ARCHES[@]}" -eq 0 ]; then
    ARCHES=(aarch64 arm i686 x86_64)
fi

container_running() {
    [ "$(docker inspect -f '{{.State.Running}}' "$CONTAINER_NAME" 2>/dev/null || echo false)" = "true" ]
}

ensure_container() {
    if container_running; then
        log "Container '$CONTAINER_NAME' is already running."
        return 0
    fi
    log "Container '$CONTAINER_NAME' is not running. Starting it via run-docker.sh..."
    ( cd "$REPO" && ./scripts/run-docker.sh echo "Container ready" )
    if ! container_running; then
        die "Container '$CONTAINER_NAME' failed to start. Check Docker status or re-run ./setup.sh."
    fi
    log "Container '$CONTAINER_NAME' is up."
}

sync_scripts() {
    cp -f "$ROOT/scripts/build_ffmpeg.sh" "$REPO/build_ffmpeg.sh"
    cp -f "$ROOT/scripts/build_node.sh"   "$REPO/build_node.sh"
    chmod +x "$REPO/build_ffmpeg.sh" "$REPO/build_node.sh"
    "$ROOT/scripts/stage_ffmpeg_recipe.sh" "$REPO" >/dev/null
}

sync_outputs() {
    local tool="$1"
    local src="$REPO/output/$tool/jniLibs"
    [ -d "$src" ] || die "expected outputs in $src not found"
    mkdir -p "$ROOT/$tool"
    rm -rf "$ROOT/$tool/jniLibs"
    cp -a "$src" "$ROOT/$tool/jniLibs"
    echo "[$(date -Is)] Outputs ready in: $ROOT/$tool/jniLibs"
}

build_ffmpeg() {
    log "Building FFmpeg (ffmpeg-socialdl) for: ${ARCHES[*]}"
    cd "$REPO"
    ./scripts/run-docker.sh env FFMPEG_PKG=ffmpeg-socialdl ./build_ffmpeg.sh "${ARCHES[@]}"
    sync_outputs ffmpeg
}

build_node() {
    log "Building Node.js for: ${ARCHES[*]}"
    cd "$REPO"
    PREP_ONLY=1 ./build_node.sh
    ./scripts/run-docker.sh ./build_node.sh "${ARCHES[@]}"
    sync_outputs node
}

case "$TARGET" in
    all|ffmpeg|node) ;;
    *)
        echo "Usage: $0 [all|ffmpeg|node] [aarch64 arm i686 x86_64]" >&2
        exit 1
        ;;
esac

sync_scripts
ensure_container

case "$TARGET" in
    all)
        build_ffmpeg
        build_node
        ;;
    ffmpeg)
        build_ffmpeg
        ;;
    node)
        build_node
        ;;
esac

log "Build complete!"
