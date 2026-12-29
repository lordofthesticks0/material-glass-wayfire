# Custom Wayfire Overview Plugin (`overview/`)

Native C++17 Wayfire 0.10.1 compositor plugin (`mg-overview`) providing Material Glass **Overview** with SDF rounded window cards, analytical damped spring animations, per-workspace separation, drag-and-drop window transfer between workspaces, and inline close buttons.

Related docs:
- [INDEX.md](INDEX.md) — Master file map
- [cli-tools.md](cli-tools.md) — `wf-ipc overview` & `wf-touchpad-gestures`
- [config-and-state.md](config-and-state.md) — `wayfire.ini` plugin list & keybinds

---

## 1. Build & Installation

- **Build script:** `./scripts/build-overview.sh` (also invoked by `./install.sh`)
- **Output:** `~/.local/share/wayfire/plugins/libmg-overview.so`
- **Headers:** Reuses system `wayfire-devel` / `wf-config-devel` / `wlroots0.19-devel` / `glm-devel`, or auto-fetches matching RPM headers into `decor/.deps/`.
- **Flags:** `-std=c++17 -O2 -fPIC -shared -fno-gnu-unique -fvisibility=hidden -fvisibility-inlines-hidden -Wl,-Bsymbolic` (`-fno-gnu-unique` ensures clean `dlclose()` hot-reloads in a live Wayfire session).
- **Registration:** Listed as `mg-overview` in `config/wayfire.ini` `[core] plugins`. Does not require a system XML metadata file.

---

## 2. Source File Architecture

| File | Responsibility |
|---|---|
| `overview/overview.cpp` | `wf::per_output_plugin_t<overview_output_t>`, IPC registration (`mg-overview/{toggle,open,close,status}`), `overview_render_node_t` on `wf::scene::layer::OVERLAY`, offscreen live capture of `BACKGROUND` & toplevel views in `schedule_instructions()`, pointer/touch/keyboard/3-finger-swipe handling, drag-and-drop between workspaces, and window closing. |
| `overview/spring.hpp` | Closed-form analytical damped harmonic oscillator (`spring_t`, center+size `spring_rect_t`) matching `GlassPhysics.qml`, plus curated bouncy presets (`open_pos`, `open_size`, `ws_slide`, `strip_open`, `card_hover`, `hover_bounce`, `drag_scale`). |
| `overview/shader.hpp` / `overview/shader.cpp` | GLES shaders (`OpenGL::program_t` + GLES 3.00 ES): SDF anti-aliased rounded window cards with drop shadow & glass border, cached half-res 2-pass separable Gaussian wallpaper backdrop blur (4-tap area-averaged downsample + bilinear-paired H/V Gaussian + scrim composite), procedural rounded glass panels, and shared `mg_glass::liquid_glass_renderer_t` for the top workspace strip. |
| `overview/layout.hpp` / `overview/layout.cpp` | Computes top frosted workspace strip geometry (thumbnails + `+` new-workspace card) and balanced aspect-ratio-preserving multi-row window spreads per workspace. |
| `overview/theme.hpp` / `overview/theme.cpp` | Watches `~/.local/state/material-glass/theme.json` (`mtime`) for live Material 3 Light/Dark palette tokens and renders HiDPI Cairo/Pango title pills, circular `×` close buttons, and `+` icons. |

---

## 3. IPC & Controls

- **IPC methods:** `mg-overview/toggle`, `mg-overview/open`, `mg-overview/close`, `mg-overview/status` (invoked by `wf-touchpad-gestures` on 3-finger swipe up and `wf-ipc overview` on `Super+\``).
- **Opening animation:** Only the currently active, non-minimized window on the active workspace springs with a bouncy overshoot from its desktop geometry into its Overview slot (drawn on top while in flight, using center+size `spring_rect_t` so overshoot is symmetric across all slot positions). All other windows (background, minimized, and off-workspace) appear cleanly in place at their target slots without bouncing (and if all windows are minimized on the desktop, none bounce).
- **Window cards:** Left-click focuses & exits (for minimized windows, calls `set_minimized(false)` directly in `finish_close()` after the Overview spring lands so there is no redundant dock unminimize animation); left-drag (`> 8px`) detaches card above everything to drop onto any workspace thumbnail, the `+` new-workspace card, or edge-switch after `380ms`; top-right `×` button or middle-click closes the window in place with bouncy reflow of remaining cards.
- **Workspace navigation:** Click workspace thumbnail (click active workspace or empty background to exit), click `+` to create & switch to a new workspace (syncs `core/vwidth` up to 9 workspaces), mouse scroll wheel, 3-finger swipe L/R (switch workspace) or Down (close), keyboard `Left`/`Right`, `1`-`9`, `Tab`/`Up`/`Down`, `Enter`, `Delete`/`Backspace`/`W`/`Q` (close hovered/selected), `Esc`/`Super+\`` (exit).
