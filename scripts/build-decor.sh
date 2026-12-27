#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DECOR_DIR="$REPO_DIR/decor"
DEPS_DIR="$DECOR_DIR/.deps"
OUT_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/wayfire/plugins"
OUT_SO="$OUT_DIR/libmaterial-glass-decor.so"

# Use system wayfire-devel if installed; otherwise auto-fetch matching Fedora devel headers locally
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

echo "Compiling Material Glass Wayfire decoration plugin..."
g++ -std=c++17 -O2 -fPIC -shared -fno-gnu-unique -fvisibility=hidden -fvisibility-inlines-hidden -Wl,-Bsymbolic \
    -DWLR_USE_UNSTABLE -DWAYFIRE_PLUGIN \
    "${EXTRA_INC[@]}" \
    "${SYS_CFLAGS[@]}" \
    "$DECOR_DIR/decoration.cpp" \
    "$DECOR_DIR/deco-subsurface.cpp" \
    "$DECOR_DIR/deco-layout.cpp" \
    "$DECOR_DIR/deco-button.cpp" \
    "$DECOR_DIR/deco-theme.cpp" \
    "$REPO_DIR/glass/shader.cpp" \
    "${SYS_LIBS[@]}" \
    -o "$OUT_SO.tmp"

mv -f "$OUT_SO.tmp" "$OUT_SO"
echo "Installed $OUT_SO"
