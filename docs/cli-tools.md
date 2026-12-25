# CLI Helper Tools (`bin/`)

All 5 scripts are symlinked into `~/.local/bin/` by `install.sh` and marked executable.

Related docs:
- [INDEX.md](INDEX.md) — Master file map
- [architecture-and-lifecycle.md](architecture-and-lifecycle.md) — Autostart & symlinks
- [quickshell-services.md](quickshell-services.md) — `WayfireService` & `ShellState` callers
- [config-and-state.md](config-and-state.md) — Keybinds & runtime state

---

## 1. `bin/wf-ipc`

- **Language:** Python 3 (`#!/usr/bin/env python3`), zero external dependencies (stdlib only: `glob`, `json`, `os`, `socket`, `struct`, `sys`).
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
| `wf-ipc watch` | Prints initial `state`, then opens a 2nd socket subscribing to `window-rules/events/watch` for: `wset-workspace-changed`, `view-focused`, `view-mapped`, `view-unmapped`, `view-title-changed`, `view-minimized`. Re-queries state on each event. | Streaming newline-delimited JSON snapshots (flushed immediately) | `0` when stream closes or no socket, `1` on exception |
| `wf-ipc ws <x> [y=0]` | Queries focused output ID, then `vswitch/set-workspace` `{"x": x, "y": y, "output-id": out_id}` | Raw Wayfire JSON reply | `0`, `1` on missing socket/error |
| `wf-ipc vwidth <n>` | Clamps `n` to `1..12`, calls `wayfire/set-config-options` `{"core/vwidth": str(n)}` | Updated JSON state snapshot (flushed) | `0`, `1` |
| `wf-ipc expo` | `expo/toggle` `{}` | Raw Wayfire JSON reply | `0`, `1` |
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
- `WayfireService.qml`: `watch`, `ws`, `vwidth`, `expo`, `scale`, `scale-all`, `focus`, `close`.
- `bin/wf-touchpad-gestures`: `scale-all`.

---

## 2. `bin/wf-wallpaper`

- **Language:** Bash (`#!/usr/bin/env bash`, `set -euo pipefail`).
- **Dependencies:** `swaybg`, `pgrep`, `find`.
- **State file:** `~/.local/state/material-glass/wallpaper`.
- **Symlink:** `~/.local/bin/wf-wallpaper`.

### Default Wallpaper Resolution
1. `~/Pictures/Wallpapers/unika.png` if it exists.
2. Otherwise, first `.png`/`.jpg`/`.jpeg`/`.webp` file found (up to `-maxdepth 2`) in `~/Pictures/Wallpapers` or `/usr/share/backgrounds/gnome`.

### Usage & Subcommands
| Invocation | Behavior | Exit Code |
|---|---|---|
| `wf-wallpaper restore` (or no args) | Reads `$STATE_FILE` (falls back to default if missing/invalid), writes resolved path back, swaps `swaybg`. | `0` (silent no-op if no valid image found) |
| `wf-wallpaper current` | Prints `$STATE_FILE` contents if file exists, else default path. Does **not** touch `swaybg`. | `0` |
| `wf-wallpaper <path>` | Validates `[ -f "$WP" ]` (else prints `File not found: ...` to stderr and exits `1`), writes path to `$STATE_FILE`, swaps `swaybg`. | `0` / `1` |

### Smooth `swaybg` Swap
1. Saves existing PIDs via `pgrep -x swaybg`.
2. Launches `swaybg -i "$WP" -m fill >/dev/null 2>&1 &` and `disown`.
3. Sleeps `0.25s` so the new frame is mapped before killing old PIDs (prevents black flash).
4. **Does NOT call Quickshell IPC** — when invoked from Quickshell (`ShellState.setWallpaper`), Quickshell already updated `currentWallpaper` before spawning `wf-wallpaper`.

### Callers
- `config/wayfire.ini` `[autostart] 02_wallpaper`: `wf-wallpaper restore`.
- `ShellState.qml`: `wf-wallpaper current` (startup) and `wf-wallpaper <path>` (wallpaper picker / IPC `setWallpaper`).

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
- `config/wayfire.ini` `[command]`: `Print` / `Super+Shift+S` / `Super+Shift+4` (`area`); `Shift+Print` / `Super+Shift+3` (`full`).
- `SpotlightOverlay.qml`, `ControlCenter.qml`, `DesktopWidgets.qml` (`area`).

---

## 4. `bin/wf-touchpad-gestures`

- **Language:** Python 3 (`#!/usr/bin/env python3`), stdlib only (`os`, `pty`, `re`, `shutil`, `subprocess`, `sys`, `time`).
- **Dependencies:** `libinput` (`libinput debug-events`), `~/.local/bin/wf-ipc`.
- **Permission requirement:** Read access to `/dev/input/event*` — user must belong to the `input` group (`sudo usermod -aG input "$USER"`, then re-login).
- **Symlink:** `~/.local/bin/wf-touchpad-gestures`.

### Constants & Parser
| Constant | Value | Meaning |
|---|---|---|
| `WF_IPC` | `~/.local/bin/wf-ipc` | Invoked as `[WF_IPC, "scale-all"]` |
| `SWIPE_DY_THRESHOLD` | `18.0` | Minimum upward vertical delta (`acc_y <= -18.0`) |
| `VERTICAL_RATIO` | `1.35` | Requires `abs(acc_y) > abs(acc_x) * 1.35` (avoids horizontal workspace swipes) |
| `COOLDOWN_SEC` | `0.45` | Minimum monotonic seconds between triggers |
| `UPDATE_RE` | `r"\b(\d+)\s+(-?[\d.]+)\s*/\s*(-?[\d.]+)\s*\("` | Parses `<fingers> <dx>/<dy> (` from `GESTURE_SWIPE_UPDATE` regardless of timestamp format |

### Why a PTY Is Used
Spawns `libinput debug-events` attached to a `pty.openpty()` slave FD so `libinput` outputs line-buffered lines immediately instead of 4KB block-buffering into a pipe.

### Gesture State Machine
- `GESTURE_SWIPE_BEGIN`: resets `acc_x = 0`, `acc_y = 0`, `last_fingers = 0`, `fired = False`.
- `GESTURE_SWIPE_UPDATE`: ignores if regex fails, `fingers != 3`, or `fired == True`. Accumulates `dx`, `dy`. When `acc_y <= -18.0`, `abs(acc_y) > abs(acc_x) * 1.35`, and cooldown elapsed -> sets `fired = True`, updates `last_fire`, fires `wf-ipc scale-all` via non-blocking `Popen`, logs trigger to stdout.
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
  - `~/.cache/material-glass/palettes/` — cached extracted Material 3 palettes keyed by `(image_identity, mode, scheme_type)` (pruned to newest 64 files).

### Subcommands & Flags
| Command | Behavior | Stdout | Exit Codes |
|---|---|---|---|
| `wf-theme apply <target> [--source album\|wallpaper] [--type <scheme>] [--mode dark\|light] [--no-system]` | Resolves `<target>` (local path, `file://` URI, or `http(s)://` URL), extracts 34 Material 3 color tokens via `matugen image <path> -m <mode> -t <type> --source-color-index 0 --dry-run -j hex` (or `materialyoucolor` fallback), computes closest GNOME accent enum, and unless `--no-system` is passed, applies system-wide. | Compact JSON `{ ok, backend, source, image, schemeType, mode, gnomeAccent, colors }` | `0` on success, `1` on error (`{"ok": false, "error": "..."}`) |
| `wf-theme current` | Prints `~/.local/state/material-glass/theme.json` if present, else `{"ok": false}`. | JSON | `0` |

Missing/unknown subcommand prints usage to stderr and exits `2`.

### Valid `--type` Schemes
`scheme-content`, `scheme-expressive`, `scheme-fidelity`, `scheme-fruit-salad`, `scheme-monochrome`, `scheme-neutral`, `scheme-rainbow`, `scheme-tonal-spot` (default), `scheme-vibrant`, `scheme-smart`.

### System-Wide Application Targets (when `--no-system` is omitted)
1. **State:** Atomically writes `~/.local/state/material-glass/theme.json`.
2. **GTK 4 & GTK 3 CSS:** Writes Material 3 `@define-color` rules into `~/.config/gtk-4.0/colors.css` and `~/.config/gtk-3.0/colors.css`, and ensures `@import 'colors.css';` is present in each `gtk.css` without clobbering existing user CSS.
3. **GNOME / libadwaita Accent:** Maps `primary` HSL hue/saturation to GNOME's `org.gnome.desktop.interface accent-color` enum (`slate`, `red`, `orange`, `yellow`, `green`, `teal`, `blue`, `purple`, `pink`) and updates via `gsettings set` only when changed.
4. **Wayfire Live In-Memory Colors:** Sends a single `wayfire/set-config-options` IPC request over the Wayfire UNIX socket updating `decoration/active_color` (`surface_container_low` + `f2`), `decoration/inactive_color` (`surface_container_lowest` + `e6`), `decoration/font_color` (`on_surface` + `ff`), `expo/background` (`surface_container_lowest` + `ee`), `scale/bg_color` (`surface_container_lowest` + `cc`), `scale/text_color` (`on_surface` + `ff`), `scale-title-filter/bg_color` (`surface_container_low` + `ee`), and `scale-title-filter/text_color` (`on_surface` + `ff`). Updates Wayfire in memory only (does **not** modify `config/wayfire.ini` on disk).

### Callers
- `Theme.qml` (`themeProc`, automatically triggered on track/play-state/wallpaper/config changes).
