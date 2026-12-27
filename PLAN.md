# PLAN: Hybrid Live Liquid Glass (`mg-glass` Wayfire Plugin + Quickshell UI)

> **Status:** Implemented (live on `mg-glass`, `mg-switcher`, `mg-overview`, and Quickshell `GlassBridge`; rollback tag: `checkpoint-pre-mg-glass`)
> **Goal:** Make Material Glass surfaces (`TopBar`, `Dock`, popovers, notification toasts, OSD, `mg-switcher`, `mg-overview`, and optionally `DesktopWidgets`) **genuinely live** to windows, video, and animations underneath — **preserving 100% of Quickshell's `liquid_glass.frag` optics** while keeping idle GPU cost at **0%** and avoiding `wlr-screencopy` self-capture feedback loops.

---

## 1. Why Hybrid (Not Pure Quickshell, Not Pure Wayfire)

| Approach | Optics | Idle GPU / Battery | Active 60 fps Video Underneath (Iris Xe @ 1080p) | Effort & Maintainability |
|---|---|---|---|---|
| **Current Quickshell (`ScreencopyView`, one-shot)** | Full `liquid_glass.frag` | **0%** | Static snapshot (must hide/flicker to recapture) | Done |
| **Live Quickshell (`ScreencopyView live: true`)** | **Broken** (hall-of-mirrors self-capture feedback loop) | **15–30%+ GPU, +3–6 W** (never idles) | Full-screen 1080p copy + mipmap + `MultiEffect` every frame | Unviable |
| **Pure Wayfire C++ shell (drop Quickshell)** | Full `liquid_glass.frag` | **0%** (damage-driven) | Cropped live GPU pass | Massive rewrite of ~13.5k lines of QML + D-Bus/tray/widgets + zero crash isolation |
| **Hybrid (`mg-glass` plugin + Quickshell UI)** | **Full `liquid_glass.frag`** | **0%** (damage-driven) | **~1.5 ms** (TopBar+Dock cropped @ 300 MHz) to **~5.7 ms** (+Settings @ 450 MHz) | **~800–1,200 lines C++** + thin QML bridge, full crash isolation |

### Hardware Benchmark Baseline (Measured on Mesa Intel Iris Xe ADL GT2, `1920×1080 @ 60 Hz, 1.25×`)

Measured directly with OpenGL hardware `GL_TIME_ELAPSED` queries running verbatim `quickshell/shaders/liquid_glass.frag` with `config/liquid-glass.json` defaults (`Dark: liquid, blurRadius=3`; `Light: frosted, blurRadius=2`):

- **At max turbo (`1200 MHz`):**
  - `TopBar (1920×43)`: `0.148 ms` | `Dock (750×88)`: `0.157 ms` | `ControlCenter (475×688)`: `0.601 ms` | `Settings (950×750)`: `1.253 ms` | `FullScreen (1920×1080)`: `3.247 ms`
  - Supporting passes: `glGenerateMipmap(1080p)` = `0.491 ms`, full Dual-Kawase (2-iter) = `0.581 ms`, cropped Dual-Kawase = `0.053–0.129 ms`.
  - Roughly **50% of `liquid_glass.frag` cost** at `blurRadius <= 4` comes from `faceFrost`'s 16-tap `pow()` golden-angle spiral (`0.601 ms` vs `0.298 ms` at `blur=0`).
- **At realistic 60 Hz frame-paced laptop clocks (`300–550 MHz`):**
  - `TopBar + Dock` (cropped Kawase, no full-screen mipmap): **1.51 ms** median (`300 MHz`)
  - `TopBar + Dock` (full 1080p mipmap + Kawase): **3.25 ms** median (`400 MHz`)
  - `TopBar + Dock + ControlCenter` (full): **6.15 ms** median (`300 MHz`)
  - `TopBar + Dock + Settings` (full): **5.74 ms** median (`450 MHz`)
- **Design implication:** **Never** run full-screen `1920×1080` blur or mipmap generation per frame when only small cards are visible. Cropping the backdrop capture + Dual-Kawase blur to each active card's bounding box (+ optical margin) cuts steady-state TopBar+Dock GPU time in half.

---

## 2. Target Architecture

```mermaid
flowchart LR
    subgraph Quickshell["Quickshell (UI, Services, Input, Springs)"]
        GC["GlassConfig + Theme"] --> GB["GlassBridge.qml (singleton)"]
        Cards["GlassCard.qml instances<br/>(transparent background;<br/>draws foreground text/icons only)"] --> GB
    end

    GB -- "Persistent UNIX socket<br/>/run/user/$UID/mg-glass.sock<br/>(zero process spawns, dirty-only)" --> Plugin

    subgraph Wayfire["Wayfire Compositor (libmg-glass.so)"]
        Plugin["mg-glass plugin<br/>(matches layer-shell namespaces)"] --> Hook["Transformer / render node<br/>attached to QS layer surfaces"]
        Hook --> Crop["Copy live underlying FB<br/>for card bbox + margin"]
        Crop --> Blur["Cropped Dual-Kawase blur<br/>(2-iter) + optional mip"]
        Blur --> Shader["GLES 3.00 ES port of<br/>liquid_glass.frag"]
        Shader --> Comp["Composite QS foreground<br/>text/icons cleanly on top"]
    end
```

### Responsibility Split

- **Quickshell keeps:**
  - All 16 UI modules (`TopBar`, `Dock`, `OverlayHost`, `ControlCenter`, `SettingsPopover`, `SpotlightOverlay`, `ClipboardPopover`, `CalendarNotifPopover`, `NotificationsPopover`, `WeatherPopover`, `SystemMenuPopover`, `DockContextMenu`, `NotificationToasts`, `OsdOverlay`, `DesktopWidgets`, `WallpaperLayer`).
  - All 8 services (`Theme`, `ShellState`, `GlassConfig`, `GlassPhysics`, `ShellConfig`, `WayfireService`, `SystemService`, `NotifService`).
  - Single source of truth for resolved uniforms (Dark↔Light crossfade via `Theme.lightProgress`, Material 3 tint blending, celestial `lightPos1`/`lightColor1`, hover pointer aim, press `GLOW` & held `LIGHT`, spring transforms).
  - Automatic fallback to the existing local Qt `ShaderEffect` + `LiquidGlassBackdrop` whenever `mg-glass` is not loaded or disconnected.
- **`mg-glass` Wayfire plugin owns:**
  - Listening on a lightweight UNIX domain socket (`$XDG_RUNTIME_DIR/mg-glass.sock`) integrated into Wayfire's `wl_event_loop` (non-blocking, zero extra threads).
  - Matching Quickshell layer-shell views by `WlrLayershell.namespace`:
    - `material-glass-bar` (`WlrLayer.Top`)
    - `material-glass-dock` (`WlrLayer.Top`)
    - `material-glass-popover` (`WlrLayer.Overlay`)
    - *(optional)* `material-glass-widget` (`WlrLayer.Bottom`)
  - Intercepting rendering right before each matched surface is composited onto the output framebuffer:
    1. Reads the **already-rendered pixels underneath** from the active `wf::render_target_t` framebuffer (zero scene re-rendering, zero self-capture).
    2. Expands capture/damage boxes by the optical reach margin (`ceil(max(mirrorReach, blurSigma * 2.5, bezelWidth))`).
    3. Runs cropped Dual-Kawase blur (`kawase_iterations = 2`) into a small reusable `wf::auxilliary_buffer_t` pool.
    4. Draws each registered card for that surface using the **GLES 3.00 ES port of `liquid_glass.frag`** (including exterior hairline, press halo, and optional analytical drop shadow).
    5. Lets Wayfire composite Quickshell's transparent foreground surface (text, icons, sliders, buttons) immediately on top.

---

## 3. Repository File Map (Planned Changes)

### New Files
- `glass/glass.cpp` — Wayfire plugin entry (`wf::per_output_plugin_t`), `wl_event_loop` UNIX socket server, layer-shell surface matcher, custom `wf::scene::view_2d_transformer_t` / render node with proper damage expansion.
- `glass/protocol.hpp` — Fixed binary (or compact newline-delimited JSON) message structs for surface/card state updates (`SET_SURFACE_CARDS`, `SET_GLOBALS`, `CLEAR_SURFACE`, `PING/HELLO`).
- `glass/shader.hpp`, `glass/shader.cpp` — GLES 3.00 ES port of `quickshell/shaders/liquid_glass.frag` + cropped Dual-Kawase downsample/upsample shaders + reusable FBO/texture pool.
- `scripts/build-glass.sh` — Builds & installs `~/.local/share/wayfire/plugins/libmg-glass.so` (mirrors `scripts/build-switcher.sh`, reusing `decor/.deps` headers).
- `quickshell/services/GlassBridge.qml` — Singleton managing persistent socket connection to `$XDG_RUNTIME_DIR/mg-glass.sock`, card registry, dirty-batching per frame, and `connected` fallback flag.
- `docs/wayfire-glass-plugin.md` — Plugin architecture, protocol, shader parity, and troubleshooting doc.

### Modified Files
- `quickshell/services/qmldir` — Register `singleton GlassBridge 1.0 GlassBridge.qml`.
- `quickshell/components/GlassCard.qml` — Add compositor-glass path when `GlassBridge.connected && root.liquidGlass`: suppress local `ShaderEffect` (keep foreground children & pointer/spring handlers), register/update card descriptor with `GlassBridge`.
- `quickshell/modules/TopBar.qml` — Pass `surfaceNamespace: "material-glass-bar"` to `GlassCard`; skip `LiquidGlassBackdrop` work when `GlassBridge.connected`.
- `quickshell/modules/Dock.qml` — Pass `surfaceNamespace: "material-glass-dock"`; bypass `ScreencopyView` capture & `_recapturing` opacity hide when `GlassBridge.connected`.
- `quickshell/modules/OverlayHost.qml` — Pass `surfaceNamespace: "material-glass-popover"`; bypass `ScreencopyView` capture, `revealDelay` wait (~42 ms faster popover opening!), and `_recapturing` flicker when `GlassBridge.connected`.
- `switcher/shader.{hpp,cpp}`, `switcher/switcher.cpp` — Replace the basic 21-tap disc blur panel with the shared live `liquid_glass` shader pass from `glass/shader.{hpp,cpp}` (removing the one-shot snapshot restriction).
- `overview/shader.{hpp,cpp}`, `overview/overview.cpp` — Upgrade workspace strip / chrome glass panels to the shared `liquid_glass` shader pass from `glass/shader.{hpp,cpp}`.
- `scripts/build-switcher.sh`, `scripts/build-overview.sh` — Compile against the shared `glass/shader.cpp` helper.
- `config/wayfire.ini` — Add `mg-glass` to `[core] plugins`.
- `install.sh` — Invoke `./scripts/build-glass.sh` during setup.
- `AGENTS.md`, `docs/INDEX.md`, `docs/liquid-glass-pipeline.md`, `docs/quickshell-components.md`, `docs/quickshell-modules.md` — Keep docs in sync.

---

## 4. Technical Details & Hard Problems to Solve Cleanly

### 4.1 Accessing the Live Underlying Framebuffer in Wayfire (`wlroots-0.19`)
- **Verify first in Phase 0:** Inspect Wayfire's built-in `blur` plugin API and `wf::scene::floating_inner_node_t` / `wf::render_target_t` headers in `decor/.deps/usr/include/wayfire/`.
- Wayfire's built-in `blur` plugin attaches a custom transformer node to a view, intercepts `render_pass` / `schedule_instructions`, expands incoming damage by blur radius, blits the current target framebuffer region into a scratch FBO (`glBlitFramebuffer` / `glCopyTexSubImage2D` or direct `wf::gles_texture_t` of target FB if non-default), runs blur, and draws into the target FB before invoking the child surface's render instruction.
- **Zero self-capture guarantee:** Because `mg-glass` runs strictly *before* the Quickshell view's own texture is drawn on top, the underlying framebuffer contains everything below that layer (`Background` + `Bottom` + `Workspace` toplevels, plus `Top` when rendering `Overlay`), and **never** contains the glass card itself.
- **GL state hygiene:** Save/restore `GL_FRAMEBUFFER_BINDING`, `GL_VIEWPORT`, `GL_SCISSOR_BOX`, `GL_SCISSOR_TEST`, `GL_BLEND`, `GL_BLEND_SRC_RGB/DST_RGB`, `GL_ACTIVE_TEXTURE`, and `GL_CURRENT_PROGRAM` around every GLES 3.00 ES pass inside `custom_gles_subpass` so Wayfire's own GLES 2 renderer state is never corrupted.

### 4.2 Damage Propagation & Exterior Reflection Capture (Critical for Live Mirror & Blur)
- `liquid_glass.frag` reads pixels **outside** each card's geometric bounds:
  - Curved 3-point mirror (`mirrorReach`, default `56 px`) reflects live elements sitting **outside** the card — e.g. the `TopBar` ticking clock pill sitting directly above the Calendar popover (`WlrLayer.Overlay` reflecting `WlrLayer.Top`).
  - Blur (`faceFrost` + Dual-Kawase) reads up to `~2.5 * blurSigma` beyond sampled coordinates, and bezel refraction pulls near edges.
- **Why naive per-card damage fails:** When the `TopBar` clock ticks (`20:27:49` -> `20:27:50`), its damage rect lies strictly **outside** the Calendar popover's bounding box. Checking only `damage & card_bbox` would never repaint the popover's top bezel, leaving a stale reflection (`20:27:46`).
- **Required two-way damage & capture rule (inside `schedule_instructions`, matching Wayfire's `blur` plugin pattern):**
  1. Let `margin = ceil(max(mirrorReach, bezelWidth, blurSigma * 2.5)) + 8` (~`64 px` at defaults).
  2. **Exterior-to-card propagation:** Check if incoming frame `damage` intersects `card_bbox.expanded(margin)`.
     - If it does (e.g. the clock pill ticks 20 px above the Calendar popover), compute the affected reflection region inside the card: `reflected_dirty = card_bbox.expanded(padPx) & ((damage & card_bbox.expanded(margin)).expanded(margin))`.
     - Add `reflected_dirty` to the card's glass redraw damage **and** to the Quickshell foreground surface's redraw damage (so foreground text like `"Sunday / December 27"` re-composites cleanly over the updated bezel reflection).
     - Notice we only need to redraw `reflected_dirty` (e.g. a small `~180×45 px` strip at the top of the popover when the clock ticks once/sec), **not** the entire card!
  3. **Card-to-exterior framebuffer validity:** Ensure the source capture rect `sample_bbox = redraw_region.expanded(margin)` (clamped to output bounds) has valid, up-to-date pixels in the underlying framebuffer (expanding underlying layer damage to `sample_bbox` where required by Wayfire's damage/swapchain model, just like Wayfire's `[blur]` plugin does).
  4. **Layer ordering note:** Because Wayfire renders `Background` -> `Bottom` -> `Workspace` -> `Top` (`TopBar`, `Dock`) -> `Overlay` (`OverlayHost` popovers/toasts/OSD), `OverlayHost` popovers **automatically** reflect live `TopBar` content (clock, tray, media, workspace pill) as well as live windows/video underneath. Neighboring cards inside the *same* layer-shell surface won't reflect each other's foreground text (which also prevents inter-card feedback loops).
- **Idle rule:** When no damage anywhere on the output intersects any active card's `card_bbox.expanded(margin)`, **0 GPU work runs**.

### 4.3 Porting `liquid_glass.frag` (GLSL 440 -> GLSL ES 3.00)
- Intel Iris Xe supports OpenGL ES 3.2 (`#version 300 es`), which natively supports `textureLod`, `inversesqrt`, `smoothstep`, `pow`, `exp`, and `std140` UBOs (or plain uniforms if simpler).
- **Important coordinate convention check:**
  - Quickshell (`liquid_glass.frag`) uses **Qt Y-down** UVs (`(0,0)` = top-left) and premultiplied Porter-Duff output.
  - Wayfire's GLES framebuffer textures are Y-flipped relative to logical screen coordinates (see `1.0 - uv.y` in `switcher/shader.cpp`). Handle the Y-flip cleanly inside `toTexUV()` in `glass/shader.cpp` so all SDF, normal, top-reflection, caustic, and pointer-aim math remains **identical line-for-line** to `quickshell/shaders/liquid_glass.frag`.
- **Default live-mode `faceFrost` optimization (preserves exact nonlinear `pow()` gamma optics):**
  - Do **not** replace `faceFrost` with plain linear Kawase (that would lose the nonlinear power-mean highlight/shadow weighting at `frostGamma = 1.4 / 0.8` and soften crisp `blurRadius = 2..3` glass).
  - Instead, make **adaptive golden-angle tap count** the default:
    - **8 taps** when `blurSigma <= 4.0` (matches Dark `3` / Light `2` defaults; ~35–40% faster total shader with virtually identical optics).
    - **12 taps** when `4.0 < blurSigma <= 12.0` (avoids wide-radius stippling while still saving ~25%).
    - Keep an optional config flag (`highQualityFrost` / 16-tap override) for pixel-peeping over 1 px high-contrast terminal text.
  - Precompute the spiral offsets `(dx, dy)` and Gaussian weights `w` into `const vec3` tables (since `r*r / (sigma*sigma)` cancels `sigmaPx` out — zero visual tradeoff, bit-for-bit identical output).
  - Apply the same adaptive tap + `const vec3` table cleanup to fallback `quickshell/shaders/liquid_glass.frag` so both paths stay in sync.

### 4.4 Quickshell <-> Wayfire Sync Protocol (`GlassBridge`)
- **Transport:** Persistent `AF_UNIX` `SOCK_STREAM` (or `SOCK_SEQPACKET`) at `$XDG_RUNTIME_DIR/mg-glass.sock` created by `mg-glass` on plugin init.
  - Check whether Quickshell's `Quickshell.Io.Socket` supports persistent client connections in this installed Quickshell version; if not, keep a tiny 40-line persistent Python/C helper process (`bin/wf-glass-bridge`) piped via `Process` stdin/stdout — still **zero per-frame process spawns**.
- **Payload per surface (`output_name`, `namespace`, `cards[]`):**
  - Only sent when a card is added/removed, moves/resizes, animates a spring, updates hover/press glow, or changes `GlassConfig`/`Theme`.
  - Each card entry includes:
    - `id` (uint32)
    - `rect` (`x, y, w, h` in logical output coordinates, post-transform!)
    - `opacity`, `radius`, `squircleSmooth`, `padPx`, `barMode`
    - Resolved uniform vectors matching `liquid_glass.frag` (`tintColor`, `modeParams`, `faceTone`, `faceBend`, `faceLight`, `frostParams`, `liquidLight`, `liquidExtra`, `mirrorParams`, `aimParams`, `pressGlow`, `pressLight`, `lightTint`, `accentRim`, plus shadow params if Wayfire draws the exterior shadow).
- **Minimizing 1-frame animation lag:**
  - When a `GlassCard` is settled (TopBar, open popovers, resting Dock, toasts, OSD), card rects don't move -> **0 frames of lag, pixel-locked**.
  - During spring reveals (`bouncyReveal`) or dock slide:
    - **Phase 1–3:** Push updated card rect + opacity immediately on each `FrameAnimation` tick before Qt swaps, keeping reveals crisp (~130 ms) so any occasional 1-frame offset is invisible.
    - **Phase 4 (polish, if any lag is visible):** Sync card geometry updates with a lightweight `seq` / Wayland commit or apply the slide/scale transform inside `mg-glass`'s Wayfire transformer so glass + foreground move atomically on the exact same vsync.
- **Disconnect / crash resilience:**
  - If Quickshell reloads or crashes, the socket EOF fires immediately in `mg-glass`, which clears all cards for that client and damages the affected regions (zero ghost glass left behind!).
  - If `mg-glass` isn't loaded, `GlassBridge.connected === false` and Quickshell automatically uses its current local `ShaderEffect` + `LiquidGlassBackdrop`.

### 4.5 Fractional Scaling (`1.25×`) & Multi-Monitor Support
- Identify target output by `ShellScreen.name` (e.g. `eDP-1`) matching `wf::output_t::to_string()`.
- All card rects and sizes are transmitted in **logical output pixels** (`1536×864` on `1920×1080 @ 1.25×`), alongside `dpr = output_scale`. `mg-glass` projects vertices using Wayfire's `wf::gles::render_target_orthographic_projection(target)` and maps UVs using `target.geometry` + `target.scale`.

---

## 5. Phased Implementation Roadmap

### Phase 0: Wayfire API & Quickshell Socket Reconnaissance
- Inspect `decor/.deps/usr/include/wayfire/` for:
  - How Wayfire 0.9/0.10 exposes the underlying framebuffer to a view transformer (check `view-transform.hpp`, `scene-render.hpp`, `opengl.hpp`, and Wayfire's `blur` plugin pattern).
  - Whether Wayfire's GLES context supports `#version 300 es` (`glGetString(GL_SHADING_LANGUAGE_VERSION)` inside Wayfire) and `GL_READ_FRAMEBUFFER` / `glBlitFramebuffer`.
- Verify whether installed Quickshell has `Quickshell.Io.Socket` client support (or decide on a persistent `Process` bridge).
- **Exit criteria:** Confirmed exact C++ transformer hook + GLES 3.00 ES compile check + transport choice.

### Phase 1: Minimal `mg-glass` Skeleton + Build Script
- Create `scripts/build-glass.sh` and `glass/{glass.cpp,protocol.hpp,shader.hpp,shader.cpp}`.
- Register `mg-glass` plugin, open `$XDG_RUNTIME_DIR/mg-glass.sock` on Wayfire's `wl_event_loop`, match layer-shell views by `namespace` (`material-glass-bar`, `material-glass-dock`, `material-glass-popover`).
- Prove end-to-end framebuffer sampling + cropped Dual-Kawase blur behind a single test rect (e.g., `TopBar`), verifying **zero self-capture** and **0% idle GPU** when nothing moves underneath.
- **Exit criteria:** Live frosted blur updates at 60 fps over a moving window/video behind `TopBar` with zero flicker or Wayfire GL errors.

### Phase 2: Full GLES 3.00 ES Port of `liquid_glass.frag`
- Port every stage of `quickshell/shaders/liquid_glass.frag` into `glass/shader.cpp` with exact uniform parity:
  - Analytic Apple squircle SDF + `barMode`
  - Exterior `faceHairline` + press halo
  - Quarter-lens bezel refraction (`tabProfile`) + smooth-corner `fieldSDF`
  - Gamma-weighted `faceFrost` (defaulting to adaptive 8-tap for `blurSigma <= 4.0` / 12-tap for `<= 12.0` with precomputed `const vec3` kernel tables + optional 16-tap override) + 7-tap spectral chromatic dispersion
  - Quadratic luminance tone curve + chroma-damped saturation + 1px double-sided edge blend + luminance-preserving tint + adaptive scrim
  - Both lighting branches (`faceFinish` + surrounding color spill, and Bilal's kit `liquid` lighting: `topDim`, 3-band inner shading, heightfield Fresnel, directional `rimLine`, curved 3-point `MIRROR`, warm caustic, Glisse `bezelShine`)
  - Universal press `GLOW` & held white `LIGHT`, Material 3 `accentRim`, and debug `step` modes (`0..5, 9`).
- Verify visual side-by-side parity against current Quickshell `liquid_glass.frag` across Dark (`liquid`), Light (`frosted`), `hybrid`, and `clear` modes.
- **Exit criteria:** Indistinguishable optical match to Quickshell's current shader, now reacting live to moving content underneath.

### Phase 3: `GlassBridge.qml` & Quickshell Integration
- Implement `quickshell/services/GlassBridge.qml` and register in `quickshell/services/qmldir`.
- Update `GlassCard.qml` to publish active cards to `GlassBridge` and hide its local `ShaderEffect` when `GlassBridge.connected` is true (keeping local fallback intact when disconnected).
- Update `TopBar.qml`, `Dock.qml`, and `OverlayHost.qml` to skip `ScreencopyView` capture and `_recapturing` opacity hides when `GlassBridge.connected`.
- Verify all surfaces:
  - `TopBar` (barMode, clock/pill hover glow)
  - `Dock` (auto-hide reveal, icon hover/magnify, width resize)
  - `OverlayHost` popovers (`ControlCenter`, `SettingsPopover`, `SpotlightOverlay`, `ClipboardPopover`, `CalendarNotifPopover`, `NotificationsPopover`, `WeatherPopover`, `SystemMenuPopover`, `DockContextMenu`), `NotificationToasts`, and `OsdOverlay`.
- **Exit criteria:** Every shell surface renders live over 60 fps video/scrolling; instant popover open (no 42 ms capture delay); Quickshell hot-reload cleans up cleanly with zero orphan glass rects.

### Phase 4: Polish, Sync Tuning & Optimization
- Test fast animations (Dock auto-hide slide, bouncy popover reveal, elastic gel pull) for any 1-frame foreground/glass misalignment; tighten synchronization if noticeable.
- Benchmark live GPU utilization & power draw (`intel_gpu_top` / `act_freq` / powercap) on idle desktop vs. 60 fps YouTube/mpv video behind Dock & popovers, verifying the adaptive 8/12-tap `faceFrost` default vs. 16-tap override over both video and 1 px terminal text.
- Handle edge cases: monitor hotplug, scale change, lock screen (`hyprlock`), fullscreen windows, `ShellState.liquidGlassEnabled` toggle.
- **Exit criteria:** Locked 60 fps during video + animations, ~0% GPU at idle, zero visual glitches on hot-reload or mode switch.

### Phase 5: Unify `mg-switcher` & `mg-overview`
- Share `glass/shader.{hpp,cpp}` across `switcher/` and `overview/` (and update `scripts/build-switcher.sh` / `scripts/build-overview.sh` accordingly).
- Upgrade `mg-switcher`'s floating panel from `FROSTED_PANEL_FRAG_SRC` (one-shot 21-tap disc blur) to the full live `liquid_glass` shader pass reading live desktop content underneath, synced with `config/liquid-glass.json` + `theme.json`.
- Upgrade `mg-overview`'s glass panels/chrome to the same shared `liquid_glass` optics.
- **Exit criteria:** Alt+Tab (`mg-switcher`) and Overview (`mg-overview`) match Quickshell's exact Liquid Glass optics (squircle, quarter-lens bezel refraction, dispersion, curved mirror, lighting) and react live to underlying windows/video at 60 fps.

### Phase 6: Documentation & Install Integration
- Add `mg-glass` to `config/wayfire.ini` and `scripts/build-glass.sh` to `install.sh`.
- Write `docs/wayfire-glass-plugin.md` and update `AGENTS.md`, `docs/INDEX.md`, `docs/liquid-glass-pipeline.md`, `docs/quickshell-components.md`, and `docs/quickshell-modules.md`.

---

## 6. Verification Checklist (When Implemented)

1. **Idle power test:** Static desktop with TopBar + Dock visible -> `mg-glass` render pass count = `0/sec`, GPU at `300 MHz` idle.
2. **Live motion & exterior reflection test:**
   - Play 60 fps video or drag a colorful window behind TopBar, Dock, ControlCenter, Settings, NotificationToasts, and OSD -> bezel refraction, dispersion, and 56px curved mirror react smoothly at 60 fps with zero self-capture smearing or edge streaks.
   - Open the **Calendar popover** right below the `TopBar` clock with seconds enabled -> verify the top bezel reflection inside the popover ticks live in lockstep with the clock pill (`20:27:49` -> `20:27:50` -> `20:27:51`) even though the clock is strictly outside the popover's bounding box.
3. **Visual parity test:** Toggle Dark (`liquid`) ↔ Light (`frosted`), drag Settings sliders (`bezelWidth`, `refraction`, `dispersion`, `blurRadius`, `mirror`), test hover pointer specular and click press `GLOW` -> live hot-reload matches current Quickshell optics.
4. **Crash / reload safety test:** Kill/restart Quickshell (`qs`) -> glass rects vanish immediately on socket close and reappear cleanly on reconnect without affecting Wayfire or open apps.
5. **Fallback test:** Remove `mg-glass` from `wayfire.ini` -> Quickshell automatically falls back to local `LiquidGlassBackdrop` + `ShaderEffect` with no broken visuals.
6. **Switcher & Overview parity test:** Open Alt+Tab (`mg-switcher`) and Overview (`mg-overview`) over 60 fps video/windows -> floating glass panels render with full live Liquid Glass optics (squircle, bezel refraction, dispersion, mirror, lighting) matching Quickshell in both Dark and Light modes.
