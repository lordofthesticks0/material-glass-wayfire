#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

link_item() {
    local src="$1"
    local dst="$2"
    mkdir -p "$(dirname "$dst")"
    if [ -L "$dst" ]; then
        rm -f "$dst"
    elif [ -e "$dst" ]; then
        local backup="${dst}.bak.$(date +%Y%m%d%H%M%S)"
        echo "Backing up existing $dst -> $backup"
        mv "$dst" "$backup"
    fi
    ln -s "$src" "$dst"
    echo "Linked $dst -> $src"
}

# 1. Build Qt6 Liquid Glass shader if qsb-qt6 is available
if command -v qsb-qt6 >/dev/null 2>&1 || command -v qsb >/dev/null 2>&1; then
    "$REPO_DIR/scripts/build-shaders.sh"
fi

# 1b. Build & install custom Material Glass Wayfire plugins (decor, glass, overview, animate, switcher)
if command -v g++ >/dev/null 2>&1; then
    "$REPO_DIR/scripts/build-decor.sh"
    "$REPO_DIR/scripts/build-glass.sh"
    "$REPO_DIR/scripts/build-overview.sh"
    "$REPO_DIR/scripts/build-animate.sh"
    "$REPO_DIR/scripts/build-switcher.sh"
fi

# 1c. Build & install Quickshell Qt 6.11 wl_output reload-crash fix shim
if command -v gcc >/dev/null 2>&1; then
    "$REPO_DIR/scripts/build-qs-shim.sh"
fi

# 2. Seed local JSON configs from .json.example templates if missing, then symlink user configs
for cfg in liquid-glass.json shell.json; do
    if [ ! -f "$REPO_DIR/config/$cfg" ] && [ -f "$REPO_DIR/config/$cfg.example" ]; then
        cp "$REPO_DIR/config/$cfg.example" "$REPO_DIR/config/$cfg"
        echo "Initialized config/$cfg from config/$cfg.example"
    fi
done

link_item "$REPO_DIR/config/wayfire.ini" "$HOME/.config/wayfire.ini"
link_item "$REPO_DIR/config/hyprlock.conf" "$HOME/.config/hypr/hyprlock.conf"
link_item "$REPO_DIR/config/liquid-glass.json" "$HOME/.config/material-glass/liquid-glass.json"
link_item "$REPO_DIR/config/liquid-glass.json.example" "$HOME/.config/material-glass/liquid-glass.json.example"
link_item "$REPO_DIR/config/shell.json" "$HOME/.config/material-glass/shell.json"
link_item "$REPO_DIR/config/shell.json.example" "$HOME/.config/material-glass/shell.json.example"
link_item "$REPO_DIR/config/material-glass-session.target" "$HOME/.config/systemd/user/material-glass-session.target"
link_item "$REPO_DIR/config/wayfire-portals.conf" "$HOME/.config/xdg-desktop-portal/wayfire-portals.conf"
link_item "$REPO_DIR/config/xdg-desktop-portal-wlr.conf" "$HOME/.config/xdg-desktop-portal-wlr/config"
link_item "$REPO_DIR/quickshell" "$HOME/.config/quickshell/material-glass"

if command -v systemctl >/dev/null 2>&1; then
    systemctl --user daemon-reload || true
fi

# 2b. Expose dynamic Material Glass GTK 3/4 themes read-only to Flatpak apps (e.g. Zen Browser)
if command -v flatpak >/dev/null 2>&1; then
    flatpak override --user \
        --filesystem=xdg-data/themes:ro \
        --filesystem=xdg-config/gtk-3.0:ro \
        --filesystem=xdg-config/gtk-4.0:ro || true
fi

# 3. Symlink helper scripts
for script in wf-ipc wf-screenshot wf-wallpaper wf-touchpad-gestures wf-theme wf-screencast-picker wf-displays; do
    chmod +x "$REPO_DIR/bin/$script"
    link_item "$REPO_DIR/bin/$script" "$HOME/.local/bin/$script"
done

echo ""
echo "User configs & scripts linked!"
echo "Optional system-level steps (run manually with sudo if setting up a fresh machine):"
echo "  sudo install -Dm755 \"$REPO_DIR/session/material-glass-session\" /usr/local/bin/material-glass-session"
echo "  sudo install -Dm644 \"$REPO_DIR/session/material-glass.desktop\" /usr/share/wayland-sessions/material-glass.desktop"
echo "  sudo usermod -aG input \"\$USER\"   # required for 3-finger touchpad swipe-up (Overview)"
