#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$REPO_DIR/shim/qs-wloutput-fix.c"
OUT_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/material-glass"
OUT_SO="$OUT_DIR/libqs-wloutput-fix.so"

mkdir -p "$OUT_DIR"

echo "Compiling Quickshell wl_output reload crash fix shim..."
gcc -shared -fPIC -O2 -Wall -Wextra "$SRC" -ldl -o "$OUT_SO.tmp"
mv -f "$OUT_SO.tmp" "$OUT_SO"
echo "Installed $OUT_SO"
