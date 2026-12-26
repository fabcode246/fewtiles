#!/usr/bin/env bash
# Build the native renderer and drop it where the Hermes / OpenCode tools look for it.
# The exe takes: fewtiles.exe <doc.fewt> <result.txt>
#   argv[1] document (falls back to the embedded example when absent)
#   argv[2] result path — "action:<message>" on a button click, "closed" on close/Esc
set -euo pipefail
ROOT="$HOME/fewtiles"
OUT="${FEWTILES_HOME:-/mnt/c/Users/Fab/AppData/Local/FewTiles}"
mkdir -p "$OUT"
"$HOME/tools/zig/zig" build-exe "$ROOT/src/win32.zig" \
  -target x86_64-windows -O ReleaseSmall --subsystem windows \
  -femit-bin="$OUT/fewtiles.exe" --cache-dir "$ROOT/.zig-cache" \
  -luser32 -lgdi32 -lgdiplus -lshell32
cp "$ROOT/web/duck.jpg" "$OUT/duck.jpg"
echo "deployed $OUT/fewtiles.exe"
