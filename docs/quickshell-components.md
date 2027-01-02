# Quickshell Components (`quickshell/components/`)

All 7 reusable QML components are registered in `quickshell/components/qmldir` (`module components`) and imported via `import "../components"`.

Related docs:
- [INDEX.md](INDEX.md) — Master file map
- [liquid-glass-pipeline.md](liquid-glass-pipeline.md) — Detailed shader math & uniform reference
- [quickshell-services.md](quickshell-services.md) — `GlassConfig`, `Theme`, `ShellState`
- [quickshell-modules.md](quickshell-modules.md) — Module consumers

---

## `qmldir` Registration
```
module components
GlassCard 1.0 GlassCard.qml
LiquidGlassBackdrop 1.0 LiquidGlassBackdrop.qml
MaterialIcon 1.0 MaterialIcon.qml
PillSlider 1.0 PillSlider.qml
CircularGauge 1.0 CircularGauge.qml
FedoraLogo 1.0 FedoraLogo.qml
MarqueeText 1.0 MarqueeText.qml
```

---

## 1. `GlassCard` (`quickshell/components/GlassCard.qml`)

Core surface container rendering either via the live Wayfire `mg-glass` compositor plugin (`useCompositorGlass: true` when `GlassBridge.connected` — transparent Qt surface with foreground text/icons composited over live compositor Liquid Glass + drop shadow), the local Qt 6 `liquid_glass.frag.qsb` `ShaderEffect` + `RectangularShadow` fallback when `mg-glass` is disconnected, or a classic translucent frosted `Rectangle` fallback when `liquidGlass` is off or backdrop isn't ready.

### Properties

| Property | Type | Default | Description |
|---|---|---|---|
| `elevated` | `bool` | `false` | Selects `Theme.glassElevated` fallback `Rectangle` fill color |
| `widgetSurface` | `bool` | `false` | Selects `Theme.glassWidgetBg` fallback `Rectangle` fill color |
| `borderAlpha` | `real` | `0.22` | Border alpha for fallback `Rectangle` only |
| `showSpecular` | `bool` | `true` | Top 1px specular sheen gradient for fallback `Rectangle` only |
| `radius` | `real` | `Theme.radiusLg` (`22`) | Corner radius (ignored when `barMode: true`) |
| `color` | `color` | `widgetSurface ? glassWidgetBg : (elevated ? glassElevated : glassBg)` | Fallback background fill color |
| `backdrop` | `var` | `null` | `LiquidGlassBackdrop` instance providing `sharpSource`, `blurredSource`, `ready`, `screenW`, `screenH` |
| `liquidGlass` | `bool` | `ShellState.liquidGlassEnabled` | Master toggle for shader vs fallback |
| `barMode` | `bool` | `false` | Flat full-width top bar mode (disables SDF rounding, shadow, dark edge, specular line; passes `backdrop.captureH` to shader when backdrop uses `cropHeight > 0`) |
| `windowOffsetX` | `real` | `0` | Parent window's left offset on screen (added to `mapToItem(null, 0, 0).x` for UV alignment) |
| `windowOffsetY` | `real` | `0` | Parent window's top offset on screen (added to `mapToItem(null, 0, 0).y` for UV alignment) |
| `surfaceNamespace` | `string` | `""` | Optional layer-shell namespace override for `GlassBridge` (defaults to `backdrop.surfaceNamespace`) |
| `useCompositorGlass` | `readonly bool` | `liquidGlass && GlassBridge.connected && _resolvedSurfaceNs !== ""` | Routes rendering to Wayfire `mg-glass` (suppresses local `ShaderEffect` & `RectangularShadow`) |
| `_isRendered` | `readonly bool` | `root.visible && root.opacity > 0.001` | Gates `HoverHandler`, dynamic shadow math, and `updateScreenCoords()` when card is hidden |
| `useShader` | `readonly bool` | `liquidGlass && !useCompositorGlass && backdrop !== null && backdrop.ready` | Switches between local Qt shader fallback and `Rectangle` fallback |

### Visual Stack
1. **`RectangularShadow` (`z: -2`)** — visible when `useShader && !barMode && _shadowFactor > 0.01`. Uses `radius`, `blur: Math.max(2, _shadowExpand)`, `offset: Qt.vector2d(_effectiveShadowPosition.x, -_effectiveShadowPosition.y)` (negates Y to convert WebGL Y-up to Qt Y-down), `color: rgba(0, 0, 0, clamp(shadowFactor/100 * 0.95, 0, 0.85))` (using the mode-blended `_shadowFactor`). When `_timeOfDayEnabled && _timeOfDayDynamicShadow && !barMode`, `_effectiveShadowPosition` is computed per-card via `GlassConfig.computeDynamicShadow(...)` from the card's screen center and active celestial lights; otherwise falls back to `_shadowPosition`.
2. **`ShaderEffect` (`id: glassShader`, `z: -1`)** — visible when `useShader`. `blending: true`, loads `../shaders/liquid_glass.frag.qsb`. Binds every uniform listed in [liquid-glass-pipeline.md](liquid-glass-pipeline.md#2-uniform-buffer--sampler-reference).
   - **Dual-mode blending, thin-surface bevel safeguard & unit conversions performed in `GlassCard`:**
     - Every numeric optical parameter (and `shadowPosition`) smoothly interpolates between global `GlassConfig.valForMode("dark", ...)` and `GlassConfig.valForMode("light", ...)` using `Theme.lightProgress` (`_lp`, `450ms InOutCubic`). Boolean toggles use `GlassConfig.valForMode(Theme.effectiveMode, ...)`.
     - **Automatic thin-surface bevel & rim clamping:** `_bezelLimitDim = barMode ? max(2, height) : max(2, min(width, height))`, `_effectiveRefThickness = min(_refThickness, max(4.0, _bezelLimitDim * 0.38))`, `_bezelScale = (_refThickness > 0.5) ? (_effectiveRefThickness / _refThickness) : 1.0`, `_effectiveRefDistance = _refDistance * _bezelScale`, and `_rimRangeScale = sqrt(clamp(_bezelLimitDim / 110.0, 0.55, 1.0))` (applied to `fresnelRange` and `glareRange`). Keeps thin surfaces (`34px` `TopBar`, `54px` `OsdOverlay`, `58px` `Dock`) crisp without washing bright rim highlights across the interior while larger cards use global values verbatim. Also re-syncs `_mappedX`/`_mappedY` on `scale` changes so pop-in scale animations settle with exact refraction UVs.
     - `_tintColor`: interpolates between dark mode (`45% _darkBaseTint + 55% Theme.m3SurfaceContainer`, alpha `_darkBaseTint.a`) and light mode (`45% _lightBaseTint + 55% Theme.m3SurfaceContainer`, alpha `_lightBaseTint.a`) using `Theme.lightProgress` (`_lp`).
     - **`tintColor` uniform invariant:** Passed to `ShaderEffect` as `readonly property vector4d tintColor` (straight un-premultiplied RGBA), **NOT** `property color` — Qt 6 `ShaderEffect` automatically premultiplies `property color` uniforms by alpha, which would turn translucent light white tints into dark grey and invert `lightTintMix` in `liquid_glass.frag`.
     - `fresnelHardness`, `fresnelFactor`, `glareHardness`, `glareFactor`, `glareConvergence`, `glareOppositeFactor`, `darkEdgeFactor`, `darkEdgeFade`, `darkEdgeRange`, `darkEdgeLighting`, `shadowFactor`: divided by `100.0`.
     - `glareAngleRad`: `_glareAngle * Math.PI / 180.0`.
     - `shadowPosition`: bound to `root._effectiveShadowPosition` so self-refracted inner shadows match the exterior `RectangularShadow`.
     - `lightPos1`, `lightPos2`: bound directly to `GlassConfig.lightPos1` / `GlassConfig.lightPos2`.
     - `lightColor1`, `lightColor2`: pack `GlassConfig.lightColor1/2.xyz` with global `_timeOfDayColorStrength` (in `lightColor1.w`) and `_timeOfDayEnabled ? 1.0 : 0.0` (in `lightColor2.w`).
     - `envRimParams`: `(_envRimEnabled ? 1 : 0, _envRimStrength, _envRimSampleRadius, _envRimSaturation)`.
     - `hemiParams`: `(_hemiEnabled ? 1 : 0, _hemiSkyStrength, _hemiGroundDarken, _hemiAccentRimStrength)`.
     - `accentColor`: `(Theme.accent.r, Theme.accent.g, Theme.accent.b, _pointerSurfaceBloom)`.
     - `pointerState`: `(_pointerX, _pointerY, _pointerEnabled ? _pointerAlpha * _pointerStrength : 0, _pointerRadius)` driven by a passive `HoverHandler` (`blocking: false`, `_pointerAlpha` animated `220ms OutCubic` while holding the last exit coordinates during fade-out, never intercepting child `MouseArea`s or controls).
     - `blurEdge`: `_blurEdge ? 1.0 : 0.0`.
     - `hasBackdrop`: `(backdrop && backdrop.ready) ? 1.0 : 0.0`.
     - `barMode`: `barMode ? ((backdrop && backdrop.cropHeight > 0 && !backdrop.useScreencopy) ? backdrop.captureH : 1.0) : 0.0`.
     - `cornerHorizontal` / `cornerVertical`: precomputed via `GlassConfig.buildSmoothCorners(...)` (zeroed when `barMode: true`).
3. **Fallback `Rectangle` (`z: -1`)** — visible when `!useShader`. Solid `color`, `radius: barMode ? 0 : radius`, `1px` `Theme.glassBorder` border, plus optional horizontal top gradient specular highlight using `Theme.specularTop` (`0.0 -> 0.75a -> 1.0a -> 0.75a -> 0.0`).

### Screen Coordinate Tracking
`updateScreenCoords()` early-returns when `!root.visible`; otherwise calls `root.mapToItem(null, 0, 0)` and adds `windowOffsetX`/`windowOffsetY` to compute `_mappedX`/`_mappedY` -> `uvRect`. Re-runs on changes to `x`, `y`, `width`, `height`, `windowOffsetX`, `windowOffsetY`, `visible` (via `Qt.callLater`), `Component.onCompleted` (via `Qt.callLater`), plus `Connections` watching `parent` (`x`/`y`/`width`/`height`), `parent.parent` (`x`/`y`/`width`/`height`), and `Window.window` (`width`/`height`) so right-anchored columns and Wayland layer surfaces always sync accurate screen UVs after compositor configure.

> **Pitfall:** Because `uvRect` depends on `mapToItem(null, 0, 0)` + `windowOffsetX/Y`, any `PanelWindow` that is not full-screen (like `Dock.qml` or `DesktopWidgets.qml` with margins) **must** pass `windowOffsetX`/`windowOffsetY` or the refracted wallpaper/screencopy will be misaligned.

---

## 2. `LiquidGlassBackdrop` (`quickshell/components/LiquidGlassBackdrop.qml`)

Offscreen full-screen texture producer feeding both sharp and pre-blurred `ShaderEffectSource` textures into `GlassCard`. Has `width: 0; height: 0; visible: true` (actual content is hidden via `hideSource: true`).

### Properties & Signals

| Member | Kind | Type | Default | Description |
|---|---|---|---|---|
| `targetScreen` | property | `var` | `null` | `ShellScreen` to capture/size against (falls back to `Quickshell.screens[0]`) |
| `useScreencopy` | property | `bool` | `false` | `false`: static wallpaper `Image` only (used by `TopBar`, `DesktopWidgets`). `true`: live DMABUF `ScreencopyView` layered over wallpaper (used by `Dock`, `OverlayHost`). |
| `surfaceNamespace` | property | `string` | `""` | Layer-shell namespace of the owning `PanelWindow` (`material-glass-{bar,dock,popover,widget}`), consumed by `GlassCard` -> `GlassBridge`. |
| `suspended` | property | `bool` | `false` | Bound to `GlassBridge.connected`; skips `ScreencopyView` and offscreen `MultiEffect` FBO updates while `mg-glass` is active, restoring immediately on disconnect. |
| `cropHeight` | property | `real` | `0` | Optional top-strip logical crop height for static wallpaper backdrops at full 1:1 native DPR (e.g., `128` for `TopBar`; `0` = full screen) |
| `blurStrength` | property | `real` | `clamp(_effectiveBlurRadius / 20.0, 0, 1)` | Drives `MultiEffect.blur`; smoothly blends global dark vs light `blurRadius` from `GlassConfig` via `Theme.lightProgress` |
| `blurMax` | property | `int` | `24` | `MultiEffect.blurMax` |
| `saturationBoost` | property | `real` | `0.16` | `MultiEffect.saturation` |
| `effectiveScreen` | readonly | `var` | `targetScreen \|\| screens[0]` | Active screen |
| `screenW` / `screenH` | readonly | `real` | `1536` / `864` fallback | Logical screen size |
| `captureH` | readonly | `real` | `(cropHeight > 0 && !useScreencopy) ? clamp(cropHeight, 64, screenH) : screenH` | Logical offscreen FBO height |
| `screenDpr` | readonly | `real` | `max(1.0, Screen.devicePixelRatio \|\| 1.0)` | Output device pixel ratio (`QtQuick.Window` `Screen`) |
| `textureW` / `textureH` | readonly | `int` | `max(64, round(screenW/captureH * screenDpr))` | Native 1:1 physical pixel FBO dimensions for `sharpSrc` and `blurSrc` |
| `sharpSource` | readonly alias | `ShaderEffectSource` | `sharpSrc` | Unblurred native-resolution backdrop texture (`binding = 1` / `bgTex`) |
| `blurredSource` | readonly alias | `ShaderEffectSource` | `blurSrc` | `MultiEffect`-blurred native-resolution backdrop texture (`binding = 2` / `blurredBgTex`) |
| `ready` | readonly | `bool` | `(useScreencopy && scView.hasContent) \|\| (wpImgA.status === Image.Ready) \|\| (wpImgB.status === Image.Ready)` | Enables `GlassCard` shader |
| `captured()` | signal | — | — | Emitted after capture completes (or immediately for static mode) |

### Offscreen Pipeline
```text
rawBackdrop (screenW x captureH logical; clips wpImgA/wpImgB when captureH < screenH)
  ├─ wpImgA / wpImgB (dual-slot Image crossfade: 650ms InOutCubic, PreserveAspectCrop, async, cached, smooth, mipmap; visible only when !useScreencopy || !scView.hasContent)
  └─ scView (ScreencopyView: visible when useScreencopy && hasContent, live: false, paintCursor: false)
        │
        ▼
   sharpSrc (ShaderEffectSource, hideSource: true, live: false, textureSize: textureW x textureH)
        │
        ├─► bgTex (binding 1)
        └─► blurFx (MultiEffect: screenW x captureH, blur, blurMax, saturationBoost, autoPaddingEnabled: false)
              │
              ▼
         blurSrc (ShaderEffectSource, hideSource: true, live: false, textureSize: textureW x textureH)
              │
              └─► blurredBgTex (binding 2)
```

### `capture(deferMs)` Handshake & Timers
- **When `!useScreencopy`:** calls `refreshWallpaperTextures()` and emits `captured()` immediately.
- **When `useScreencopy`:**
  1. Sets `_capturing = true; sharpSrc.live = true; blurSrc.live = true`.
  2. If `deferMs > 0` (e.g., `16ms` when switching between already-open popovers), starts `startCaptureTimer` (`deferMs`) -> calls `scView.captureFrame()`. Otherwise (`deferMs = 0` from idle) calls `scView.captureFrame()` **immediately**.
  3. Starts `fastLatchTimer` (`deferMs + 42ms`): if `scView.hasContent`, calls `_finishCapture()` (schedules updates, freezes `live = false`, emits `captured()`).
  4. Starts `captureFreezeTimer` (`deferMs + 95ms`): hard fallback calling `_finishCapture()`.
- **Other timers:**
  - `wpFadeAnim` (`650ms InOutCubic`): when `ShellState.currentWallpaper` changes in static wallpaper mode, loads the new image into the inactive `wpImgA`/`wpImgB` slot, enables `sharpSrc.live = true; blurSrc.live = true` (`_wpTransitioning = true`) for the duration of the crossfade, then calls `refreshWallpaperTextures()` (keeping both FBOs live for `60ms` via `postFadeFreezeTimer` so Qt 6 always renders `rawBackdrop -> sharpSrc -> blurFx -> blurSrc` in sequence before freezing) and flushes any queued wallpaper change. Rapid toggles back to `_displayedWp` while decoding cleanly cancel `_loadingWpSlot`.
  - `wpRefreshDelay` (`80ms`): triggered by `ShellState.onCurrentWallpaperChanged` or `Theme.onEffectiveModeChanged` on static backdrops (skipped on `useScreencopy` backdrops once `scView.hasContent` is true).
  - `postFadeFreezeTimer` (`60ms`) & `blurFreezeTimer` (`80ms`): freeze `sharpSrc.live` / `blurSrc.live` back to `false` after `refreshWallpaperTextures()`, `onBlurStrengthChanged`, `Theme.onEffectiveModeChanged`, or `GlassConfig.onRevisionChanged` settle.
  - `textureResizeRefresh` (`60ms`): triggered by `onTextureWChanged` / `onTextureHChanged` (e.g., startup DPR negotiation or display scale/mode change); re-runs `capture()` when `useScreencopy && scView.hasContent`, otherwise calls `refreshWallpaperTextures()`.
  - `blurRefreshTimer` (`24ms`): schedules `blurSrc.scheduleUpdate()` after `sharpSrc` refreshes.

> **Design Note:** `ScreencopyView` stays frozen (`live: false`) except during the brief ~42ms latch window inside `capture()`, preventing GPU churn and eliminating feedback loops where a popover/dock would refract itself.

---

## 3. `MaterialIcon` (`quickshell/components/MaterialIcon.qml`)

Thin `Text` wrapper for `Material Symbols Rounded` ligature glyphs.

| Property | Type | Default |
|---|---|---|
| `icon` | `string` | `""` (bound to `text`) |
| `size` | `int` | `18` (`font.pixelSize`) |
| `filled` | `bool` | `false` (`Font.DemiBold` if true, else `Font.Normal`) |

Uses `Theme.fontIcon`, `color: Theme.textPrimary`, centered alignment, `renderType: Text.NativeRendering`.

---

## 4. `PillSlider` (`quickshell/components/PillSlider.qml`)

Interactive capsule slider (used in `ControlCenter.qml` for Sound and Display).

### Properties & Signals

| Member | Kind | Type | Default |
|---|---|---|---|
| `value` | property | `real` | `0.5` |
| `minValue` / `maxValue` | property | `real` | `0.0` / `1.0` |
| `icon` | property | `string` | `"volume_up"` |
| `label` | property | `string` | `""` (declared, not rendered) |
| `fillColor` | property | `color` | `Theme.accent` |
| `muted` | property | `bool` | `false` (dims fill to `Theme.switchTrackOff` at `0.55` opacity) |
| `activeFillFg` | readonly | `color` | `(fillColor === Theme.accent) ? Theme.accentFg : Theme.statusFg` |
| `moved(real newValue)` | signal | — | Fired on click, drag, or wheel |
| `iconClicked()` | signal | — | Fired on press when `mouse.x < 34` |

### Behavior & Layout
- `implicitWidth: 220`, `implicitHeight: 34`.
- Rounded track (`Theme.trackBg`, 1px `Theme.trackBorder`).
- Animated fill pill (`90ms OutCubic`) with circular white thumb knob (`1px Theme.glassBorder` in light mode) at its right edge.
- Leading icon uses `activeFillFg` when `norm > 0.18 && !muted`, else `Theme.textPrimary`.
- Right percentage label (`Math.round(value * 100) + "%"`) uses `activeFillFg` when `norm > 0.84 && !muted`, else `Theme.textSecondary`.
- Mouse wheel steps by `±0.05` clamped to `[minValue, maxValue]`.
- Drag starts updating only when `mouse.x >= 26` (protects icon click zone `< 34`).

---

## 5. `CircularGauge` (`quickshell/components/CircularGauge.qml`)

GPU vector `QtQuick.Shapes` (`Shape.CurveRenderer`) ring gauge (used in `DesktopWidgets.qml` for CPU, RAM, Antigravity Quota weekly + thin 5h inner ring, and CPU Temperature) — zero CPU 2D `Canvas` rasterization or texture uploads.

### Properties

| Property | Type | Default |
|---|---|---|
| `value` | `real` | `0.0` (`0.0..1.0`) |
| `label` | `string` | `"CPU"` |
| `showLabel` | `bool` | `true` (hides bottom label and collapses height when `false`) |
| `valueText` | `string` | `Math.round(value * 100) + "%"` (when `""`, hides the center text and centers an enlarged `20px` icon) |
| `icon` | `string` | `"memory"` |
| `ringColor` | `color` | `Theme.accent` |
| `ringSize` | `int` | `58` |
| `markerValue` | `real` | `-1.0` (optional `0..1` radial pace/target tick mark; `< 0` disables) |
| `innerValue` | `real` | `-1.0` (optional `0..1` thin concentric inner ring with no extra text; `< 0` disables) |
| `innerRingColor` | `color` | `ringColor` (active stroke color for the optional inner ring) |
| `innerStrokeWidth` | `real` | `2.2` (stroke width of the optional inner ring) |

- `implicitWidth: ringSize + 8`, `implicitHeight: (showLabel && label !== "") ? (ringSize + 24) : ringSize`.
- Smoothly animates `animatedValue` and `animatedInnerValue` (`480ms OutCubic`), driving reactive `PathAngleArc` sweeps directly on the GPU.
- Outer ring starts at `-90°` (12 o'clock), clamps visual sweep to `[0.02, 1.0]`, `strokeWidth: 5`, `ShapePath.RoundCap`, track color `m3OnSurface` at alpha `0.14` (light) / `0.10` (dark).
- When `innerValue >= 0`, enables an inner concentric `Shape` (`CurveRenderer`) at `_innerRadius = max(4, _radius - 5.4)` with track color `m3OnSurface` at alpha `0.10` (light) / `0.08` (dark), `strokeWidth: innerStrokeWidth`, `ShapePath.RoundCap`, and transparent active stroke when `animatedInnerValue <= 0.001` (otherwise clamped to `[0.02, 1.0]`).
- When `markerValue >= 0`, enables a radial tick `Shape` (`CurveRenderer`) drawing a `Theme.textPrimary` tick (`1.6px`) over a mode-aware backing (`white 0.78` light / `black 0.48` dark, `3.2px`) spanning `_markerInnerR` (`_radius - 2.3` when `innerValue >= 0` to clear the inner ring, else `_radius - 3.2`) to `_radius + 3.2`.

---

## 6. `FedoraLogo` (`quickshell/components/FedoraLogo.qml`)

Vector `QtQuick.Shapes` (`Shape.CurveRenderer`) Fedora logomark whose droplet badge dynamically adapts to `Theme.accent` while preserving the crisp white inner `"f"` glyph. Used in `TopBar.qml` (`size: 17`) and `SystemMenuPopover.qml` (`size: 26`).

### Properties

| Property | Type | Default | Description |
|---|---|---|---|
| `size` | `real` | `17` | Width & height (`implicitWidth`/`implicitHeight`) |
| `badgeColor` | `color` | `Qt.hsla(Theme.accent.hslHue, min(1, sat*1.08), min(0.60, lit*0.84), 1.0)` | Outer droplet fill; clamps lightness `<= 0.60` so the white `"f"` stays legible on light Material 3 tones |
| `glyphColor` | `color` | `"#fafafa"` | Inner infinity-`"f"` glyph color |

- Renders the two official Fedora logomark SVG paths via `PathSvg` normalized from raw bounds `(26.3168, 106.8782, 45.086×45.086)` onto `[0..width, 0..height]`. Smoothly tracks `Theme.accent`'s `450ms` `ColorAnimation` on the GPU without SVG re-rasterization.

---

## 6b. `AntigravityLogo` (`quickshell/components/AntigravityLogo.qml`)

Adaptive GPU vector Antigravity symbol (`QtQuick.Shapes`, `Shape.CurveRenderer`) modeled after `FedoraLogo.qml`, dynamically shifting with the Material 3 system accent across dark and light modes.

| Property | Type | Default | Description |
|---|---|---|---|
| `size` | `real` | `17` | Width & height (`implicitWidth`/`implicitHeight`) |
| `baseColor` | `color` | `Theme.accent` | Input Material 3 theme color (overridden by `IslandOrb` for `m3Tertiary` / `m3Error` states) |
| `logoColor` | `color` | HSL-tuned from `baseColor` | Saturation-boosted (`×1.12`) fill with dark/light lightness bounds (`>= 0.64` dark, `<= 0.48` light) and safe achromatic hue clamping |

- Renders the official one-color Antigravity SVG path via `PathSvg` scaled from `207×207` onto `[0..width, 0..height]`.

---

## 7. `MarqueeText` (`quickshell/components/MarqueeText.qml`)

Single-line text component that stays static when short and engages a seamless horizontal marquee ticker loop with soft `MultiEffect` edge fades when `text` exceeds `maxChars` or the item's pixel `width`. Used in `DesktopWidgets.qml` for the Now Playing track title (`maxChars: 12`) and artist (`maxChars: 15`).

### Properties & Functions

| Member | Kind | Type | Default | Description |
|---|---|---|---|---|
| `text` | property | `string` | `""` | Plain text string rendered (`Text.PlainText`) |
| `maxChars` | property | `int` | `0` | Character count threshold above which marquee scrolling starts (`0` = pixel-width overflow only) |
| `fontFamily` | property | `string` | `Theme.fontSans` | Font family |
| `fontPixelSize` | property | `int` | `13` | Font pixel size |
| `fontWeight` | property | `int` | `Font.Normal` | Font weight |
| `color` | property | `color` | `Theme.textPrimary` | Text color |
| `gap` | property | `real` | `32` | Horizontal gap (px) between the end of the primary copy and the repeated copy |
| `speedPxPerSec` | property | `real` | `28` | Linear scroll speed in px/s |
| `pauseMs` | property | `int` | `1800` | Rest pause (ms) at `scrollOffset = 0` before each scroll cycle |
| `fadeWidth` | property | `real` | `10` | Horizontal edge fade width (px) applied via `MultiEffect` alpha mask while scrolling |
| `active` | property | `bool` | `true` | Gate to pause animation when hidden (e.g. `ShellState.widgetsVisible`) |
| `shouldScroll` | readonly | `bool` | — | `width > 0 && text.length > 0 && ((maxChars > 0 && text.length > maxChars) \|\| primaryText.implicitWidth > width + 1)` |
| `stride` | readonly | `real` | — | `max(primaryText.implicitWidth + gap, width + 4)` (guarantees repeated copy never peeks while paused) |
| `scrollDuration` | readonly | `int` | — | `max(1200, round(stride / max(10, speedPxPerSec) * 1000))` |
| `scrollOffset` | property | `real` | `0` | Animated horizontal pixel offset (`0 -> stride -> 0`) |
| `leftFadeFactor` | readonly | `real` | — | Ramps `0 -> 1 -> 0` over `fadeWidth` px at the start/end of each loop so the leading edge stays crisp at rest |
| `resetScroll()` | function | — | — | Stops `marqueeAnim`, resets `scrollOffset = 0`, and restarts if `shouldScroll && active`; queued via `Qt.callLater` on `text`, `shouldScroll`, `active`, or `stride` changes |

- **Zero overhead when static:** `viewport.layer.enabled`, `fadeMask.layer.enabled`, `secondaryText.visible`, and `marqueeAnim.running` are all disabled when `!shouldScroll`.
- **Layout note:** Because `implicitWidth` tracks `primaryText.implicitWidth`, consumers inside a `RowLayout`/`ColumnLayout` should set `Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: 0` so long strings do not push sibling items.

---

## 9. Dynamic Island Components

- **`IslandOrb.qml`:** Static system-themed `AntigravityLogo` indicator (`size`, `stateName`: `"thinking"` | `"tool"` | `"needs_input"` | `"error"` | `"done"` | `"idle"`, `active`, `surfaceFg`). Tracks the Material 3 system accent (`m3Primary`, shifting to `m3Tertiary` on input requests and `m3Error` on failure) and crossfades to `check_circle` on `"done"` with zero idle animation cost.
- **`IslandFauxVisualizer.qml`:** Compact 4-bar punchy faux audio visualizer (`20x20` footprint, `1.6px` bars with `2.4px` gaps); runs a `FrameAnimation` only while playing, springs down to `1.6px` circular dots staggered `30ms` left-to-right on pause, and handles direct click-to-toggle with `SpringDriver` press squish.
- **`IslandProgressBar.qml`:** M3 progress bar (`value`, `indeterminate`, `barWidth`, `barHeight`, `glintSeq`) with `GlassPhysics.sliderThumb` fill spring, sweeping completion glint, and sliding indeterminate capsule when no checklist exists.
- **`IslandCircularProgress.qml`:** Compact `18x18` circular M3 progress indicator (`value`, `indeterminate`, `working`, `size`, `strokeWidth`, `trackColor`, `fillColor`) keeping the compact pill's right slot identical in size (`20x20`) across Media and Antigravity activities. When `indeterminate` (no checklist), hides the ring and renders a full-size breathing dot while `working` (settling calmly when idle/waiting/error); when a checklist is active (`!indeterminate`), blooms the determinate progress ring around the dot as it smoothly springs down inside the ring, and tucks the dot away smoothly when not working.
- **`IslandAudioProgress.qml`:** Expanded 48-bar real CAVA audio visualizer + scrubbable progress bar (`progress`, `playing`, `canSeek`, `spectrum`, `spectrumActive`, `seekRequested(fraction)`). Colors bars left-to-right with `m3Primary` and smooth fractional blending at the exact playhead bar, lifts `+2px` with ghost hover tint when seeking, and collapses to staggered `3px` dots while paused.

---

## 10. `MediaArtImage` (`quickshell/components/MediaArtImage.qml`)

Resilient album art container used inside `ClippingRectangle` across `DesktopWidgets.qml`, `ControlCenter.qml`, `DynamicIslandBar.qml`, and `DynamicIslandExpanded.qml`.

| Property | Type | Default | Description |
|---|---|---|---|
| `artUrl` | `string` | `""` | Target MPRIS `trackArtUrl` |
| `fallbackIcon` | `string` | `"album"` | `MaterialIcon` shown whenever `!ready` (empty URL, loading, or error) |
| `iconSize` | `int` | `24` | Fallback icon size (px) |
| `iconColor` | `color` | `Theme.accent` | Fallback icon color |
| `pixelSize` | `int` | `96` | Logical size hint scaled by `Screen.devicePixelRatio` for `Image.sourceSize` |
| `crispSmall` | `bool` | `false` | Disables `smooth`/`mipmap` for sharp small Dynamic Island thumbnails |
| `ready` | `readonly bool` | — | `true` only when `artImg.status === Image.Ready && _activeSource !== ""` |

- Loads asynchronously and automatically retries up to 3 times with exponential backoff (`600ms`, `1200ms`, `2400ms`, clearing `source` and bypassing cache on retry) if an `https://` artwork fetch transiently enters `Image.Error`.
