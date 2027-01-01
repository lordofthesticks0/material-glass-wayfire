# CLI Helper Tools (`bin/`)

All 5 scripts are symlinked into `~/.local/bin/` by `install.sh` and marked executable.

Related docs:
- [INDEX.md](INDEX.md) — Master file map
- [architecture-and-lifecycle.md](architecture-and-lifecycle.md) — Autostart & symlinks
- [quickshell-services.md](quickshell-services.md) — `WayfireService` & `ShellState` callers
- [config-and-state.md](config-and-state.md) — Keybinds & runtime state

---

## 1. `bin/wf-ipc`

- **Language:** Python 3 (`#!/usr/bin/env python3`), zero external dependencies (stdlib only: `glob`, `json`, `os`, `select`, `socket`, `struct`, `sys`, `time`).
- **Purpose:** Lightweight Wayfire UNIX socket IPC client for Quickshell and `wf-touchpad-gestures`.
- **Symlink:** `~/.local/bin/wf-ipc`

### Socket Discovery (`find_socket()`)
1. `os.environ.get("WAYFIRE_SOCKET")` if set and exists on disk.
2. Last sorted match of `$XDG_RUNTIME_DIR/wayfire-wayland-*.socket` (default `XDG_RUNTIME_DIR` = `/tmp`).
3. Last sorted match of `/tmp/wayfire-wayland-*.socket`.
4. Returns `None` if no socket is found.

### Wire Protocol (`WayfireClient`)
- `AF_UNIX`, `SOCK_STREAM`, default timeout `3.0s` (`None` for the `watch` event socket).
- **Request framing:** `struct.pack("<I", len(raw)) + raw` where `raw` is UTF-8 JSON `{"method": method}` (with `"data": data` if `data is not None`).
- **Response framing:** Read exact 4-byte little-endian `uint32` length header, then exact `length` bytes of UTF-8 JSON body.

### Subcommands

| Command | Wayfire IPC Method & Payload | Stdout | Exit Codes |
|---|---|---|---|
| `wf-ipc state` | `window-rules/get-focused-output` + `window-rules/list-views` | Single JSON state snapshot (see schema below) | `0` (also `0` with `connected: false` if no socket), `1` on exception |
| `wf-ipc watch` | Prints initial `state`, then opens a 2nd socket subscribing to `window-rules/events/watch` for: `wset-workspace-changed`, `view-focused`, `view-mapped`, `view-unmapped`, `view-title-changed`, `view-minimized`. Multiplexes `ev.sock` and `sys.stdin` (when non-TTY) via `select.select`: accepts newline-delimited commands (`ws`, `vwidth`, `expo`, `overview`, `overview-open`, `overview-close`, `overview-status`, `scale`, `scale-all`, `focus`, `close`, `set-opt`, `state`) directly over the already-open query socket (`dispatch_command`), coalesces rapid compositor event bursts over `18ms` (capped at `45ms`), and deduplicates identical JSON snapshots before flushing. | Streaming newline-delimited JSON snapshots (flushed immediately) | `0` when stream closes or no socket, `1` on exception |
| `wf-ipc ws <x> [y=0]` | Queries focused output ID, then `vswitch/set-workspace` `{"x": x, "y": y, "output-id": out_id}` | Raw Wayfire JSON reply | `0`, `1` on missing socket/error |
| `wf-ipc vwidth <n>` | Clamps `n` to `1..12`, calls `wayfire/set-config-options` `{"core/vwidth": str(n)}` | Updated JSON state snapshot (flushed) | `0`, `1` |
| `wf-ipc expo` | `expo/toggle` `{}` | Raw Wayfire JSON reply | `0`, `1` |
| `wf-ipc overview` | `mg-overview/toggle` `{}` (falls back to `scale/toggle_all` if plugin unavailable) | Raw Wayfire JSON reply | `0`, `1` |
| `wf-ipc overview-open` / `overview-close` / `overview-status` | `mg-overview/{open,close,status}` `{}` | Raw Wayfire JSON reply | `0`, `1` |
| `wf-ipc scale` | `scale/toggle` `{}` | Raw Wayfire JSON reply | `0`, `1` |
| `wf-ipc scale-all` | `scale/toggle_all` `{}` | Raw Wayfire JSON reply | `0`, `1` |
| `wf-ipc focus <id>` | `window-rules/focus-view` `{"id": int(id)}` | Raw Wayfire JSON reply | `0`, `1` |
| `wf-ipc close <id>` | `window-rules/close-view` `{"id": int(id)}` | Raw Wayfire JSON reply | `0`, `1` |
| `wf-ipc set-opt <opt> <val>` | `wayfire/set-config-options` `{opt: val}` | Raw Wayfire JSON reply | `0`, `1` |

Missing/unknown command prints usage to stderr and exits `2`. Errors print `{"connected": false, "error": "<msg>"}` to stdout and exit `1`.

### Output Schema (`query_state`)
```json
{
  "connected": true,
  "outputId": 1,
  "x": 0,
  "y": 0,
  "width": 2,
  "height": 1,
  "workspaces": [
    { "x": 0, "y": 0, "index": 1, "active": true, "count": 2 },
    { "x": 1, "y": 0, "index": 2, "active": false, "count": 0 }
  ],
  "focused": {
    "id": 42,
    "app_id": "kitty",
    "title": "~",
    "activated": true,
    "minimized": false,
    "ws_x": 0,
    "ws_y": 0
  },
  "views": [ ... ]
}
```
- **Filtering:** Only includes views with `type == "toplevel"`, `mapped == True`, and (if `output-id` is set) matching focused `outputId`.
- **Workspace assignment:** Computes view center `(x + width/2, y + height/2)`, divides by output geometry (`width`, `height`, falling back to `1920x1080`), adds `(cur_x, cur_y)`, clamps to `[0..grid_width-1, 0..grid_height-1]`.
- **Offline fallback** (for `state`/`watch` when socket missing): `connected: false`, `outputId: 1`, `x: 0, y: 0, width: 2, height: 1`, 2 empty workspaces, `focused: null`, `views: []`.
- **Default `grid_width`:** If missing from Wayfire response, `query_state` defaults `grid_width` to `4` (and `grid_height` to `1`).

### Callers
- `WayfireService.qml`: bidirectional `watch` (plus fallback standalone `ws`, `vwidth`, `expo`, `scale`, `scale-all`, `focus`, `close`).

---

## 2. `bin/wf-wallpaper`

- **Language:** Bash (`#!/usr/bin/env bash`, `set -euo pipefail`).
- **Dependencies:** `swaybg`, `pgrep`, `find`, `python3` (for reading `shell.json` mode/schedule).
- **State files (`~/.local/state/material-glass/`):**
  - `wallpaper-dark` — dark mode wallpaper path (migrates from legacy `wallpaper` if missing; fallback `~/Pictures/Wallpapers/unika.png`, else first image found).
  - `wallpaper-light` — light mode wallpaper path (fallback `~/Pictures/Wallpapers/strivemay.png`, else 2nd sorted image in `~/Pictures/Wallpapers`, else dark default).
  - `wallpaper` — always mirrors the active mode's wallpaper path for backwards compatibility.
- **Symlink:** `~/.local/bin/wf-wallpaper`.

### Mode Resolution (`active_mode_from_config`)
Parses `~/.config/material-glass/shell.json` (stripping `//`/`/* */` comments). If `theme.autoSchedule.enabled` is `true`, evaluates local time against `lightStart` (default `07:00`) and `darkStart` (default `19:00`), supporting both daytime (`lightStart < darkStart`) and overnight (`lightStart > darkStart`) ranges. Otherwise uses `theme.mode` (default `"dark"`).

### Usage & Subcommands
| Invocation | Behavior | Exit Code |
|---|---|---|
| `wf-wallpaper restore [dark\|light]` (or no args) | Resolves mode (or explicit arg) and its wallpaper file, writes `wallpaper-<mode>` & `wallpaper`. Uses `qs -c material-glass ipc call shell setWallpaperForMode <mode> <path>` if `qs` is already running, else swaps `swaybg` (boot fallback before Quickshell paints `WallpaperLayer`, which then stops `swaybg` after first paint). | `0` (silent no-op if no valid image found) |
| `wf-wallpaper current [dark\|light]` | Prints resolved path for requested (or active) mode without touching `swaybg`. | `0` |
| `wf-wallpaper set [--mode dark\|light] [--state-only] <path>` | Validates `[ -f "$WP" ]`, writes `wallpaper-<mode>` (and `wallpaper` if mode matches active mode). Unless `--state-only`, triggers `qs -c material-glass ipc call shell setWallpaperForMode <mode> <path>` for smooth crossfade if `qs` is running, else falls back to `swaybg`. | `0` / `1` |
| `wf-wallpaper <path>` | Backwards-compatible shorthand for setting the active mode's wallpaper (uses Quickshell IPC crossfade when `qs` is running, else `swaybg`). | `0` / `1` |

### Smooth `swaybg` Swap (boot / non-Quickshell fallback)
1. Saves existing PIDs via `pgrep -x swaybg`.
2. Launches `swaybg -i "$WP" -m fill >/dev/null 2>&1 &` and `disown`.
3. Sleeps `0.25s` so the new frame is mapped before killing old PIDs (prevents black flash).

### Callers
- `config/wayfire.ini` `[autostart] 02_wallpaper`: `wf-wallpaper restore`.
- `ShellState.qml`: `wf-wallpaper current dark|light` (startup fallback) and `wf-wallpaper set --mode <mode> --state-only <path>` (wallpaper picker / IPC).

---

## 3. `bin/wf-screenshot`

- **Language:** Bash (`#!/usr/bin/env bash`, `set -euo pipefail`).
- **Dependencies:** `slurp`, `grim`, `wl-copy`, `notify-send`.
- **Output directory:** `~/Pictures/Screenshots/` (auto-created).
- **Filename format:** `Screenshot_YYYY-MM-DD_HH-MM-SS.png`.
- **Symlink:** `~/.local/bin/wf-screenshot`.

### Usage
| Mode | Behavior |
|---|---|
| `wf-screenshot area` (default) | Runs `slurp -b 0b0d1488 -c 78b4ffdd -w 2`. Exits `0` silently if cancelled. Sleeps `0.05`s so Wayfire unmaps `slurp`'s overlay cleanly, then captures region via `grim -g "$GEOM" "$FILE"`. |
| `wf-screenshot full` (or any arg != `area`) | Captures full output via `grim "$FILE"`. |

After capture:
1. Copies PNG to clipboard via `wl-copy < "$FILE"`.
2. Sends notification: `notify-send -a "Screenshot" -i "$FILE" "Screenshot Captured" "Saved to ~/Pictures/Screenshots and copied to clipboard."`.

### Callers
- `config/wayfire.ini` `[command]`: `Print` / `Super+Shift+S` / `Super+Shift+4` (`area`); `Super+Print` / `Shift+Print` / `Super+Shift+3` (`full`).
- `SpotlightOverlay.qml`, `ControlCenter.qml`, `DesktopWidgets.qml` (`area`).

---

## 4. `bin/wf-touchpad-gestures`

- **Language:** Python 3 (`#!/usr/bin/env python3`), stdlib only (`glob`, `json`, `os`, `pty`, `re`, `shutil`, `socket`, `struct`, `subprocess`, `sys`, `time`).
- **Dependencies:** `libinput` (`libinput debug-events`), Wayfire UNIX IPC socket (`WAYFIRE_SOCKET` / `$XDG_RUNTIME_DIR/wayfire-wayland-*.socket`).
- **Permission requirement:** Read access to `/dev/input/event*` — user must belong to the `input` group (`sudo usermod -aG input "$USER"`, then re-login).
- **Symlink:** `~/.local/bin/wf-touchpad-gestures`.

### Constants & Parser
| Constant | Value | Meaning |
|---|---|---|
| `SWIPE_DY_THRESHOLD` | `18.0` | Minimum upward vertical delta (`acc_y <= -18.0`) |
| `VERTICAL_RATIO` | `1.35` | Requires `abs(acc_y) > abs(acc_x) * 1.35` (avoids horizontal workspace swipes) |
| `COOLDOWN_SEC` | `0.45` | Minimum monotonic seconds between triggers |
| `UPDATE_RE` | `r"\b(\d+)\s+(-?[\d.]+)\s*/\s*(-?[\d.]+)\s*\("` | Parses `<fingers> <dx>/<dy> (` from `GESTURE_SWIPE_UPDATE` regardless of timestamp format |

### Why a PTY Is Used
Spawns `libinput debug-events` attached to a `pty.openpty()` slave FD so `libinput` outputs line-buffered lines immediately instead of 4KB block-buffering into a pipe.

### Gesture State Machine
- `GESTURE_SWIPE_BEGIN`: resets `acc_x = 0`, `acc_y = 0`, `last_fingers = 0`, `fired = False`.
- `GESTURE_SWIPE_UPDATE`: ignores if regex fails, `fingers != 3`, or `fired == True`. Accumulates `dx`, `dy`. When `acc_y <= -18.0`, `abs(acc_y) > abs(acc_x) * 1.35`, and cooldown elapsed -> sets `fired = True`, updates `last_fire`, sends a pre-encoded `mg-overview/toggle` frame directly over the cached Wayfire `AF_UNIX` socket in-process (zero subprocess forks; falls back to `scale/toggle_all` if the plugin returns an error; re-discovers socket on error), logs trigger to stdout.
- `GESTURE_SWIPE_END`: logs non-trigger summary if `last_fingers == 3 and not fired`, then resets state.
- Exits `1` if `libinput` is missing; otherwise terminates child on `KeyboardInterrupt`/`OSError` and returns `proc.wait()`.

### Callers
- `config/wayfire.ini` `[autostart] 05_gestures`.

---

## 5. `bin/wf-theme`

- **Language:** Python 3 (`#!/usr/bin/env python3`), stdlib (`argparse`, `colorsys`, `glob`, `hashlib`, `json`, `os`, `shutil`, `socket`, `struct`, `subprocess`, `sys`, `urllib.parse`, `urllib.request`) + `matugen` CLI (fallback: `materialyoucolor` + `PIL`).
- **Purpose:** Material 3 dynamic color scheme generator and system-wide applier (driven by playing album art when audio is playing, or the active wallpaper otherwise).
- **Symlink:** `~/.local/bin/wf-theme`
- **State & Cache:**
  - `~/.local/state/material-glass/theme.json` — last applied palette JSON (atomic write).
  - `~/.cache/material-glass/art/` — cached remote `http(s)://` album art downloads (SHA-256 keyed, pruned to newest 32 files).
  - `~/.cache/material-glass/palettes/` — cached extracted dual-mode (`dark` + `light`) Material 3 palettes keyed by `v2:<image_identity>:<scheme_type>` (pruned to newest 64 files).

### Subcommands & Flags
| Command | Behavior | Stdout | Exit Codes |
|---|---|---|---|
| `wf-theme apply <target> [--source album\|wallpaper] [--type <scheme>] [--mode dark\|light] [--no-system]` | Resolves `<target>` (local path, `file://` URI, or `http(s)://` URL), extracts both `dark` and `light` 34-token Material 3 palettes in one `matugen image <path> -m <mode> -t <type> --source-color-index 0 --dry-run -j hex` call (or single-quantization `materialyoucolor` fallback), resolves the opposite mode's palette from `~/.local/state/material-glass/wallpaper-<other_mode>` when `--source wallpaper` and configured, computes closest GNOME accent enum, and unless `--no-system` is passed, applies system-wide. | Compact JSON `{ ok, backend, source, image, schemeType, mode, gnomeAccent, colors, palettes: { dark, light } }` | `0` on success, `1` on error (`{"ok": false, "error": "..."}`) |
| `wf-theme current` | Prints `~/.local/state/material-glass/theme.json` if present, else `{"ok": false}`. | JSON | `0` |

Missing/unknown subcommand prints usage to stderr and exits `2`.

### Valid `--type` Schemes
`scheme-content`, `scheme-expressive`, `scheme-fidelity`, `scheme-fruit-salad`, `scheme-monochrome`, `scheme-neutral`, `scheme-rainbow`, `scheme-tonal-spot` (default), `scheme-vibrant`, `scheme-smart`.

### System-Wide Application Targets (when `--no-system` is omitted)
1. **State:** Atomically writes `~/.local/state/material-glass/theme.json`.
2. **GTK 4 / libadwaita CSS (live light/dark switching):** Writes light Material 3 `@define-color` rules at top level and dark Material 3 `@define-color` rules inside `@media (prefers-color-scheme: dark) { ... }` into `~/.config/gtk-4.0/colors.css`, and ensures `@import 'colors.css';` is present in `~/.config/gtk-4.0/gtk.css` without clobbering existing user CSS. Because GTK 4.22 / libadwaita 1.9 re-evaluates `@media (prefers-color-scheme: dark)` live on `xdg-desktop-portal` `SettingChanged`, already-running GTK 4 / libadwaita apps switch immediately without restart.
3. **GTK 3 switchable user themes:** Generates two complete GTK 3 themes under `~/.local/share/themes/Material-Glass/` (importing `resource:///org/gtk/libgtk/theme/Adwaita/gtk.css` + Material 3 light tokens and `.background`/`headerbar`/`.view` rules) and `~/.local/share/themes/Material-Glass-dark/` (importing `Adwaita/gtk-dark.css` + Material 3 dark tokens), and replaces `~/.config/gtk-3.0/colors.css` with a benign comment stub so user-priority CSS never blocks live `gtk-theme` swaps in running GTK 3 or Qt (`QT_QPA_PLATFORMTHEME=gtk3`) apps.
4. **GTK 3 & GTK 4 `settings.ini`:** Uses `configparser.RawConfigParser` (case-preserving, keeping existing user keys) to strip `gtk-application-prefer-dark-theme` from both files (which otherwise locks running GTK 3 apps in dark mode and triggers libadwaita's unsupported warning / blocks plain GTK 4 portal switching). Sets `gtk-theme-name` (`Material-Glass` light / `Material-Glass-dark` dark) in `~/.config/gtk-3.0/settings.ini`, and strips `gtk-theme-name` from `~/.config/gtk-4.0/settings.ini` (removing the file if now empty).
5. **GNOME / libadwaita / GTK 3 / Qt (`gsettings`):** Updates `org.gnome.desktop.interface` keys only when changed: `accent-color` (mapped from `primary` HSL hue/sat), `color-scheme` (`prefer-light`/`prefer-dark`, forwarded live over `xdg-desktop-portal` as `org.freedesktop.appearance color-scheme`), and `gtk-theme` (`Material-Glass`/`Material-Glass-dark`, triggering live reloads in GTK 3 and `QT_QPA_PLATFORMTHEME=gtk3` apps).
6. **Wayfire Live In-Memory Colors:** Sends a single `wayfire/set-config-options` IPC request over the Wayfire UNIX socket updating `decoration/active_color` (`surface_container_low` + `f2`), `decoration/inactive_color` (`surface_container_lowest` + `e6`), `decoration/font_color` (`on_surface` + `ff`), `core/background_color` (`surface_container_lowest` + `ff`), `vswipe/background` (`surface_container_lowest` + `ff`), `vswitch/background` (`surface_container_lowest` + `ff`), `expo/background` (`surface_container_lowest` + `ee`), `scale/bg_color` (`surface_container_lowest` + `cc`), `scale/text_color` (`on_surface` + `ff`), `scale-title-filter/bg_color` (`surface_container_low` + `ee`), and `scale-title-filter/text_color` (`on_surface` + `ff`). Updates Wayfire in memory only (does **not** modify `config/wayfire.ini` on disk).

### Callers
- `Theme.qml` (`themeProc`, automatically triggered on track/play-state/wallpaper/config changes).

---

## 6. `bin/wf-screencast-picker`

- **Language:** Python 3 (`#!/usr/bin/env python3`), stdlib only + `grim` (optional previews), `wlr-randr` (optional exact resolution/refresh/scale metadata), `qs` (Quickshell IPC), `fuzzel`/`wofi` (non-Quickshell fallback).
- **Purpose:** Synchronous `dmenu`-protocol screen-share chooser for `xdg-desktop-portal-wlr` (`config/xdg-desktop-portal-wlr.conf` -> `~/.config/xdg-desktop-portal-wlr/config`).
- **Symlink:** `~/.local/bin/wf-screencast-picker`.
- **Flow:**
  1. Reads candidate source lines from `stdin` (`Monitor: <name> [<desc>]` or `Window: <title> (<id>)`).
  2. Captures parallel per-monitor JPEG thumbnails (`grim -o <name> -s 0.35 -t jpeg -q 82`) into a private `$XDG_RUNTIME_DIR/mg-screencast-XXXXXX/` directory *before* opening the overlay (preventing self-capture / hall-of-mirrors).
  3. Triggers `qs -c material-glass ipc call shell openScreenSharePicker <payloadJson>` (falling back to `fuzzel`/`wofi` if `qs` is unavailable).
  4. Waits for atomic `reply.json` written by `ShellState.selectScreenShare()` / `cancelScreenShare()`, prints the exact selected stdin line to `stdout` (exit `0`) or exits `1` on cancel/SIGTERM, notifies `closeScreenSharePicker` if interrupted, and deletes the temporary directory.

---

## 7. `bin/wf-displays`

- **Language:** Python 3 (`#!/usr/bin/env python3`), stdlib only + `wlr-randr --json`.
- **Purpose:** Multi-monitor display management helper backing `DisplayService.qml` and `DisplayModeOverlay.qml` (`Super+P`).
- **Symlink:** `~/.local/bin/wf-displays`.
- **Subcommands:**
  - `wf-displays status` — merges live `wlr-randr --json` output metadata with `[output:<NAME>]` sections in `~/.config/wayfire.ini` (detecting Wayfire-native `mode = mirror <src>` and `mode = off`), printing JSON with `mode` (`single` / `extend` / `mirror` / `builtin-only` / `external-only`), `extendSide` (`right` / `left` / `above` / `below`), `primaryOutput`, `externalCount`, and `displays[]` (including `logicalWidth` / `logicalHeight`).
  - `wf-displays apply <extend|mirror|builtin-only|external-only> [--side right|left|above|below] [--primary <name>]` — atomically updates/inserts `[output:<NAME>]` sections in `~/.config/wayfire.ini` (symlink-safe via `os.path.realpath`, hot-reloaded by Wayfire), computing centered non-negative logical `x,y` extend positions (or restoring a saved custom layout when `--side` is omitted), setting native `mode = mirror <primary>` for Mirror mode, or `mode = off` for single-screen modes (guarding against disabling the only display). Persists `extendSide`, `lastMode`, and per-monitor-set `customLayouts` in `~/.local/state/material-glass/displays.json`.
  - `wf-displays set-positions <json>` — normalizes arbitrary logical `(x, y)` coordinates from the interactive arrangement canvas to `(minX=0, minY=0)`, writes active `[output:<NAME>]` positions to `~/.config/wayfire.ini`, infers `extendSide`, and saves the layout under `customLayouts` in `displays.json`.
  - `wf-displays set-scale <output> <scale>` — updates fractional `scale` for a single output (`0.5`–`3.0`) and re-packs `extend` positions if currently extending across multiple monitors.
