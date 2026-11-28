#!/bin/bash
set -euo pipefail

# Stages packages/ffmpeg-socialdl inside a termux-packages checkout by copying
# upstream Android patches and auto-inheriting TERMUX_PKG_VERSION, TERMUX_PKG_SHA256,
# and _FFMPEG_SOVER from upstream packages/ffmpeg/build.sh.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO="${1:-$ROOT/termux-packages}"
UPSTREAM="$REPO/packages/ffmpeg/build.sh"
TEMPLATE="$ROOT/recipes/ffmpeg-socialdl/build.sh"
DST_DIR="$REPO/packages/ffmpeg-socialdl"

[ -f "$UPSTREAM" ] || { echo "ERROR: $UPSTREAM not found" >&2; exit 1; }
[ -f "$TEMPLATE" ] || { echo "ERROR: $TEMPLATE not found" >&2; exit 1; }

rm -rf "$DST_DIR"
cp -a "$REPO/packages/ffmpeg" "$DST_DIR"
cp -f "$TEMPLATE" "$DST_DIR/build.sh"

python3 - "$UPSTREAM" "$DST_DIR/build.sh" << 'PYEOF'
import re, sys

up_path, dst_path = sys.argv[1], sys.argv[2]
up = open(up_path).read()
dst = open(dst_path).read()

ver_m = re.search(r'^(TERMUX_PKG_VERSION=.*)$', up, re.M)
sha_m = re.search(r'^(TERMUX_PKG_SHA256=.*)$', up, re.M)
sover_m = re.search(r'(declare -gA _FFMPEG_SOVER=\([\s\S]*?\n\t\))', up)

if not ver_m or not sha_m:
    sys.exit("ERROR: could not extract TERMUX_PKG_VERSION / TERMUX_PKG_SHA256 from upstream ffmpeg/build.sh")

dst = re.sub(r'^TERMUX_PKG_VERSION=.*$', ver_m.group(1), dst, count=1, flags=re.M)
dst = re.sub(r'^TERMUX_PKG_SHA256=.*$', sha_m.group(1), dst, count=1, flags=re.M)
if sover_m:
    dst = re.sub(r'declare -gA _FFMPEG_SOVER=\([\s\S]*?\n\t\)', sover_m.group(1), dst, count=1)

open(dst_path, "w").write(dst)
ver = ver_m.group(1).split("=", 1)[1].strip().strip('"').strip("'")
print(ver)
PYEOF
