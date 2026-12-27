#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OVERVIEW_DIR="$REPO_DIR/overview"
DEPS_DIR="$REPO_DIR/decor/.deps"
OUT_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/wayfire/plugins"
OUT_SO="$OUT_DIR/libmg-overview.so"

# Use system wayfire-devel if installed; otherwise reuse/fetch Fedora devel headers in decor/.deps
EXTRA_INC=()
if pkg-config --exists wayfire wf-config wlroots-0.19 2>/dev/null && [ -f /usr/include/glm/glm.hpp ]; then
    EXTRA_INC+=($(pkg-config --cflags wayfire wf-config wlroots-0.19))
else
    if [ ! -f "$DEPS_DIR/usr/include/wayfire/plugin.hpp" ] || \
       [ ! -f "$DEPS_DIR/usr/include/wayfire/config/file.hpp" ] || \
       [ ! -f "$DEPS_DIR/usr/include/glm/glm.hpp" ]; then
        echo "Fetching Wayfire/wlroots/glm development headers into $DEPS_DIR ..."
        mkdir -p "$DEPS_DIR/rpms"
        (
            cd "$DEPS_DIR/rpms"
            dnf5 download wayfire-devel.x86_64 wf-config-devel.x86_64 wlroots0.19-devel.x86_64 glm-devel.noarch
        )
        (
            cd "$DEPS_DIR"
            for r in rpms/*.rpm; do
                rpm2cpio "$r" | cpio -id --quiet
            done
        )
        rm -rf "$DEPS_DIR/rpms"
    fi
    EXTRA_INC+=(
        "-I$DEPS_DIR/usr/include"
        "-I$DEPS_DIR/usr/include/wlroots-0.19"
    )
fi

SYS_CFLAGS=($(pkg-config --cflags cairo pango pangocairo pixman-1 wayland-server libdrm glesv2))
SYS_LIBS=($(pkg-config --libs cairo pango pangocairo pixman-1 wayland-server glesv2))

mkdir -p "$OUT_DIR"

echo "Compiling Material Glass Wayfire overview plugin..."
g++ -std=c++17 -O2 -Wall -Wextra -Wno-unused-parameter -fPIC -shared \
    -fno-gnu-unique -fvisibility=hidden -fvisibility-inlines-hidden -Wl,-Bsymbolic \
    -DWLR_USE_UNSTABLE -DWAYFIRE_PLUGIN \
    "${EXTRA_INC[@]}" \
    "${SYS_CFLAGS[@]}" \
    "$OVERVIEW_DIR/overview.cpp" \
    "$OVERVIEW_DIR/layout.cpp" \
    "$OVERVIEW_DIR/theme.cpp" \
    "$OVERVIEW_DIR/shader.cpp" \
    "$REPO_DIR/glass/shader.cpp" \
    "${SYS_LIBS[@]}" \
    -o "$OUT_SO.tmp"

mv -f "$OUT_SO.tmp" "$OUT_SO"
echo "Installed $OUT_SO"
