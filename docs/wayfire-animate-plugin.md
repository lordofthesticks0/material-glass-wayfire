# Custom Wayfire Animation Plugin (`animate/`)

Native C++17 Wayfire 0.10.1 compositor plugin (`mg-animate`) providing analytical damped-spring animations across window opening/closing, single-window dock minimize/restore, staggered Show Desktop (`Super+D`) sweep, and smooth subpixel spring geometry morphing for maximize/unmaximize, fullscreen, and left/right/quarter window snapping.

Related docs:
- [INDEX.md](INDEX.md) — Master file map
- [config-and-state.md](config-and-state.md) — `wayfire.ini` plugin list, `[animate]`, `[grid]`, and keybinds
- [wayfire-overview-plugin.md](wayfire-overview-plugin.md) — Companion custom overview plugin sharing the same analytical spring model

---

## 1. Build & Installation

- **Build script:** `./scripts/build-animate.sh` (also invoked by `./install.sh`)
- **Output:** `~/.local/share/wayfire/plugins/libmg-animate.so`
- **Headers:** Reuses system `wayfire-devel` / `wf-config-devel` / `wlroots0.19-devel` / `glm-devel`, or auto-fetches matching RPM headers into `decor/.deps/`.
- **Flags:** `-std=c++17 -O2 -Wall -Wextra -fPIC -shared -fno-gnu-unique` (default symbol visibility keeps RTTI `typeinfo` for `wf::shared_data::detail::shared_data_t<wf::animate::animate_effects_registry_t>` compatible with `libanimate.so`; `-fno-gnu-unique` ensures clean `dlclose()` hot-reloads).
- **Registration:** Listed as `mg-animate` in `config/wayfire.ini` `[core] plugins` with `get_order_hint() = -5`. Does not require a system XML metadata file.

---

## 2. Architecture & Animations

| File | Responsibility |
|---|---|
| `animate/spring.hpp` | Closed-form analytical damped harmonic oscillator (`spring_t`, `spring_rect_t`), smoothstep/cubic/quartic curves, and curated Material Glass presets for open, minimize, Show Desktop, and geometry morph. |
| `animate/animate.cpp` | Registers `mg_open`, `mg_close`, and `mg_minimize` in Wayfire's `animate_effects_registry_t`, binds `<super> KEY_D` natively (+ `mg-animate/show-desktop` IPC), and intercepts `wf::txn::new_transaction_signal` for spring geometry morphs. |

### Effects Registered with `[animate]`
- **`mg_open`** (`[animate] open_animation = mg_open`): Starts at scale `0.88`, vertical offset `+22px`, alpha `0.0`; springs cleanly into place (`omega = 23.0, zeta = 0.78`) with fast cubic fade-in (`130ms`).
- **`mg_close`** (`[animate] close_animation = mg_close`): Decisive, non-bouncy exit (`scale 1.0 -> 0.90`, drop `+14px`, quartic fade-out over `165ms`).
- **`mg_minimize`** (`[animate] minimize_animation = mg_minimize`):
  - **Single-window minimize / restore (`Super+H`, titlebar `-` button, Dock click):** Glides down into the bottom-center floating Dock (or exact `minimize_hint` if provided) with subtle horizontal-to-vertical funneling (`0.24x` / `0.18y`) and a delayed opacity tail so travel into the dock stays readable; restore springs cleanly back up with ~2% tactile settle.
  - **Show Desktop (`Super+D` or `mg-animate/show-desktop`):** Coordinated downward + subtle outward parting sweep away from screen center (`scale -> 0.78`, `18ms` z-order stagger) that clears the centered `DesktopWidgets` cleanly; second press springs windows back up in reverse stagger and restores focus to the top window. Rapid double-taps reverse cleanly mid-flight.

### Spring Geometry Morph (`spring_morph_node_t`)
- Hooks `wf::get_core().tx_manager`'s `new_transaction_signal` before the client resizes, animating **Maximize / Unmaximize** (`Super+M`, `Super+Up`, `Super+Down`, titlebar maximize/double-click, client CSD maximize), **Snap Left/Right/Quarters** (`Super+Left`, `Super+Right`, `Super+KP*`, drag-to-edge snap), and **Fullscreen** (`Super+F`).
- `[grid] type = none` disables Wayfire's stock `crossfade` so `mg-animate` drives all grid/maximize transitions without fighting.
- Captures the pre-resize surface into an offscreen `wf::auxilliary_buffer_t` rendered at subpixel `wlr_fbox` precision, compensates for asymmetric CSD drop-shadow offsets (`bbox` center vs WM geometry center), waits for client commit before crossfading (preventing double-opacity flashes on translucent terminals), and preserves velocity on rapid mid-flight retargeting (`Super+Left` -> `Super+Right` -> `Super+Up`).
- All animation speeds scale dynamically with `[animate] duration` (configurable in `SettingsPopover.qml`).
