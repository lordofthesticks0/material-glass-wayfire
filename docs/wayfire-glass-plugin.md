# Wayfire Live Liquid Glass Plugin (`mg-glass`)

Custom C++ Wayfire compositor plugin (`glass/`) and shared GLES 3.00 ES Liquid Glass rendering engine (`glass/shader.{hpp,cpp}`) that gives Material Glass surfaces (`TopBar`, `Dock`, `OverlayHost` popovers/toasts/OSD, `DesktopWidgets`, `material-glass-decor` SSD titlebars, `mg-switcher`, and `mg-overview`) **live, 60 fps refraction, dispersion, frost, and curved bezel reflection** of windows, video, and animations underneath—with **zero self-capture** and **0% idle GPU usage**.

Related docs:
- [INDEX.md](INDEX.md) — Master file map & cross-file coupling matrix
- [liquid-glass-pipeline.md](liquid-glass-pipeline.md) — Shader uniform & stage reference
- [quickshell-components.md](quickshell-components.md) — `GlassCard` & `LiquidGlassBackdrop` fallback path
- [wayfire-switcher-plugin.md](wayfire-switcher-plugin.md) & [wayfire-overview-plugin.md](wayfire-overview-plugin.md) — Native plugins sharing `glass/shader.{hpp,cpp}`

---

## 1. Build & Installation

```bash
./scripts/build-glass.sh
```

Compiles `glass/glass.cpp` + `glass/shader.cpp` into `~/.local/share/wayfire/plugins/libmg-glass.so` (reusing `decor/.deps` Wayfire/wlroots-0.19/glm headers if system devel packages are absent). Enabled via `mg-glass` in `config/wayfire.ini` `[core] plugins`.

> **Instant Fallback / Reversibility:** Removing `mg-glass` from `config/wayfire.ini` live-unloads the plugin, cleanly detaches all view transformers, and closes `$XDG_RUNTIME_DIR/mg-glass.sock`. Quickshell's `GlassBridge.connected` immediately flips to `false` and every `GlassCard` seamlessly falls back to local Qt 6 `ShaderEffect` + `LiquidGlassBackdrop`.

---

## 2. Architecture & Render Order

```mermaid
flowchart LR
    QS["Quickshell GlassCard instances<br/>(transparent background; foreground text/icons)"] -->|"dirty-only JSON lines"| GB["GlassBridge.qml"]
    GB -->|"UNIX socket<br/>$XDG_RUNTIME_DIR/mg-glass.sock"| Plugin["mg-glass (wl_event_loop)"]
    Plugin --> Begin["on_render_pass_begin<br/>(two-way exterior <-> card damage)"]
    Plugin --> Xform["glass_transformer_node_t<br/>(TRANSFORMER_BLUR)"]
    Xform --> DrawGlass["1. Blit live underlying FB crop<br/>2. Cropped Dual-Kawase + mips<br/>3. GLES 3.00 ES liquid_glass + shadow"]
    DrawGlass --> DrawFg["4. Wayfire composites QS foreground<br/>text/icons directly on top"]
```

- **Matched layer-shell namespaces:** `material-glass-bar` (`Top`), `material-glass-dock` (`Top`), `material-glass-popover` (`Overlay`), and `material-glass-widget` (`Bottom`).
- **Reverse instruction scheduling (`glass_render_instance_t::schedule_instructions`):** Wayfire evaluates `render_instruction_t` back-to-front (`rbegin()` -> `rend()`). By scheduling children (the Quickshell `wlr_surface`) *first* and `this` (the glass backdrop pass) *second*, Wayfire executes:
  1. All underlying layers into the active `wf::render_target_t` framebuffer
  2. `mg-glass` reading the already-rendered pixels directly from that framebuffer (zero scene re-render, zero self-capture)
  3. Quickshell's transparent foreground surface directly on top (zero extra copy of the foreground)
- **Direct scanout preservation:** When a matched surface currently has zero active glass cards (e.g., idle `OverlayHost`), `try_scanout()` delegates to `children`, allowing fullscreen games/video to scan out cleanly.

---

## 3. Two-Way Damage Propagation (`handle_render_pass_begin`)

Because `liquid_glass` samples pixels **outside** each card (up to `optical_margin() = clamp(ceil(max(mirrorReach, blurSigma * 2.5, bezelWidth, pullReach)) + 8, 12, 112)` px), `mg-glass` hooks `wf::render_pass_begin_signal` before `schedule_instructions`:

1. **Idle fast-path:** If incoming output `damage` does not intersect any active card's `glass_bbox.expanded(margin)`, `damage` is untouched and **0 GPU work runs**.
2. **Exterior-to-card propagation:** When content outside a card changes (e.g., the `TopBar` clock ticks above the Calendar popover), the affected reflection band `card_dirty = (expand(hit, margin) & glass_bbox) | (damage & draw_bbox)` is added to the frame damage.
3. **Card-to-exterior validity:** `expand(card_dirty, margin) & output_box` is added to frame damage so underlying layers repaint fresh pixels across the full sampling neighborhood (preventing stale double/triple-buffer artifacts). Runs 2 passes to support `Top` -> `Overlay` cascading.

---

## 4. GLES 3.00 ES Shader Engine (`glass/shader.{hpp,cpp}`)

Shared across `mg-glass`, `material-glass-decor`, `mg-switcher`, and `mg-overview`:

- **Exact uniform & optical parity with `quickshell/shaders/liquid_glass.frag`:** Analytic Apple squircle SDF (plus `top_corners_only` open-bottom top-cap squircle mode for flush SSD window titlebars), `barMode`, exterior `faceHairline` & press halo, quarter-lens `tabProfile` + smooth-corner `fieldSDF`, adaptive 8/12-tap precomputed `const vec3` golden-angle `faceFrost` (with optional `highQualityFrost` 16-tap override), 7-tap spectral chromatic dispersion, quadratic luminance tone curve + chroma-damped saturation + 1px double-sided edge blend, luminance-preserving tint, adaptive scrim, both lighting branches (`faceFinish` + spill and Bilal's kit `liquid` lighting with curved 3-point `MIRROR`, Fresnel, caustic, Glisse `bezelShine`), universal press `GLOW` & held white `LIGHT`, Material 3 `accentRim`, analytical squircle drop shadow, and debug steps `0..5, 9`.
- **Cropped 4-slot LRU FBO/texture pool + Dual-Kawase blur:** Blits only the active card's `glass_bbox + optical_margin` from the bound `target` framebuffer via `glBlitFramebuffer`, projecting the clamped physical `fb_box` back via `geometry_fbox_from_framebuffer_box` for exact sub-pixel alignment under `1.25×` fractional scaling.
- **GL state hygiene (`gl_state_guard_t`):** Saves/restores FBOs, viewport, scissor, blend funcs, active texture/bindings, program, VAO, and VBO around every GLES 3.00 ES pass so Wayfire's GLES 2 renderer state is never perturbed.
- **`liquid_glass_config_t`:** Hot-reloads `~/.config/material-glass/liquid-glass.json` (falling back to `.json.example`) and `~/.local/state/material-glass/theme.json` so `mg-switcher` and `mg-overview` automatically match Quickshell's Dark (`liquid`) and Light (`frosted`) optics.

---

## 5. Socket Protocol & Diagnostics

- **Socket:** `$XDG_RUNTIME_DIR/mg-glass.sock` (`AF_UNIX`, `SOCK_STREAM`, mode `0600`, non-blocking on Wayfire's `wl_event_loop`).
- **Messages (newline-delimited JSON):**
  - Server -> Client on connect: `{"type":"hello","version":1}`
  - Client -> Server:
    - `{"type":"set_surface_cards","output":"eDP-1","namespace":"material-glass-popover","cards":[...]}`
    - `{"type":"clear_surface","output":"eDP-1","namespace":"material-glass-popover"}`
    - `{"type":"clear_all"}`
    - `{"type":"ping"}` -> `{"type":"pong"}`
- **Crash/reload safety:** On client socket EOF/hangup, `mg-glass` immediately removes all cards owned by that fd and damages their previous bounding boxes (zero ghost glass left behind).
- **Wayfire IPC status check:** Query method `mg-glass/status` on Wayfire's IPC socket to inspect `clients`, `attached_views`, `surfaces`, `glass_draws`, and `passes_with_glass`.
