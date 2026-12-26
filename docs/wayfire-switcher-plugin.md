# Custom Wayfire Alt+Tab Switcher Plugin (`switcher/`)

Native C++17 Wayfire 0.10.1 compositor plugin (`mg-switcher`) providing a snappy Material Glass Alt+Tab overlay in the same visual language as `mg-overview` (frosted blurred glass floating panel, SDF anti-aliased rounded live window cards, Material 3 `theme.json` accent selection plate, and Cairo/Pango title pills) with **zero animation on the actual windows** and a configurable reveal delay (`150ms` default).

Related docs:
- [INDEX.md](INDEX.md) — Master file map
- [wayfire-overview-plugin.md](wayfire-overview-plugin.md) — Shared Material Glass SDF / spring / theme style
- [config-and-state.md](config-and-state.md) — `wayfire.ini` `[mg-switcher]` config & plugin list

---

## 1. Build & Installation

- **Build script:** `./scripts/build-switcher.sh` (also invoked by `./install.sh`)
- **Output:** `~/.local/share/wayfire/plugins/libmg-switcher.so`
- **Headers:** Reuses system `wayfire-devel` / `wf-config-devel` / `wlroots0.19-devel` / `glm-devel`, or auto-fetches matching RPM headers into `decor/.deps/`.
- **Flags:** `-std=c++17 -O2 -fPIC -shared -fno-gnu-unique -fvisibility=hidden -fvisibility-inlines-hidden -Wl,-Bsymbolic`
- **Registration:** Listed as `mg-switcher` in `config/wayfire.ini` `[core] plugins` (replaces built-in `switcher`). Does not require a system XML metadata file.

---

## 2. Source File Architecture

| File | Responsibility |
|---|---|
| `switcher/switcher.cpp` | `wf::per_output_plugin_t<switcher_output_t>`, native `<alt> KEY_TAB` / `<alt> <shift> KEY_TAB` bindings, IPC (`mg-switcher/{next,prev,commit,cancel,status}`), hot-reloading `[mg-switcher]` INI reader, `PENDING_DELAY` / `VISIBLE` / `CLOSING` state machine, one-shot live desktop backdrop + lazy window offscreen captures, rapid-Tab adaptive spring stepping, and zero-animation immediate `focus_raise_view` / direct `set_minimized(false)`. |
| `switcher/spring.hpp` | Closed-form analytical damped harmonic oscillator (`spring_t`, `spring_rect_t`) with snappy presets (`overlay_open_scale`, `overlay_open_alpha`, `overlay_close`, `select_normal`, `select_rapid`, `card_focus_normal`, `card_focus_rapid`, `strip_scroll`, `strip_scroll_rapid`). |
| `switcher/shader.hpp` / `switcher/shader.cpp` | GLSL ES 1.00 (`#version 100` + Wayfire `@builtin_ext@`/`@builtin@`) shaders: SDF rounded window cards with horizontal viewport soft-edge clipping, single-pass 21-tap Gaussian disc blurred frosted floating panel over the full-res live desktop, and procedural SDF rounded selection highlight plate. |
| `switcher/theme.hpp` / `switcher/theme.cpp` | Watches `~/.local/state/material-glass/theme.json` (`mtime`) for live Material 3 Light/Dark palette tokens and renders HiDPI Cairo/Pango capsule title pills and compact per-card captions. |

---

## 3. Configuration (`[mg-switcher]` in `config/wayfire.ini`)

Hot-reloaded on every activation by checking `mtime` of `$WAYFIRE_CONFIG_FILE` (or `~/.config/wayfire.ini`), and editable live in `SettingsPopover.qml` (**Wayfire** tab -> *Alt+Tab Switcher*):

| Key | Type | Default | Description |
|---|---|---|---|
| `overlay_delay_ms` | int (`0..1000`) | `150` | Delay before showing the overlay. Releasing `Alt` before this elapses switches instantaneously without showing the overlay or allocating preview textures. `0` reveals immediately. |
| `include_minimized` | bool | `true` | Include minimized windows (ordered after visible MRU windows; restored directly via `set_minimized(false)` with no minimize animation). |
| `all_workspaces` | bool | `false` | When `false`, cycles windows on the current workspace; when `true`, includes all workspaces on the active output. |

---

## 4. Interaction & Rapid-Tab Physics

- **Quick Alt+Tab (`< overlay_delay_ms`):** Captures keyboard input immediately in `PENDING_DELAY` without drawing anything or capturing textures. Releasing `Alt` immediately ungrabs input and raises/focuses the selected window with zero animation. Rapid multi-taps during the delay still advance selection before reveal.
- **Held Alt (`>= overlay_delay_ms`):** Reveals the centered frosted Material Glass overlay over the untouched live desktop (`overlay_open_scale` / `overlay_open_alpha` springs).
- **Rapid Tab Handling:** Analytical springs preserve velocity across consecutive presses without resetting. When consecutive presses arrive within `165ms`, spring stiffness automatically tightens (`select_rapid`, `card_focus_rapid`, `strip_scroll_rapid`) so the sliding highlight plate, card elevation wave, and horizontal scroll strip stay razor-responsive. Wrapping across `3+` cards uses a crisp directional lead-in rather than dragging back across the entire strip.
- **Controls:** `Alt+Tab` / `Alt+Shift+Tab` (plus hold-to-repeat after `260ms` at `85ms` cadence), `Left`/`Right`/`Up`/`Down`/`H`/`L`, `1`–`9` direct jump, mouse scroll wheel, click card to focus, click outside or `Esc` to cancel, `Alt` release or `Enter`/`Space` to commit immediately (input unlocks and target window focuses on the same frame, followed by a `~65ms` non-blocking overlay fade-out).
- **IPC methods:** `mg-switcher/next`, `mg-switcher/prev`, `mg-switcher/commit`, `mg-switcher/cancel`, `mg-switcher/status`.
