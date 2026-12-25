#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
QSB="${QSB:-$(command -v qsb-qt6 || command -v qsb || true)}"

if [ -z "$QSB" ]; then
    echo "Error: qsb-qt6 (qt6-qtshadertools) not found in PATH." >&2
    exit 1
fi

"$QSB" --qt6 \
    -o "$REPO_DIR/quickshell/shaders/liquid_glass.frag.qsb" \
    "$REPO_DIR/quickshell/shaders/liquid_glass.frag"

echo "Built $REPO_DIR/quickshell/shaders/liquid_glass.frag.qsb"
