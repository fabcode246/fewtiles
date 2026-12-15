#!/usr/bin/env bash
# Launch the renderer on the Windows host, capture the screen, close it again.
#   scripts/show.sh [out.png] [--keep]
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
WIN=/mnt/c/Windows/System32
DEST=/mnt/c/Users/Fab/AppData/Local/Temp/ft
OUT="${1:-/tmp/fewtiles.png}"
KEEP="${2:-}"
ZIG=~/tools/zig/zig
EXE='C:\Users\Fab\AppData\Local\Temp\ft\fewtiles.exe'

kill_app() { (cd "$WIN" && timeout 15 cmd.exe /c "taskkill /IM fewtiles.exe /F" >/dev/null 2>&1) || true; }
kill_app
sleep 1
mkdir -p "$DEST"
(cd "$REPO" && "$ZIG" build-exe src/win32.zig -target x86_64-windows -O ReleaseSmall \
  --subsystem windows -femit-bin="$DEST/fewtiles.exe" \
  --cache-dir .zig-cache -luser32 -lgdi32 -lgdiplus) || exit 1

(cd "$WIN" && timeout 15 cmd.exe /c start "" "$EXE")
sleep 3
(cd "$WIN" && timeout 60 winvision shot FewTiles -o "$OUT" 2>&1 | tail -1)
echo "shot: $OUT"
[ "$KEEP" = "--keep" ] || kill_app
