#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ANIMATE_DIR="$REPO_DIR/animate"
DEPS_DIR="$REPO_DIR/decor/.deps"
OUT_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/wayfire/plugins"
OUT_SO="$OUT_DIR/libmg-animate.so"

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

SYS_CFLAGS=($(pkg-config --cflags pixman-1 wayland-server libdrm))
SYS_LIBS=($(pkg-config --libs pixman-1 wayland-server))

mkdir -p "$OUT_DIR"

echo "Compiling Material Glass Wayfire animation plugin..."
# Note: default symbol visibility (no -fvisibility=hidden) ensures RTTI typeinfo for
# wf::shared_data::detail::shared_data_t<wf::animate::animate_effects_registry_t>
# matches libanimate.so cleanly across shared-library boundaries; -fno-gnu-unique
# allows clean dlclose() hot-reloads in a live Wayfire session.
g++ -std=c++17 -O2 -Wall -Wextra -Wno-unused-parameter -fPIC -shared \
    -fno-gnu-unique \
    -DWLR_USE_UNSTABLE -DWAYFIRE_PLUGIN \
    "${EXTRA_INC[@]}" \
    "${SYS_CFLAGS[@]}" \
    "$ANIMATE_DIR/animate.cpp" \
    "${SYS_LIBS[@]}" \
    -o "$OUT_SO.tmp"

mv -f "$OUT_SO.tmp" "$OUT_SO"
echo "Installed $OUT_SO"
