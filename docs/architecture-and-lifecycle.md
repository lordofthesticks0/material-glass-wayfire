# Architecture & Lifecycle

This document covers the complete boot-to-desktop lifecycle, Wayland session environment, Quickshell root orchestration & IPC handler, installation/symlinking script, build scripts, and external dependency inventory for `material-glass`.

Related docs:
- [INDEX.md](INDEX.md) — Master file map and task routing
- [config-and-state.md](config-and-state.md) — `wayfire.ini`, `hyprlock.conf`, JSON configs, runtime state
- [cli-tools.md](cli-tools.md) — `bin/wf-*` helpers
- [wayfire-decor-plugin.md](wayfire-decor-plugin.md) — Custom C++ Wayfire SSD plugin
- [liquid-glass-pipeline.md](liquid-glass-pipeline.md) — Shader compilation & rendering pipeline

---

## 1. Boot-to-Desktop Lifecycle

```text
GDM / Display Manager
  └─ /usr/share/wayland-sessions/material-glass.desktop
       └─ Exec=/usr/local/bin/material-glass-session
            ├─ Exports Wayland / toolkit / cursor / theme env vars
            ├─ Prepends $HOME/.local/bin to PATH
            ├─ dbus-update-activation-environment --systemd ...
            ├─ gnome-keyring-daemon --start --components=pkcs11,secrets
            └─ exec wayfire -c "$HOME/.config/wayfire.ini"
                 ├─ Loads plugins (including ~/.local/share/wayfire/plugins/libmaterial-glass-decor.so)
                 ├─ Configures output eDP-1 (1.25x scale), input, blur, animate, expo, scale, vswipe, vswitch, grid, command
                 └─ Runs [autostart] commands (autostart_wf_shell = false):
                      ├─ 00_env:        dbus-update-activation-environment (with QT_QPA_PLATFORMTHEME=gtk3) + unset GTK_THEME + start material-glass-session.target + restart xdg-desktop-portal-wlr/xdg-desktop-portal
                      ├─ 01_polkit:     /usr/libexec/lxqt-policykit-agent
                      ├─ 02_wallpaper:  /home/lordofthesticks/.local/bin/wf-wallpaper restore
                      ├─ 03_quickshell: env -u GTK_THEME QT_QPA_PLATFORMTHEME=gtk3 qs -c material-glass
                      ├─ 04_cliphist:   wl-paste --watch cliphist store
                      └─ 05_gestures:   /home/lordofthesticks/.local/bin/wf-touchpad-gestures
```

---

## 2. Session Entry & Launcher

### `session/material-glass.desktop`
Installed manually to `/usr/share/wayland-sessions/material-glass.desktop` (mode `0644`):

| Key | Value |
|---|---|
| `Name` | `Wayfire (Material Glass)` |
| `Comment` | `Material Glass — Wayfire compositor with Quickshell Liquid Glass UI` |
| `Exec` | `/usr/local/bin/material-glass-session` |
| `TryExec` | `wayfire` |
| `Type` | `Application` |
| `DesktopNames` | `Wayfire;wlroots` |

### `session/material-glass-session`
Installed manually to `/usr/local/bin/material-glass-session` (mode `0755`). Uses `#!/usr/bin/env bash` with `set -euo pipefail`.

**Exported Environment Variables:**

| Variable | Value | Purpose |
|---|---|---|
| `XDG_SESSION_TYPE` | `wayland` | Declares Wayland session type |
| `XDG_CURRENT_DESKTOP` | `Wayfire` | Desktop identity for portals/XDG apps |
| `XDG_SESSION_DESKTOP` | `Wayfire` | Display-manager desktop identifier |
| `GDK_BACKEND` | `wayland,x11,*` | Prefer Wayland for GTK, fall back to X11 |
| `QT_QPA_PLATFORM` | `wayland;xcb` | Prefer Wayland for Qt, fall back to XCB |
| `QT_QPA_PLATFORMTHEME` | `gtk3` | Qt 5/6 platform theming via `libqgtk3.so` (live `colorSchemeChanged` + live `QPalette` updates when `Material-Glass` / `Material-Glass-dark` and portal `color-scheme` toggle) |
| `QT_WAYLAND_DISABLE_WINDOWDECORATION` | `1` | Disable Qt client-side decorations (let compositor/app decide) |
| `SDL_VIDEODRIVER` | `wayland` | Native Wayland for SDL apps |
| `CLUTTER_BACKEND` | `wayland` | Native Wayland for Clutter apps |
| `MOZ_ENABLE_WAYLAND` | `1` | Native Wayland for Firefox/Mozilla |
| `ELECTRON_OZONE_PLATFORM_HINT` | `auto` | Electron Ozone auto-detection |
| `OZONE_PLATFORM` | `wayland` | Force Ozone Wayland backend |
| `_JAVA_AWT_WM_NONREPARENTING` | `1` | Fix Java AWT/Swing rendering under tiling/wlroots compositors |
| `XCURSOR_THEME` | `Bibata-Modern-Classic` | Matches `wayfire.ini` `[input].cursor_theme` |
| `XCURSOR_SIZE` | `24` | Matches `wayfire.ini` `[input].cursor_size` |
| `GTK_THEME` | *(unset)* | Explicitly unset so libadwaita/GTK 3/4 respect live `org.gnome.desktop.interface color-scheme` and `gtk-theme` portal settings (hardcoding `Adwaita:dark` broke dynamic light/dark mode) |
| `PATH` | `$HOME/.local/bin:$PATH` | Exposes `wf-*` symlinks |
| `SSH_AUTH_SOCK` | `${SSH_AUTH_SOCK:-}` (from keyring) | Preserves SSH agent socket if started by `gnome-keyring-daemon` |

**Startup hooks:**
1. If `dbus-update-activation-environment` is available, pushes `WAYLAND_DISPLAY`, `XDG_CURRENT_DESKTOP`, `XDG_SESSION_DESKTOP`, `XDG_SESSION_TYPE`, `GDK_BACKEND`, `QT_QPA_PLATFORM`, `QT_QPA_PLATFORMTHEME`, `QT_WAYLAND_DISABLE_WINDOWDECORATION`, `XCURSOR_THEME`, `XCURSOR_SIZE`, `ELECTRON_OZONE_PLATFORM_HINT` to systemd/D-Bus (ignoring errors with `|| true`). `GTK_THEME` is intentionally unset and omitted.
2. If `gnome-keyring-daemon` is available, runs `eval "$(gnome-keyring-daemon --start --components=pkcs11,secrets 2>/dev/null || true)"`.
3. Registers an `EXIT` trap to stop `graphical-session.target` and `material-glass-session.target` (`systemctl --user stop graphical-session.target material-glass-session.target 2>/dev/null || true`) so portal services tear down cleanly even on crash, then runs `wayfire -c "$HOME/.config/wayfire.ini"` (non-`exec`).

### Systemd User Target & Portal Config
`xdg-desktop-portal.service` requires `graphical-session.target` to be active; without it, libadwaita apps (like GNOME Files / Nautilus) cannot read `org.freedesktop.appearance color-scheme` and fall back to light mode, and portal file choosers fail.
- **`config/material-glass-session.target`** (symlinked to `~/.config/systemd/user/material-glass-session.target`): `BindsTo=graphical-session.target`, `Wants=graphical-session-pre.target`, `After=graphical-session-pre.target`. Started by `wayfire.ini` `[autostart] 00_env` and stopped on session exit.
- **`config/wayfire-portals.conf`** (symlinked to `~/.config/xdg-desktop-portal/wayfire-portals.conf`): `[preferred]` with `default=gtk`, `org.freedesktop.impl.portal.Screenshot=wlr`, `org.freedesktop.impl.portal.ScreenCast=wlr`, `org.freedesktop.impl.portal.Settings=gtk`.

> **Note:** `WAYFIRE_SOCKET` does not exist until Wayfire starts, so Wayfire's own `[autostart] 00_env` pushes `WAYFIRE_SOCKET` into systemd/D-Bus after compositor init.

---

## 3. Quickshell Root (`quickshell/shell.qml`)

Symlinked via `quickshell/` -> `~/.config/quickshell/material-glass`. Launched by `qs -c material-glass`.

- Top pragma: `//@ pragma UseQApplication` (enables Qt Widgets/QApplication features needed by Quickshell integrations).
- Root object: `ShellRoot { id: root }`.
- Imports: `QtQuick`, `Quickshell`, `Quickshell.Io`, `Quickshell.Wayland`, `./services`, `./modules`.

### Per-Monitor Mounting
Uses `Variants { model: Quickshell.screens }` with a `Scope { required property ShellScreen modelData }` instantiating 5 `PanelWindow` modules per screen:
1. `WallpaperLayer { targetScreen: modelData }` (`WlrLayer.Background`, always mapped, empty input mask; smooth dual-slot crossfade)
2. `TopBar { targetScreen: modelData }` (`WlrLayer.Top`, exclusive zone `34px`)
3. `Dock { targetScreen: modelData }` (`WlrLayer.Top`, exclusive zone `0` when auto-hide or `64px` when pinned open)
4. `DesktopWidgets { targetScreen: modelData }` (`WlrLayer.Bottom`, always mapped)
5. `OverlayHost { targetScreen: modelData }` (`WlrLayer.Overlay`, always mapped; hosts all 9 modal popovers + `NotificationToasts` + `OsdOverlay`)

### Quickshell `IpcHandler` (`target: "shell"`)
Invoked externally via:
```bash
qs -c material-glass ipc call shell <method> [args...]
```

| Method | Signature | Behavior | Triggered By |
|---|---|---|---|
| `toggleSpotlight` | `toggleSpotlight(): void` | `ShellState.togglePopover("spotlight")` | `Super+R` |
| `toggleClipboard` | `toggleClipboard(): void` | `ShellState.togglePopover("clipboard")` | `Super+V` |
| `toggleControlCenter` | `toggleControlCenter(): void` | `ShellState.togglePopover("control")` | `Super` / `Super+C` |
| `toggleCalendar` | `toggleCalendar(): void` | `ShellState.togglePopover("calendar")` | `Super+N`, bar clock |
| `toggleNotifications` | `toggleNotifications(): void` | `ShellState.togglePopover("notifications")` | Manual IPC / desktop bell button |
| `toggleSystemMenu` | `toggleSystemMenu(): void` | `ShellState.togglePopover("system")` | Manual IPC only (GUI trigger is top-bar logo) |
| `toggleWeather` | `toggleWeather(): void` | `ShellState.togglePopover("weather")` | Manual IPC only (GUI trigger is top-bar weather pill) |
| `toggleSettings` | `toggleSettings(): void` | `ShellState.togglePopover("settings")` | Manual IPC only (GUI trigger is desktop gear button) |
| `toggleDisplays` | `toggleDisplays(): void` | `ShellState.togglePopover("displays")` | `Super+P`, Control Center Display pill |
| `toggleWidgets` | `toggleWidgets(): void` | `ShellState.widgetsVisible = !ShellState.widgetsVisible` | `Super+W` |
| `showVolumeOsd` | `showVolumeOsd(): void` | `ShellState.showOsd(SystemService.volumeIcon(), "Volume", SystemService.volume, SystemService.muted)` | `KEY_VOLUMEUP`, `KEY_VOLUMEDOWN`, `KEY_MUTE` |
| `showMicOsd` | `showMicOsd(): void` | Calls `SystemService.refreshMicForOsd()` (`wpctl get-volume @DEFAULT_AUDIO_SOURCE@`) and displays compact mic on/off OSD via `onMicOsdReady` | `KEY_MICMUTE`, `KEY_F20` (`Fn+F4`) |
| `toggleMicMute` | `toggleMicMute(): void` | Calls `SystemService.toggleMicMute()` and restarts `micOsdDelay` (`50ms`) to show the mic OSD | Manual IPC |
| `showBrightnessOsd` | `showBrightnessOsd(): void` | Calls `SystemService.refreshBrightness()` and restarts `brightOsdDelay` | `KEY_BRIGHTNESSUP`, `KEY_BRIGHTNESSDOWN` |
| `showKbdBrightnessOsd` | `showKbdBrightnessOsd(): void` | Calls `SystemService.refreshKbdBrightness(true)` (EC `Fn+Space` changes also auto-trigger via `SystemService.kbdBacklightEvent`) | `KEY_KBDILLUMUP`, `KEY_KBDILLUMDOWN`, `KEY_KBDILLUMTOGGLE` |
| `setWallpaper` | `setWallpaper(path: string): void` | `ShellState.setWallpaper(path)` | Manual IPC |
| `setWallpaperForMode` | `setWallpaperForMode(mode: string, path: string): void` | `ShellState.setWallpaper(path, mode)` | `bin/wf-wallpaper` / manual IPC |
| `toggleThemeMode` | `toggleThemeMode(): void` | `Theme.toggleMode()` | Manual IPC / Control Center / Settings |
| `setThemeMode` | `setThemeMode(mode: string): void` | `Theme.setMode(mode)` | Manual IPC |
| `openScreenSharePicker` | `openScreenSharePicker(payloadJson: string): void` | `ShellState.openScreenSharePicker(payloadJson)` | `bin/wf-screencast-picker` (`xdg-desktop-portal-wlr`) |
| `closeScreenSharePicker` | `closeScreenSharePicker(requestId: string): void` | `ShellState.cancelScreenShare(requestId)` | `bin/wf-screencast-picker` cleanup |
| `lock` | `lock(): void` | `LockState.lock(false)` (locks immediately without idle grace) | `Super+L` (`wayfire.ini`), manual IPC |

**Internal timers & `SystemService` OSD connections:**
- `brightOsdDelay` (`80ms`): gives `brightnessctl -m` async read time to finish after `brightnessctl set`, then maps `> 0.6` -> `"brightness_high"`, `> 0.3` -> `"brightness_medium"`, else `"brightness_low"` and calls `ShellState.showOsd(ic, "Brightness", SystemService.brightness, false)`.
- `micOsdDelay` (`50ms`): refreshes default audio source state via `SystemService.refreshMicForOsd()` after `toggleMicMute()`.
- `Connections { target: SystemService }`: `onKbdBacklightEvent(level, maxLevel)` shows the keyboard backlight meter OSD (`"Off"` or `"XX%"`), and `onMicOsdReady(muted, volume)` shows the compact microphone toggle OSD (`"Microphone Off"` / `"Microphone On"`).
- `LockScreen {}`: native `WlSessionLock` (`quickshell/modules/LockScreen.qml`) paired with `LockState` (`quickshell/services/LockState.qml`) for PAM auth (`/etc/pam.d/hyprlock`), blurred wallpaper + Liquid Glass shader cards, circular M3 CAVA music visualizer (`CircularAudioVisualizer.qml`), and lock-scoped Antigravity status (shows active agents and persists completions that finish while locked until unlock; hides agents that finished prior to locking).
- `IdleMonitor { id: idleLockMonitor }`: subscribes to Wayfire's `ext-idle-notify-v1` protocol (`timeout: ShellConfig.idleLockTimeout`, `enabled: ShellConfig.idleAutoLockEnabled && ShellConfig.idleLockTimeout > 0`, `respectInhibitors: ShellConfig.idleRespectInhibitors`) and invokes `LockState.lock(true)` (with `ShellConfig.idleLockGraceSec` grace window) when `isIdle` becomes `true`.

---

## 4. Installation Script (`install.sh`)

Uses `#!/usr/bin/env bash` with `set -euo pipefail`. Resolves `REPO_DIR` from `${BASH_SOURCE[0]}`.

### `link_item(src, dst)` behavior
1. `mkdir -p "$(dirname "$dst")"`
2. If `$dst` is already a symlink (`-L`), removes it with `rm -f "$dst"`.
3. Else if `$dst` exists (`-e`), backs it up to `${dst}.bak.$(date +%Y%m%d%H%M%S)` via `mv`.
4. Creates symlink: `ln -s "$src" "$dst"`.

### Execution steps
1. **Shader build (conditional):** If `qsb-qt6` or `qsb` is in `PATH`, runs `"$REPO_DIR/scripts/build-shaders.sh"`.
2. **Wayfire decoration plugin build (conditional):** If `g++` is in `PATH`, runs `"$REPO_DIR/scripts/build-decor.sh"`.
3. **Config symlinks:**

| Repository Source | Destination Symlink |
|---|---|
| `config/wayfire.ini` | `~/.config/wayfire.ini` |
| `config/hyprlock.conf` | `~/.config/hypr/hyprlock.conf` |
| `config/liquid-glass.json` | `~/.config/material-glass/liquid-glass.json` |
| `config/shell.json` | `~/.config/material-glass/shell.json` |
| `config/material-glass-session.target` | `~/.config/systemd/user/material-glass-session.target` |
| `config/wayfire-portals.conf` | `~/.config/xdg-desktop-portal/wayfire-portals.conf` |
| `config/xdg-desktop-portal-wlr.conf` | `~/.config/xdg-desktop-portal-wlr/config` |
| `quickshell/` | `~/.config/quickshell/material-glass` |

Runs `systemctl --user daemon-reload || true` after symlinking when `systemctl` is available, and when `flatpak` is available runs `flatpak override --user --filesystem=xdg-data/themes:ro --filesystem=xdg-config/gtk-3.0:ro --filesystem=xdg-config/gtk-4.0:ro || true` so Flatpak apps (such as Zen Browser) can read dynamic Material Glass GTK 3/4 themes.
| `bin/wf-ipc` | `~/.local/bin/wf-ipc` (also `chmod +x`) |
| `bin/wf-screenshot` | `~/.local/bin/wf-screenshot` (also `chmod +x`) |
| `bin/wf-wallpaper` | `~/.local/bin/wf-wallpaper` (also `chmod +x`) |
| `bin/wf-touchpad-gestures` | `~/.local/bin/wf-touchpad-gestures` (also `chmod +x`) |
| `bin/wf-theme` | `~/.local/bin/wf-theme` (also `chmod +x`) |
| `bin/wf-screencast-picker` | `~/.local/bin/wf-screencast-picker` (also `chmod +x`) |

4. **Printed optional sudo steps (not run automatically):**
   - `sudo install -Dm755 "$REPO_DIR/session/material-glass-session" /usr/local/bin/material-glass-session`
   - `sudo install -Dm644 "$REPO_DIR/session/material-glass.desktop" /usr/share/wayland-sessions/material-glass.desktop`
   - `sudo usermod -aG input "$USER"` (required for `wf-touchpad-gestures` 3-finger swipe-up Overview).

---

## 5. Build Scripts

### `scripts/build-shaders.sh`
- Resolves `QSB="${QSB:-$(command -v qsb-qt6 || command -v qsb || true)}"`. Fails with exit code 1 if missing.
- Compiles:
  ```bash
  "$QSB" --qt6 \
      -o "$REPO_DIR/quickshell/shaders/liquid_glass.frag.qsb" \
      "$REPO_DIR/quickshell/shaders/liquid_glass.frag"
  ```
- Output artifact `quickshell/shaders/liquid_glass.frag.qsb` **is tracked in git** so Quickshell works without `qsb-qt6` installed.

### `scripts/build-decor.sh`
- Output directory: `OUT_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/wayfire/plugins"`
- Output binary: `OUT_SO="$OUT_DIR/libmaterial-glass-decor.so"` (not tracked in git; see `.gitignore`).
- **Header resolution:**
  1. Checks `pkg-config --exists wayfire wf-config wlroots-0.19` and `[ -f /usr/include/glm/glm.hpp ]`. If present, uses `pkg-config --cflags wayfire wf-config wlroots-0.19`.
  2. Otherwise, checks `decor/.deps/usr/include/` for `wayfire/plugin.hpp`, `wayfire/config/file.hpp`, and `glm/glm.hpp`. If missing, downloads Fedora RPMs via `dnf5 download wayfire-devel.x86_64 wf-config-devel.x86_64 wlroots0.19-devel.x86_64 glm-devel.noarch` into `decor/.deps/rpms/`, extracts with `rpm2cpio ... | cpio -id --quiet`, and deletes `decor/.deps/rpms/`.
- **System dependencies via `pkg-config`:**
  - `--cflags`: `cairo pango pangocairo pixman-1 wayland-server libdrm`
  - `--libs`: `cairo pango pangocairo pixman-1 wayland-server`
- **Compiler invocation:**
  ```bash
  g++ -std=c++17 -O2 -fPIC -shared -fvisibility=hidden -fvisibility-inlines-hidden -Wl,-Bsymbolic \
      -DWLR_USE_UNSTABLE -DWAYFIRE_PLUGIN \
      "${EXTRA_INC[@]}" "${SYS_CFLAGS[@]}" \
      decor/decoration.cpp decor/deco-subsurface.cpp decor/deco-layout.cpp \
      decor/deco-button.cpp decor/deco-theme.cpp \
      "${SYS_LIBS[@]}" \
      -o "$OUT_SO.tmp"
  mv -f "$OUT_SO.tmp" "$OUT_SO"   # atomic replacement
  ```

### `scripts/build-qs-shim.sh`
- Compiles `shim/qs-wloutput-fix.c` via `gcc -shared -fPIC -O2 -Wall -Wextra -ldl` into `~/.local/share/material-glass/libqs-wloutput-fix.so` (atomic `mv -f`).
- Preloaded on `qs` in `config/wayfire.ini` (`03_quickshell`) to work around the Quickshell + Qt 6.11.3 Wayland reload `SIGSEGV` where `WlrScreencopyContext::OutputTransformQuery` shares `QtWayland::wl_output::m_wl_output_listener` with `QWaylandScreen`, causing `QWaylandScreen::fromWlOutput()` to mis-cast `OutputTransformQuery* - 0x10` into a bogus `QWaylandScreen*` on `wl_surface.enter`. Chained behind Quickshell's own `safederef` `wl_proxy_get_listener` hook via `RTLD_NEXT`, activates only for `/proc/self/exe` == `quickshell`, and returns `NULL` when `user_data`'s vtable does not reside in `libQt6WaylandClient.so`.

---

## 6. `.gitignore`

Ignored paths/patterns:
- `*.bak*`, `*.log`, `*.swp`, `*.tmp`, `*~`, `.DS_Store`
- `__pycache__/`, `*.pyc`
- `decor/.deps/`, `build/`, `*.so`, `*.o`
- `config/liquid-glass.json`, `config/shell.json` (seeded from / falling back to `*.json.example`)
- `.cache/`, `compile_commands.json`
- `message-board/`

---

## 7. Complete Dependency Inventory

### Build-time
| Tool / Package | Used By | Notes |
|---|---|---|
| `qsb-qt6` or `qsb` (`qt6-qtshadertools`) | `scripts/build-shaders.sh`, `install.sh` | Optional if using committed `.qsb` |
| `g++` (C++17) | `scripts/build-decor.sh`, `install.sh` | Required to compile `libmaterial-glass-decor.so` |
| `pkg-config` | `scripts/build-decor.sh` | Queries system headers & libs |
| `cairo`, `pango`, `pangocairo`, `pixman-1`, `wayland-server`, `libdrm` dev headers | `scripts/build-decor.sh` | Always needed via `pkg-config` |
| `wayfire-devel`, `wf-config-devel`, `wlroots0.19-devel`, `glm-devel` | `scripts/build-decor.sh` | System packages OR auto-fetched via `dnf5` + `rpm2cpio` + `cpio` |

### Runtime — Core Compositor & Shell
| Binary / Service | Used By |
|---|---|
| `wayfire` (with `ipc`, `ipc-rules`, `blur`, `animate`, `expo`, `scale`, `vswipe`, `vswitch`, `grid`, `wobbly`, etc.) | `session/material-glass-session`, `config/wayfire.ini` |
| `qs` (Quickshell, Qt 6.x) with modules `Quickshell.Io`, `Quickshell.Wayland`, `Quickshell.Widgets`, `Quickshell.Bluetooth`, `Quickshell.Networking`, `Quickshell.Services.Pipewire`, `Quickshell.Services.UPower`, `Quickshell.Services.Mpris`, `Quickshell.Services.Notifications`, `Quickshell.Services.SystemTray`, `QtQuick.Effects`, `QtQuick.Controls`, `QtQuick.Layouts`, `QtQuick.Shapes` | `config/wayfire.ini`, `quickshell/**` |
| `python3` (stdlib only: `glob`, `json`, `os`, `socket`, `struct`, `sys`, `pty`, `re`, `shutil`, `subprocess`, `time`, `platform`, `urllib.request`) | `bin/wf-ipc`, `bin/wf-touchpad-gestures`, `ShellState.qml`, `SystemService.qml` |
| `dbus-update-activation-environment` | `session/material-glass-session`, `config/wayfire.ini` |
| `gnome-keyring-daemon` | `session/material-glass-session` (optional) |
| `/usr/libexec/lxqt-policykit-agent` | `config/wayfire.ini` `[autostart]` |
| `swaybg` | `bin/wf-wallpaper` |
| `libinput` (`libinput debug-events`) + `input` group membership | `bin/wf-touchpad-gestures` |
| `wl-paste`, `wl-copy`, `cliphist` | `config/wayfire.ini`, `bin/wf-screenshot`, `SpotlightOverlay.qml`, `ClipboardPopover.qml` |
| `slurp`, `grim`, `notify-send` | `bin/wf-screenshot` |
| `wpctl` (PipeWire/WirePlumber) | `config/wayfire.ini`, `SystemService.qml` (fallback) |
| `brightnessctl` | `config/wayfire.ini`, `SystemService.qml` |
| `playerctl` | `config/wayfire.ini` |
| `nmcli` (NetworkManager) | `SystemService.qml` |
| `bluetoothctl` (BlueZ) | `SystemService.qml` (fallback) |
| `hyprlock` | `config/wayfire.ini`, `ControlCenter.qml` |
| `systemctl` (`suspend`, `reboot`, `poweroff`), `wayland-logout` | `ControlCenter.qml` |
| `kitty`, `nautilus`, `gtk-launch`, `gnome-control-center`, `wcm` | `config/wayfire.ini`, `ShellState.qml`, `Dock.qml`, `SpotlightOverlay.qml`, `ControlCenter.qml`, `SystemMenuPopover.qml` |
| `agy` (`agy usage --json`, optional; resolved from `PATH` or `~/.local/bin/agy`) | `SystemService.qml` |
| `cava` (optional; real-time PipeWire/PulseAudio spectrum visualizer) | `SystemService.qml` |
| `matugen` (Material 3 palette CLI; resolved from `PATH`, `~/.cargo/bin/matugen`, or `~/.local/bin/matugen`; fallback: Python `materialyoucolor` + `PIL`) | `bin/wf-theme` |
| `gsettings` (optional; live GNOME/libadwaita `accent-color` sync) | `bin/wf-theme` |

### Runtime — Assets & Fonts
| Asset / Font | Path / Name | Referenced By |
|---|---|---|
| Sans font | `Adwaita Sans` | `Theme.qml`, `config/wayfire.ini`, `config/hyprlock.conf` |
| Monospace font | `JetBrainsMono Nerd Font` | `Theme.qml` |
| Icon font | `Material Symbols Rounded` | `Theme.qml`, `MaterialIcon.qml` |
| Cursor theme | `Bibata-Modern-Classic` (size `24`) | `session/material-glass-session`, `config/wayfire.ini` |
| Default wallpaper | `~/Pictures/Wallpapers/unika.png` (fallback: scan `~/Pictures/Wallpapers`, `/usr/share/backgrounds/gnome`) | `bin/wf-wallpaper`, `ShellState.qml` (also scans `~/.local/share/backgrounds`) |
| Weather API | `https://wttr.in/?format=j1` (optional, graceful offline fallback) | `SystemService.qml` |
