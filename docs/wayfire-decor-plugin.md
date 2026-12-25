# Wayfire Decoration Plugin (`decor/`)

Custom C++17 server-side window decoration (SSD) plugin implementing the **Material Glass** dark frosted translucent titlebar, rounded top corners, 1px specular sheen, HiDPI Pango title text, 2x-supersampled circular window control buttons, and resize borders.

Related docs:
- [INDEX.md](INDEX.md) — Master file map
- [architecture-and-lifecycle.md](architecture-and-lifecycle.md) — `scripts/build-decor.sh` & build dependencies
- [config-and-state.md](config-and-state.md) — `[decoration]` options in `config/wayfire.ini`

---

## 1. Plugin Overview & Installation

- **Namespace:** `mg_decor`
- **Plugin class:** `material_glass_decoration : public wf::plugin_interface_t`
- **Compiled output:** `~/.local/share/wayfire/plugins/libmaterial-glass-decor.so` (untracked; ignored via `.gitignore`).
- **Build command:** `./scripts/build-decor.sh` (auto-fetches Fedora `wayfire-devel`, `wf-config-devel`, `wlroots0.19-devel`, `glm-devel` into `decor/.deps/` if not installed system-wide).
- **Activation:** Listed as `material-glass-decor` in `config/wayfire.ini` `[core] plugins = ...`.
- **Exported C ABI symbols (`extern "C"`, `visibility("default")`):**
  - `wf::plugin_interface_t *newInstance()` -> `new material_glass_decoration`
  - `uint32_t getWayfireVersion()` -> `WAYFIRE_API_ABI_VERSION`

> **Note:** `config/wayfire.ini` sets `preferred_decoration_mode = client`, so CSD apps keep their own headerbars while SSD/XWayland/forced apps receive `material-glass-decor`.

---

## 2. Wayfire Config Options Read by Plugin

All options live under `[decoration]` in `config/wayfire.ini`:

| Option Key | Type | File Read Location | Current `wayfire.ini` Value |
|---|---|---|---|
| `decoration/ignore_views` | `wf::view_matcher_t` | `decor/decoration.cpp` | (unset — Wayfire default) |
| `decoration/forced_views` | `wf::view_matcher_t` | `decor/decoration.cpp` | (unset — Wayfire default) |
| `decoration/font` | `std::string` | `decor/deco-theme.hpp` | `Adwaita Sans` |
| `decoration/font_color` | `wf::color_t` | `decor/deco-theme.hpp` | `\#f4f6fbff` |
| `decoration/title_height` | `int` | `decor/deco-theme.hpp` | `34` |
| `decoration/border_size` | `int` | `decor/deco-theme.hpp` | `2` |
| `decoration/button_order` | `std::string` | `decor/deco-layout.hpp` | `minimize maximize close` |
| `decoration/active_color` | `wf::color_t` | `decor/deco-theme.hpp` | `\#161923f2` |
| `decoration/inactive_color` | `wf::color_t` | `decor/deco-theme.hpp` | `\#10121ae6` |

---

## 3. File-by-File Architecture

### `decor/decoration.cpp` (Plugin Entry & Lifecycle)
Attaches/detaches `mg_decor::glass_decorator_t` as `wf::custom_data_t` on each `wf::toplevel_t`.

**Signal connections (`init()`):**
- `wf::get_core().connect(&on_decoration_state_changed)` (`wf::view_decoration_state_updated_signal`) -> `update_view_decoration(ev->view)`
- `wf::get_core().tx_manager->connect(&on_new_tx)` (`wf::txn::new_transaction_signal`) -> for every `wf::toplevel_t` in transaction:
  - If already decorated: updates `toplevel->pending().margins = deco->get_margins(toplevel->pending())`.
  - Else if transitioning to mapped (`!current().mapped && pending().mapped`) and `should_decorate_view(view)`: calls `adjust_new_decorations(view)`.
- `wf::get_core().connect(&on_view_tiled)` (`wf::view_tiled_signal`) -> `update_view_decoration(ev->view)`.
- Also iterates `wf::get_core().get_all_views()` on `init()` to decorate already-open views.

**Methods:**
- `fini()`: removes decoration from all toplevels and schedules transaction updates.
- `should_decorate_view(view)`: `!ignore_views.matches(view) && (forced_views.matches(view) || view->should_be_decorated())`.
- `adjust_new_decorations(view)`: attaches `glass_decorator_t`, sets `pending.margins`, and if neither fullscreen nor tiled, expands `pending.geometry` by margins and clamps to `output->workarea->get_workarea()`.
- `remove_decoration(view)`: erases `glass_decorator_t`, shrinks `pending.geometry` by margins if floating, resets margins to `{0, 0, 0, 0}`.
- `update_view_decoration(view)`: reconciles desired vs attached state and calls `tx_manager->schedule_object(...)`.

---

### `decor/deco-subsurface.hpp` & `decor/deco-subsurface.cpp` (Scene Node & Decorator)

#### `mg_decor::glass_decorator_t : public wf::custom_data_t`
Owns `std::shared_ptr<glass_decoration_node_t> deco`, attached to `view->get_surface_root_node()` via `wf::scene::add_back(...)` and removed in destructor via `wf::scene::remove_child(deco)`.

**View signal hooks:**
- `on_view_activated`: calls `deco->layout.set_active(view->activated)` and damages bounding box.
- `on_view_geometry_changed`: calls `update_decoration_size()` and `resize(dimensions(view->get_geometry()))`.
- `on_view_fullscreen`: calls `update_decoration_size()`; if exiting fullscreen, also calls `resize(...)`.
- `on_view_tiled`: calls `update_decoration_size()` and `resize(...)`.

**`get_margins(const wf::toplevel_state_t& state)`:**
| Window State | `left` | `right` | `bottom` | `top` | Rounded Top Corners |
|---|---|---|---|---|---|
| Fullscreen | `0` | `0` | `0` | `0` | `false` |
| Maximized (`TILED_EDGES_ALL`) | `0` | `0` | `0` | `title_height` | `false` |
| Tiled (partial edge) | `border_size` | `border_size` | `border_size` | `title_height + border_size` | `false` |
| Floating (`tiled_edges == 0`) | `border_size` | `border_size` | `border_size` | `title_height + border_size` | `true` |

#### `mg_decor::glass_decoration_node_t`
Inherits `wf::scene::node_t`, `wf::pointer_interaction_t`, `wf::touch_interaction_t`.

- **Buttons enabled:** If `view->parent` (dialog/child), enables `BUTTON_TOGGLE_MAXIMIZE | BUTTON_CLOSE`; else `BUTTON_MINIMIZE | BUTTON_TOGGLE_MAXIMIZE | BUTTON_CLOSE`.
- **Offset:** `get_offset()` returns `{-current_thickness, -current_titlebar}` (decoration extends outward above/around client surface).
- **Texture caches:**
  - `title_texture` (`tex`, `current_text`, `active`, `right_reserve`): invalidated when pixel size, title string, active state, or button reserve changes.
  - `bg_texture` (`tex`, `active`, `rounded`, `color`): invalidated when pixel size, active state, rounded flag, or RGBA color changes (tolerance `1e-4`).
- **Render order (`render()`):**
  1. Titlebar background texture (`bg_texture`).
  2. Side & bottom glass border strips (`theme.render_borders`).
  3. Renderable layout areas (`DECORATION_AREA_TITLE` text texture first, then `DECORATION_AREA_BUTTON` textures on top).
- **Scene integration:** Nested `decoration_render_instance_t` subscribes to `node_damage_signal`, intersects `damage & (cached_region + get_offset())`.
- **Input handling:**
  - `find_node_at(at)`: tests `cached_region.contains_pointf(local) && view->is_mapped()`.
  - `handle_pointer_enter`, `handle_pointer_leave`, `handle_pointer_motion`, `handle_pointer_button` (only `BTN_LEFT`).
  - `handle_touch_down`, `handle_touch_up`, `handle_touch_motion` (maps touch directly onto layout press/motion/focus-lost).
  - `handle_action(action_response_t)`:
    - `DECORATION_ACTION_MOVE` -> `default_wm->move_request(view)`
    - `DECORATION_ACTION_RESIZE` -> `default_wm->resize_request(view, action.edges)`
    - `DECORATION_ACTION_CLOSE` -> `view->close()`
    - `DECORATION_ACTION_TOGGLE_MAXIMIZE` -> `default_wm->tile_request(view, pending_tiled_edges() ? 0 : TILED_EDGES_ALL)`
    - `DECORATION_ACTION_MINIMIZE` -> `default_wm->minimize_request(view, true)`
- Listens to `wf::view_title_changed_signal` to trigger `view->damage()`.

---

### `decor/deco-layout.hpp` & `decor/deco-layout.cpp` (Layout & Hit-Testing)

#### Bitmasks & Enums
- Area bits: `DECORATION_AREA_RENDERABLE_BIT = (1 << 16)`, `DECORATION_AREA_RESIZE_BIT = (1 << 17)`, `DECORATION_AREA_MOVE_BIT = (1 << 18)`.
- `decoration_area_type_t`: `DECORATION_AREA_MOVE`, `DECORATION_AREA_TITLE` (`MOVE | RENDERABLE`), `DECORATION_AREA_BUTTON` (`RENDERABLE`), `DECORATION_AREA_RESIZE_{LEFT,RIGHT,TOP,BOTTOM}` (`WLR_EDGE_* | RESIZE`).
- `decoration_layout_action_t`: `NONE (0)`, `MOVE (1)`, `RESIZE (2)`, `CLOSE (3)`, `TOGGLE_MAXIMIZE (4)`, `MINIMIZE (5)`.

#### `decoration_layout_t`
- **Button sizing:** `button_width = button_height = clamp(round(title_height * 0.65), 18, 24)` (`22px` when `title_height = 34`). `button_spacing = 8`, `right_edge_margin = 10`.
- **Layout order (`resize`):**
  1. Buttons created right-to-left by iterating `wf::reverse(buttons)` parsed from `decoration/button_order` (`minimize`, `maximize`, `close`). Added to `layout_areas` **first** so hit-testing prioritizes buttons over overlapping title/move areas.
  2. `DECORATION_AREA_MOVE` covering button strip padding (`buttons_reserved_width`).
  3. `DECORATION_AREA_TITLE` covering `(border_size, border_size, width - 2*border_size, titlebar_size)`.
  4. Four resize edge strips when `border_size > 0` (`LEFT`, `RIGHT`, `TOP`, `BOTTOM`).
- **Interaction state machine:**
  - `handle_motion(x, y)`: triggers `DECORATION_ACTION_MOVE` if dragging (`is_grabbed`) inside a `MOVE_BIT` area; updates button hover state; calls `update_cursor()` using `wlr_xcursor_get_resize_name`.
  - `handle_press_event(pressed)`:
    - On press inside `MOVE_BIT`: uses a `300ms` `wf::wl_timer` to detect double-click -> sets `double_click_at_release = true` (maximizes/restores on release).
    - On press inside `RESIZE_BIT`: immediately returns `{DECORATION_ACTION_RESIZE, calculate_resize_edges()}` (combines overlapping corner edges).
    - On press/release on same `BUTTON`: dispatches `CLOSE`, `TOGGLE_MAXIMIZE`, or `MINIMIZE`.
  - `handle_focus_lost()`: clears `is_grabbed`, unpresses grabbed button, unsets hover.
- `get_renderable_areas()`: returns `TITLE` first, then `BUTTON` areas on top.
- `calculate_region()`: union of all non-empty `layout_areas` geometries.

---

### `decor/deco-button.hpp` & `decor/deco-button.cpp` (Animated Window Buttons)

- `enum button_type_t`: `BUTTON_CLOSE (1 << 0)`, `BUTTON_TOGGLE_MAXIMIZE (1 << 1)`, `BUTTON_MINIMIZE (1 << 2)`.
- Non-copyable, non-movable `button_t`.
- Hover/press animation: `wf::animation::simple_animation_t hover{wf::create_option(130)}` (`130ms`).
  - Targets: `HOVERED = 1.0`, `NORMAL = 0.0`, `PRESSED = -0.7`.
- Uses `wf::wl_idle_call idle_damage` to coalesce damage callbacks and regenerate `button_texture` via `theme.get_button_surface(type, state)`.
- Re-queues `idle_damage` inside `render()` while `hover.running()`.

---

### `decor/deco-theme.hpp` & `decor/deco-theme.cpp` (Cairo + Pango Rendering)

| Method | Rendering Details |
|---|---|
| `render_titlebar(w, h, scale, active, rounded)` | HiDPI `CAIRO_FORMAT_ARGB32` (`ceil(w*scale) x ceil(h*scale)`). Corner radius `rounded ? min(12.0, min(w*0.5, h*0.85)) : 0.0`. Draws: (1) vertical gradient with top RGB lift (`+0.036` active / `+0.016` inactive, blue channel `*1.15`), (2) clipped `1px` horizontal specular sheen stroke (`0.07 -> 0.17 -> 0.1955` active; `0.025 -> 0.06 -> 0.069` inactive), (3) `1px` bottom white hairline (`0.08` active / `0.04` inactive). |
| `render_borders(data, frame_rect, titlebar_h, thickness, active)` | Pure `data.pass->add_rect(...)` (no Cairo surface). Draws left/right/bottom strips below titlebar in `active_color`/`inactive_color` plus `1px` outer rim blended toward white (`0.14` active / `0.05` inactive). |
| `render_text(text, w, h, scale, active, right_reserve)` | HiDPI Cairo + Pango (`PANGO_WEIGHT_SEMIBOLD`, `clamp(h * 0.37, 11.0, 13.5)` px, single-line, `PANGO_ELLIPSIZE_END`). If `width - 2 * max(14, right_reserve + 10) >= 120`, optically centers across full titlebar; otherwise left-pads (`14px`). Alpha: `font_color.a * (active ? 0.94 : 0.54)`. |
| `get_button_surface(button, state)` | `2.0x` supersampled circular glass pill (`bg_a = 0.085` active / `0.04` inactive; `rim_a = 0.09` / `0.035`). Close button tints red on hover `(0.89, 0.30, 0.36, 0.90)` and darker red on press `(0.76, 0.22, 0.28, 0.96)`. Other buttons brighten white fill to `0.19` (hover) / `0.12` (press). Symbolic round-capped white icons: `X` (close, `s*0.175`, `1.45px`), rounded box (maximize, `s*0.36`, `r=1.5`, `1.35px`), horizontal bar (minimize, `s*0.19`, `1.45px`). |

---

## 4. Rebuild & Debugging Notes

- Rebuild after editing any file in `decor/`: `./scripts/build-decor.sh` (atomically replaces `~/.local/share/wayfire/plugins/libmaterial-glass-decor.so`).
- Wayfire ABI mismatch: if Wayfire upgrades, delete `decor/.deps/` and re-run `./scripts/build-decor.sh` so headers match the installed Wayfire runtime (`getWayfireVersion()` returns `WAYFIRE_API_ABI_VERSION`).
- Never commit `decor/.deps/`, `decor/build/`, or `decor/*.so`.
