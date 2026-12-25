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

Core surface container rendering either the live Qt 6 `liquid_glass.frag.qsb` optical `ShaderEffect` + `RectangularShadow`, or a classic translucent frosted `Rectangle` fallback when `liquidGlass` is off or backdrop isn't ready.

### Properties

| Property | Type | Default | Description |
|---|---|---|---|
| `elevated` | `bool` | `false` | When `surface == ""`, selects `"popover"` preset & `Theme.glassElevated` fallback |
| `widgetSurface` | `bool` | `false` | When `surface == ""`, selects `"widget"` preset & `Theme.glassWidgetBg` fallback |
| `borderAlpha` | `real` | `0.22` | Border alpha for fallback `Rectangle` only |
| `showSpecular` | `bool` | `true` | Top 1px specular sheen gradient for fallback `Rectangle` only |
| `radius` | `real` | `Theme.radiusLg` (`22`) | Corner radius (ignored when `barMode: true`) |
| `color` | `color` | `widgetSurface ? glassWidgetBg : (elevated ? glassElevated : glassBg)` | Fallback background fill color |
| `backdrop` | `var` | `null` | `LiquidGlassBackdrop` instance providing `sharpSource`, `blurredSource`, `ready`, `screenW`, `screenH` |
| `liquidGlass` | `bool` | `ShellState.liquidGlassEnabled` | Master toggle for shader vs fallback |
| `barMode` | `bool` | `false` | Flat full-width top bar mode (disables SDF rounding, shadow, dark edge, specular line) |
| `surface` | `string` | `""` | Explicit override key in `liquid-glass.json` `surfaces` (`"bar"`, `"dock"`, `"popover"`, `"widget"`) |
| `windowOffsetX` | `real` | `0` | Parent window's left offset on screen (added to `mapToItem(null, 0, 0).x` for UV alignment) |
| `windowOffsetY` | `real` | `0` | Parent window's top offset on screen (added to `mapToItem(null, 0, 0).y` for UV alignment) |
| `surfaceName` | `readonly string` | Auto-resolved | `surface` if non-empty, else `barMode ? "bar" : (widgetSurface ? "widget" : (elevated ? "popover" : "dock"))` |
| `useShader` | `readonly bool` | `liquidGlass && backdrop !== null && backdrop.ready` | Switches between shader path and fallback |

### Visual Stack
1. **`RectangularShadow` (`z: -2`)** — visible when `useShader && !barMode && _shadowFactor > 0.01`. Uses `radius`, `blur: Math.max(2, _shadowExpand)`, `offset: Qt.vector2d(_effectiveShadowPosition.x, -_effectiveShadowPosition.y)` (negates Y to convert WebGL Y-up to Qt Y-down), `color: rgba(0, 0, 0, clamp(shadowFactor/100 * 0.95, 0, 0.85))`. When `_timeOfDayEnabled && _timeOfDayDynamicShadow && !barMode`, `_effectiveShadowPosition` is computed per-card via `GlassConfig.computeDynamicShadow(...)` from the card's screen center and active celestial lights; otherwise falls back to `_shadowPosition`.
2. **`ShaderEffect` (`id: glassShader`, `z: -1`)** — visible when `useShader`. `blending: true`, loads `../shaders/liquid_glass.frag.qsb`. Binds every uniform listed in [liquid-glass-pipeline.md](liquid-glass-pipeline.md#2-uniform-buffer--sampler-reference).
   - **Unit conversions & tint blending performed in `GlassCard`:**
     - `_tintColor`: blends `30%` of `GlassConfig.tintFor(surfaceName)` RGB with `70%` of `Theme.m3SurfaceContainer` RGB while preserving `GlassConfig`'s alpha, so Liquid Glass cards smoothly reflect the active Material 3 surface hue.
     - `fresnelHardness`, `fresnelFactor`, `glareHardness`, `glareFactor`, `glareConvergence`, `glareOppositeFactor`, `darkEdgeFactor`, `darkEdgeFade`, `darkEdgeRange`, `darkEdgeLighting`, `shadowFactor`: divided by `100.0`.
     - `glareAngleRad`: `_glareAngle * Math.PI / 180.0`.
     - `shadowPosition`: bound to `root._effectiveShadowPosition` so self-refracted inner shadows match the exterior `RectangularShadow`.
     - `lightPos1`, `lightPos2`: bound directly to `GlassConfig.lightPos1` / `GlassConfig.lightPos2`.
     - `lightColor1`, `lightColor2`: pack `GlassConfig.lightColor1/2.xyz` with per-surface `_timeOfDayColorStrength` (in `lightColor1.w`) and `_timeOfDayEnabled ? 1.0 : 0.0` (in `lightColor2.w`).
     - `envRimParams`: `(_envRimEnabled ? 1 : 0, _envRimStrength, _envRimSampleRadius, _envRimSaturation)`.
     - `hemiParams`: `(_hemiEnabled ? 1 : 0, _hemiSkyStrength, _hemiGroundDarken, _hemiAccentRimStrength)`.
     - `accentColor`: `(Theme.accent.r, Theme.accent.g, Theme.accent.b, _pointerSurfaceBloom)`.
     - `pointerState`: `(_pointerX, _pointerY, _pointerEnabled ? _pointerAlpha * _pointerStrength : 0, _pointerRadius)` driven by a passive `HoverHandler` (`blocking: false`, `_pointerAlpha` animated `220ms OutCubic` while holding the last exit coordinates during fade-out, never intercepting child `MouseArea`s or controls).
     - `blurEdge`: `_blurEdge ? 1.0 : 0.0`.
     - `hasBackdrop`: `(backdrop && backdrop.ready) ? 1.0 : 0.0`.
     - `barMode`: `barMode ? 1.0 : 0.0`.
     - `cornerHorizontal` / `cornerVertical`: precomputed via `GlassConfig.buildSmoothCorners(...)` (zeroed when `barMode: true`).
3. **Fallback `Rectangle` (`z: -1`)** — visible when `!useShader`. Solid `color`, `radius: barMode ? 0 : radius`, `1px` white border with `borderAlpha`, plus optional horizontal top gradient specular highlight (`0.0 -> 0.22 -> 0.34 -> 0.22 -> 0.0`).

### Screen Coordinate Tracking
`updateScreenCoords()` calls `root.mapToItem(null, 0, 0)` and adds `windowOffsetX`/`windowOffsetY` to compute `_mappedX`/`_mappedY` -> `uvRect`. Re-runs on changes to `x`, `y`, `width`, `height`, `windowOffsetX`, `windowOffsetY`, `visible` (via `Qt.callLater`), `Component.onCompleted` (via `Qt.callLater`), plus `Connections` watching `parent` (`x`/`y`/`width`/`height`), `parent.parent` (`x`/`y`/`width`/`height`), and `Window.window` (`width`/`height`) so right-anchored columns and Wayland layer surfaces always sync accurate screen UVs after compositor configure.

> **Pitfall:** Because `uvRect` depends on `mapToItem(null, 0, 0)` + `windowOffsetX/Y`, any `PanelWindow` that is not full-screen (like `Dock.qml` or `DesktopWidgets.qml` with margins) **must** pass `windowOffsetX`/`windowOffsetY` or the refracted wallpaper/screencopy will be misaligned.

---

## 2. `LiquidGlassBackdrop` (`quickshell/components/LiquidGlassBackdrop.qml`)

Offscreen full-screen texture producer feeding both sharp and pre-blurred `ShaderEffectSource` textures into `GlassCard`. Has `width: 0; height: 0; visible: true` (actual content is hidden via `hideSource: true`).

### Properties & Signals

| Member | Kind | Type | Default | Description |
|---|---|---|---|---|
| `targetScreen` | property | `var` | `null` | `ShellScreen` to capture/size against (falls back to `Quickshell.screens[0]`) |
| `useScreencopy` | property | `bool` | `false` | `false`: static wallpaper `Image` only (used by `TopBar`, `DesktopWidgets`). `true`: live DMABUF `ScreencopyView` layered over wallpaper (used by `Dock`, `OverlayHost`). |
| `blurStrength` | property | `real` | `clamp(GlassConfig.blurRadius / 20.0, 0, 1)` | Drives `MultiEffect.blur` |
| `blurMax` | property | `int` | `24` | `MultiEffect.blurMax` |
| `saturationBoost` | property | `real` | `0.16` | `MultiEffect.saturation` |
| `effectiveScreen` | readonly | `var` | `targetScreen \|\| screens[0]` | Active screen |
| `screenW` / `screenH` | readonly | `real` | `1536` / `864` fallback | Logical screen size |
| `screenDpr` | readonly | `real` | `max(1.0, Screen.devicePixelRatio \|\| 1.0)` | Output device pixel ratio (`QtQuick.Window` `Screen`) |
| `textureW` / `textureH` | readonly | `int` | `max(64, round(screenW/H * screenDpr))` | Native physical pixel FBO dimensions for `sharpSrc` and `blurSrc` |
| `sharpSource` | readonly alias | `ShaderEffectSource` | `sharpSrc` | Unblurred native-resolution backdrop texture (`binding = 1` / `bgTex`) |
| `blurredSource` | readonly alias | `ShaderEffectSource` | `blurSrc` | `MultiEffect`-blurred native-resolution backdrop texture (`binding = 2` / `blurredBgTex`) |
| `ready` | readonly | `bool` | `(useScreencopy && scView.hasContent) \|\| (wpImg.status === Image.Ready)` | Enables `GlassCard` shader |
| `captured()` | signal | — | — | Emitted after capture completes (or immediately for static mode) |

### Offscreen Pipeline
```text
rawBackdrop (screenW x screenH logical)
  ├─ wpImg (Image: file://ShellState.currentWallpaper, PreserveAspectCrop, async, cached, smooth, mipmap)
  └─ scView (ScreencopyView: visible when useScreencopy && hasContent, live: false, paintCursor: false)
        │
        ▼
   sharpSrc (ShaderEffectSource, hideSource: true, live: false, textureSize: textureW x textureH)
        │
        ├─► bgTex (binding 1)
        └─► blurFx (MultiEffect: screenW x screenH, blur, blurMax, saturationBoost, autoPaddingEnabled: false)
              │
              ▼
         blurSrc (ShaderEffectSource, hideSource: true, live: false, textureSize: textureW x textureH)
              │
              └─► blurredBgTex (binding 2)
```

### `capture()` Handshake & Timers
- **When `!useScreencopy`:** calls `refreshWallpaperTextures()` and emits `captured()` immediately.
- **When `useScreencopy`:**
  1. Sets `sharpSrc.live = true; blurSrc.live = true`.
  2. Restarts `startCaptureTimer` (`16ms`) -> calls `scView.captureFrame()`.
  3. Restarts `captureFreezeTimer` (`95ms`) -> calls `sharpSrc.scheduleUpdate(); blurSrc.scheduleUpdate(); sharpSrc.live = false; blurSrc.live = false; root.captured();`.
- **Other timers:**
  - `wpRefreshDelay` (`80ms`): triggered by `ShellState.onCurrentWallpaperChanged`.
  - `textureResizeRefresh` (`60ms`): triggered by `onTextureWChanged` / `onTextureHChanged` (e.g., startup DPR negotiation or display scale/mode change); re-runs `capture()` when `useScreencopy && scView.hasContent`, otherwise calls `refreshWallpaperTextures()`.
  - `blurRefreshTimer` (`24ms`): triggered by `GlassConfig.onBlurRadiusChanged`, wallpaper load, or `scView.onHasContentChanged`.

> **Design Note:** `ScreencopyView` stays frozen (`live: false`) except during the ~95ms latch window inside `capture()`, preventing GPU churn and eliminating feedback loops where a popover/dock would refract itself.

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
| `muted` | property | `bool` | `false` (dims fill to translucent white `0.22` at `0.55` opacity) |
| `moved(real newValue)` | signal | — | Fired on click, drag, or wheel |
| `iconClicked()` | signal | — | Fired on press when `mouse.x < 34` |

### Behavior & Layout
- `implicitWidth: 220`, `implicitHeight: 34`.
- Rounded track (`rgba(0.03,0.04,0.07,0.22)`, 1px white border `0.14`).
- Animated fill pill (`90ms OutCubic`) with circular white thumb knob at its right edge.
- Leading icon switches to dark `#0e1118` when `norm > 0.18 && !muted`.
- Right percentage label (`Math.round(value * 100) + "%"`) switches to dark `#0e1118` when `norm > 0.84 && !muted`.
- Mouse wheel steps by `±0.05` clamped to `[minValue, maxValue]`.
- Drag starts updating only when `mouse.x >= 26` (protects icon click zone `< 34`).

---

## 5. `CircularGauge` (`quickshell/components/CircularGauge.qml`)

2D `Canvas` ring gauge (used in `DesktopWidgets.qml` for CPU, RAM, Weekly Antigravity Quota, and BAT/CHG).

### Properties

| Property | Type | Default |
|---|---|---|
| `value` | `real` | `0.0` (`0.0..1.0`) |
| `label` | `string` | `"CPU"` |
| `showLabel` | `bool` | `true` (hides bottom label and collapses height when `false`) |
| `valueText` | `string` | `Math.round(value * 100) + "%"` |
| `icon` | `string` | `"memory"` |
| `ringColor` | `color` | `Theme.accent` |
| `ringSize` | `int` | `58` |
| `markerValue` | `real` | `-1.0` (optional `0..1` radial pace/target tick mark; `< 0` disables) |

- `implicitWidth: ringSize + 8`, `implicitHeight: (showLabel && label !== "") ? (ringSize + 24) : ringSize`.
- Smoothly animates `animatedValue` (`480ms OutCubic`), repainting `ringCanvas` on `animatedValue`, `ringColor`, or `markerValue` changes.
- Starts arc at `-PI/2` (12 o'clock), clamps visual sweep to `[0.02, 1.0]`, `lineWidth: 5`, `lineCap: "round"`.
- Track color: `rgba(255, 255, 255, 0.10)`. When `markerValue >= 0`, draws a radial white tick (`1.6px`) over a dark backing (`3.2px`) spanning `r ± 3.2px`.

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
