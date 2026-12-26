# Liquid Glass Optical Pipeline

End-to-end reference for the Qt 6 **Liquid Glass** fragment shader (`quickshell/shaders/liquid_glass.frag`), ported from [liquid-glass-studio](https://github.com/iyinchao/liquid-glass-studio).

Related docs:
- [config-and-state.md](config-and-state.md) — `config/liquid-glass.json` schema & defaults
- [quickshell-services.md](quickshell-services.md) — `GlassConfig.qml` live-reload & G2 corner math
- [quickshell-components.md](quickshell-components.md) — `GlassCard.qml` & `LiquidGlassBackdrop.qml`
- [architecture-and-lifecycle.md](architecture-and-lifecycle.md) — `scripts/build-shaders.sh`

---

## 1. Data Flow

```text
config/liquid-glass.json (symlinked to ~/.config/material-glass/liquid-glass.json)
  │  (FileView watchChanges + 60ms debounce)
  ▼
GlassConfig.qml (singleton; resolves global Dark/Light profiles + Apple G2 corner cubics)
  │
  ▼
GlassCard.qml (computes uvRect from mapToItem + windowOffset, normalizes %/deg units)
  │                               ▲
  │                               │ sharpSource (binding 1) + blurredSource (binding 2)
  │                               │
  │                      LiquidGlassBackdrop.qml (wallpaper Image ± ScreencopyView -> MultiEffect)
  ▼
ShaderEffect -> quickshell/shaders/liquid_glass.frag.qsb
  (compiled from liquid_glass.frag via ./scripts/build-shaders.sh)
```

---

## 2. Uniform Buffer & Sampler Reference

GLSL version: `#version 440`.
Inputs: `layout(location = 0) in vec2 qt_TexCoord0`. Output: `layout(location = 0) out vec4 fragColor`.

### `layout(std140, binding = 0) uniform buf` (exact declaration order)

| # | Name | GLSL Type | QML Binding (`GlassCard.qml`) | Units / Range | Purpose |
|---|---|---|---|---|---|
| 1 | `qt_Matrix` | `mat4` | (Qt built-in) | — | Model-view-projection matrix |
| 2 | `qt_Opacity` | `float` | (Qt built-in) | `0..1` | Item opacity multiplier |
| 3 | `cornerRadius` | `float` | `root.radius` | px | Base corner radius (clamped `<= min(halfSize.x, halfSize.y)`) |
| 4 | `refThickness` | `float` | `root._effectiveRefThickness` | px (`1..80`, auto-capped `<= max(4, minDim * 0.38)`) | Curved bevel thickness (floored at `0.5`) |
| 5 | `refDistance` | `float` | `root._effectiveRefDistance` | UV scale (`0..0.2`, scaled by `_bezelScale`) | Refraction UV displacement multiplier |
| 6 | `itemSize` | `vec2` | `Qt.size(max(2, w), max(2, h))` | px | Surface logical size |
| 7 | `screenSize` | `vec2` | `Qt.size(_scrW, _scrH)` | px | Screen logical size (used for `aspectFix` & blur texel step) |
| 8 | `uvRect` | `vec4` | `(x0/W, y0/H, x1/W, y1/H)` | `0..1` UV | Surface bounding box inside screen backdrop |
| 9 | `tintColor` | `vec4` | `Qt.vector4d(_tintColor.r, g, b, a)` (straight RGBA blended between Dark & Light `GlassConfig` profiles — must be `vector4d`, not `property color`, to avoid Qt 6 premultiplication) | RGBA `0..1` | Glass tint color |
| 10 | `cornerHorizontal` | `vec4` | `_smoothCorners.horizontal` | `(b, c, d, extent)` | Apple G2 top-edge cubic transition parameters |
| 11 | `cornerVertical` | `vec4` | `_smoothCorners.vertical` | `(b, c, d, extent)` | Apple G2 side-edge cubic transition parameters |
| 12 | `refFactor` | `float` | `root._refFactor` | IOR (`1..4`) | Index of refraction (floored at `1.001`) |
| 13 | `refDispersion` | `float` | `root._refDispersion` | `0..50` | Chromatic RGB dispersion factor |
| 14 | `blurRadius` | `float` | `root._blurRadius` | px (`0..200`) | Variable-radius disk blur (`diskRadius = mix(clamp(r*0.55, 0, 6), clamp(r*0.65, 0, 40), blurTexMix)`) |
| 15 | `blurEdge` | `float` | `_blurEdge ? 1.0 : 0.0` | `0` or `1` | `1`: blur entire glass; `0`: ramp blur from edge via `nmerged/effThickness` |
| 16 | `fresnelRange` | `float` | `root._refFresnelRange` | `0..100` | Fresnel rim width |
| 17 | `fresnelHardness` | `float` | `_refFresnelHardness / 100.0` | `0..1` | Fresnel offset term |
| 18 | `fresnelFactor` | `float` | `_refFresnelFactor / 100.0` | `0..1` | Fresnel intensity |
| 19 | `glareRange` | `float` | `root._glareRange` | `0..100` | Specular glare rim width |
| 20 | `glareHardness` | `float` | `_glareHardness / 100.0` | `0..1` | Specular glare offset term |
| 21 | `glareFactor` | `float` | `_glareFactor / 100.0` | `0..1.2` | Specular glare intensity |
| 22 | `glareConvergence` | `float` | `_glareConvergence / 100.0` | `0..1` | Angular falloff power (`0.1 + c * 2.0`) |
| 23 | `glareOppositeFactor` | `float` | `_glareOppositeFactor / 100.0` | `0..1` | Far-side glare multiplier |
| 24 | `glareAngleRad` | `float` | `_glareAngle * PI / 180.0` | radians | Light/dark-edge direction (WebGL Y-up) |
| 25 | `darkEdgeWidth` | `float` | `root._darkEdgeWidth` | px (`0..10`) | Post-glare dark rim stroke width |
| 26 | `darkEdgeFactor` | `float` | `_darkEdgeFactor / 100.0` | `0..1` | Dark rim opacity |
| 27 | `darkEdgeSoftness` | `float` | `root._darkEdgeSoftness` | px (`0..5`) | Dark rim radial softness (floored at `0.5 / dpr`) |
| 28 | `darkEdgeFade` | `float` | `_darkEdgeFade / 100.0` | `0..1` | Angular fade fraction of `darkEdgeRange` |
| 29 | `darkEdgeRange` | `float` | `_darkEdgeRange / 100.0` | `0..1` | Perimeter coverage fraction |
| 30 | `darkEdgeLighting` | `float` | `_darkEdgeLighting / 100.0` | `0..1` | Blend: `0` = perimeter arc phase, `1` = physical normal phase |
| 31 | `adaptiveScrim` | `float` | `root._adaptiveScrim` | `0..1` | Extra darkening over bright background luminance |
| 32 | `shadowPosition` | `vec2` | `root._effectiveShadowPosition` (from `GlassConfig.shadowPosForMode(...)` ± `computeDynamicShadow`) | px (Y-up) | Self-refracted inner shadow offset |
| 33 | `shadowFactor` | `float` | `_shadowFactor / 100.0` | `0..1` | Self-refracted inner shadow weight |
| 34 | `shadowExpand` | `float` | `root._shadowExpand` | px (`2..100`) | Exponential shadow falloff width |
| 35 | `hasBackdrop` | `float` | `(backdrop && backdrop.ready) ? 1 : 0` | `0` or `1` | Enables backdrop sampling vs solid tint fallback |
| 36 | `barMode` | `float` | `barMode ? (backdrop.cropHeight > 0 ? captureH : 1.0) : 0.0` | `0`, `1`, or `>= 64` (crop px) | Flat top-bar SDF (`sdf = -(p.y + halfSize.y)`, `normal = (0, -1)`); skips shadow & dark edge; values `> 1.5` encode top-strip cropped backdrop logical height (`texScaleY = screenSize.y / cropH`) |
| 37 | `stepMode` | `float` | `root._step` | `0..9` | Debug visualization step (`9` = final output) |
| 38 | `dpr` | `float` | `max(1.0, Screen.devicePixelRatio)` | `>= 1.0` | Device pixel ratio for `darkEdge` AA & minimum softness |
| 39 | `lightPos1` | `vec4` | `GlassConfig.lightPos1` | `(uvX, uvY, weight, zElev)` | Primary screen-space celestial light (Sun by day, Moon by night; Qt screen UV, intensity weight, virtual Z height in screen-heights) |
| 40 | `lightPos2` | `vec4` | `GlassConfig.lightPos2` | `(uvX, uvY, weight, zElev)` | Secondary screen-space light (opposing celestial body during dawn/dusk twilight, or soft opposing sky/horizon fill) |
| 41 | `lightColor1` | `vec4` | `(GlassConfig.lightColor1.xyz, _timeOfDayColorStrength)` | `(r, g, b, strength)` | Primary light RGB color temperature + global tint `colorStrength` (`0..1`) in `.a` |
| 42 | `lightColor2` | `vec4` | `(GlassConfig.lightColor2.xyz, _timeOfDayEnabled ? 1 : 0)` | `(r, g, b, mode)` | Secondary light RGB color temperature + `lightMode` (`0` = static `glareAngleRad`, `1` = positional time-of-day lighting) in `.a` |
| 43 | `envRimParams` | `vec4` | `(_envRimEnabled ? 1 : 0, _envRimStrength, _envRimSampleRadius, _envRimSaturation)` | `(0/1, 0..1.5, 4..80 px, 0..2.5)` | Backdrop-driven IBL rim bounce controls |
| 44 | `hemiParams` | `vec4` | `(_hemiEnabled ? 1 : 0, _hemiSkyStrength, _hemiGroundDarken, _hemiAccentRimStrength)` | `(0/1, 0..1, 0..0.6, 0..1)` | Sky-to-ground hemisphere gradient & Material 3 accent rim controls |
| 45 | `accentColor` | `vec4` | `(Theme.accent.r, Theme.accent.g, Theme.accent.b, _pointerSurfaceBloom)` | `(r, g, b, 0..0.5)` | Material 3 `Theme.accent` RGB for hemisphere/pointer rim + `pointerSurfaceBloom` in `.a` |
| 46 | `pointerState` | `vec4` | `(_pointerX, _pointerY, _pointerEnabled ? _pointerAlpha * _pointerStrength : 0, _pointerRadius)` | `(px, px, 0..1.5, 40..500 px)` | Passive `HoverHandler` local cursor coords (Qt top-left px), animated intensity, and Gaussian falloff radius |

### Samplers

| Binding | Name | QML Binding | Purpose |
|---|---|---|---|
| `binding = 1` | `bgTex` | `backdrop.sharpSource` | Unblurred screen/wallpaper backdrop |
| `binding = 2` | `blurredBgTex` | `backdrop.blurredSource` | Pre-blurred backdrop (falls back to `bgTex` if `.a <= 0.05`) |

### Shader Constants
- `PI = 3.14159265359`
- `N_R = 0.98`, `N_G = 1.0`, `N_B = 1.02` (RGB dispersion index offsets)
- `NORM_SCALE = 1.414213562` (`sqrt(2)`, matches `liquid-glass-studio`)

---

## 3. Shader Pipeline Stages

1. **Coordinate Normalization:**
   Converts `qt_TexCoord0` (top-left Y-down) into WebGL Y-up centered pixels:
   `p = vec2((uv.x - 0.5) * safeSize.x, (0.5 - uv.y) * safeSize.y)`.
   This makes `glareAngle`, `darkEdge`, and `shadowPosition` match `liquid-glass-studio` 1:1.

2. **Apple G2 Continuous Rounded Rectangle SDF (`continuousRoundedRectSDF`) & Straight-Edge / Interior Fast-Paths:**
   - Computes exact `maxRimReach` across active bevel/Fresnel/glare/IBL/hemisphere/pointer-rim/dark-edge effects (`0.006 * (1 + hardness) * R^2` for range bands).
   - **Exact straight-edge fast-path:** When `dxEdge >= 0 && dyEdge >= 0 && (dStraight + 1.0) < dCornerBox && abs(dxEdge - dyEdge) > 1.0`, evaluates `sdf = -dStraight` and analytic axis-aligned `normal` directly without calling `continuousRoundedRectSDF` or finite-difference `getSurfaceNormal`.
   - Near corners, evaluates `continuousRoundedRectSDF` (8-segment coarse search + up to 10 Newton-Raphson iterations with bisection fallback).
   - `barMode > 0.5` bypasses SDF and uses `sdf = -(p.y + halfSize.y)`, `normal = (0, -1)`; values `> 1.5` also scale backdrop Y UVs by `safeScreen.y / cropH` for top-cropped `TopBar` backdrops at full native DPR.
   - `shapeAlpha = isBar ? 1.0 : (1.0 - smoothstep(-0.75, 0.75, sdf))`. Early-out if `<= 0.001` **before** calling `getSurfaceNormal`.
   - `getSurfaceNormal` (central finite difference `eps = 0.5px`) only runs for corner pixels when `stepInt <= 4 || nmerged < maxRimReach`; deep interior pixels (`nmerged >= maxRimReach`) skip `getSurfaceNormal`, Snell's law, Fresnel, Glare, IBL, Hemisphere, Pointer Rim, and Dark Edge entirely.

3. **Snell's Law Curved Bezel Refraction:**
   - `nmerged = max(-sdf, 0.0)` (distance inside shape edge).
   - Only evaluated when `nmerged < effThickness` (`edgeFactor = 0.0` in interior):
     - `x_R_ratio = 1.0 - nmerged / effThickness`.
     - `thetaI = asin(clamp(x_R_ratio^2, -1, 1))`.
     - `thetaT = asin(clamp(sin(thetaI) / max(refFactor, 1.001), -1, 1))`.
     - `edgeFactor = -tan(thetaT - thetaI)`.
   - `uvOffset = -vec2(normal.x, -normal.y) * NORM_SCALE * edgeFactor * refDistance * vec2(H/W, 1.0)`.

4. **Variable-Radius Frosted Blur (`sampleFrosted`) & Chromatic Dispersion (`sampleDispersion`):**
   - `sampleFrosted`: returns `bgTex` directly when `radiusPx <= 0.05`. Otherwise samples `blurredBgTex` once at `cUV` (`blurTexMix = useBlurTex ? smoothstep(4.0, 12.0, radiusPx) : 0.0`):
     - When `blurTexMix < 0.999` (small radii, including default `blurRadius = 5`): runs the 17-tap two-ring disk blur on native-resolution **`bgTex` only** (`diskRadius = clamp(r * 0.55, 0, 6.5)`, center `0.16`, 8-tap inner ring at `0.48 * diskRadius` weight `0.065`, 8-tap outer ring at `diskRadius` offset `PI/8` weight `0.04`, sum = `1.0`) and blends with the single `centerBlur.rgb` fetch via `blurTexMix` (never double-fetching both textures inside the 17-tap loop).
     - When `blurTexMix >= 0.999` and `radiusPx <= 18.0`: returns `centerBlur.rgb` directly (1 fetch).
     - When `radiusPx > 18.0`: runs a 9-tap single-ring disk on `blurredBgTex` (`extraR = clamp((r - 18.0) * 0.55, 0, 36)`, center `0.24`, 8 taps `0.095`).
   - `sampleDispersion`: fast-paths when `dispFactor <= 0.001` (no extra R/B taps) and skips `sharpCol` `bgTex` fetches when `blurMixRate >= 0.999 && blurTexMix >= 0.999`. Otherwise offsets R/G/B UVs by `1.0 - (N_{R,G,B} - 1.0) * dispFactor`, computes frosted center green sample plus R/B channel shifts blending `sharpCol` (`bgTex`) into `blurredBgTex` via `smoothstep(4.0, 12.0, radiusPx)`, and blends sharp vs blurred by `mixRate` (`1.0` if `blurEdge`, else `clamp(nmerged / effThickness, 0, 1)`).

5. **Self-Refracted Inner Drop Shadow (`step >= 6`, `!barMode`, `edgeFactor > 0.001`):**
   Shifts `p` by `uvOffset * screenSize - shadowPosition`; clamps `sExp = max(min(shadowExpand, min(halfSize.x, halfSize.y) * 0.55), 2.0)` and gates by `clamp(edgeFactor * 1.4, 0.0, 1.0)` so only the curved lens bevel refracts the drop shadow while flat pill interiors stay crystal-clear. Attenuates `baseSample` **multiplicatively** (`baseSample *= 1.0 - clamp(selfShadow * 0.40, 0.0, 0.40)`) so dark backgrounds never crush to pitch black.

6. **Tint + Mode-Aware Adaptive Scrim (`step >= 7`):**
   - `bgLuma = dot(baseSample, vec3(0.2126, 0.7152, 0.0722))`
   - `tintLuma = dot(tintRGB, vec3(0.2126, 0.7152, 0.0722))`
   - `lightTintMix = smoothstep(0.45, 0.65, tintLuma)`
   - `brightBgScrim = smoothstep(0.42, 0.96, bgLuma) * adaptiveScrim` (dark glass over bright wallpaper)
   - `darkBgScrim = smoothstep(0.32, 0.04, bgLuma) * adaptiveScrim * 0.28` (light glass over dark wallpaper/apps, kept restrained so light-mode pills over dark content stay glassy rather than chalky white)
   - `scrim = mix(brightBgScrim, darkBgScrim, lightTintMix)`
   - `effTintA = clamp(tintA * 0.8 + scrim, 0.0, 0.92)`
   - `outCol = mix(baseSample, tintRGB, effTintA)`

7. **Color Space Helpers (sRGB <-> Linear RGB <-> CIE XYZ <-> Lab <-> LCH):**
   Uses D65 white point `(0.95045592705, 1.0, 1.08905775076)` and standard sRGB matrices/companding.

8. **Fresnel Rim (`step >= 7`, inside `inRimBand`):**
   `fTerm = 1.0 + (sdf / 1500.0) * (500.0 / fresnelRange)^2 + fresnelHardness`; `fresnelVal = clamp(fTerm, 0, 2)^5`. Guarded by `fresnelVal * fresnelFactor > 0.001` before running LCH conversion.
   When positional lighting (`lightColor2.a > 0.5`) is active, the base Fresnel white is gently tinted toward the weight-averaged `dominantLightCol` by `lightColorStrength * 0.50`.
   - Step 7-8: mixes toward `fresnelWhite`.
   - Step 9: converts `mix(fresnelWhite, tintRGB, tintA * 0.5)` to LCH, boosts lightness `L += 20 * fresnelVal * fresnelFactor`, blends back with weight `fresnelVal * fresnelFactor * 0.7 * NORM_SCALE`.

9. **Dual-Sided Glare (`step >= 8`, inside `inRimBand`):**
   Similar geometry band `glareGeo = clamp(gTerm, 0, 2)^5` and convergence exponent `0.1 + glareConvergence * 2.0`. LCH conversion is guarded by `gAngFactor * glareGeo > 0.001`.
   - **Positional Time-of-Day Mode (`lightColor2.a > 0.5`):** Computes each pixel's Y-up screen position `pixelPosPx = vec2(bgUV.x * W, (1 - bgUV.y) * H)`. For both `lightPos1` and `lightPos2`, derives unit vector `L` toward the light and 3D proximity attenuation `clamp(1.22 / (0.62 + 0.38 * distRatio^2), 0.52, 1.28)` (using virtual Z height `z = lightPos.w * H`). Evaluates seam-free `d = dot(normal, L)`, `farSide = (d < 0)`, `raw = d*d * mix(1.2, 1.2 * glareOppositeFactor, farSide) * glareFactor * weight * atten`, and combines both lights via symmetric soft-screen blend `clamp(angF1 + angF2 - 0.45 * angF1 * angF2, 0, 1)` with intensity-weighted `blendedLightCol`.
   - **Static Studio Mode (`lightColor2.a <= 0.5`):** Exact `liquid-glass-studio` formula `gAng = (vec2ToAngle(normal) - PI/4 + glareAngleRad) * 2.0` with `farSide` scaled by `glareOppositeFactor`.
   - Step 8: mixes toward white (or `blendedLightCol` when positional).
   - Step 9: mixes `glareBase` slightly toward `blendedLightCol` (when positional), boosts LCH lightness `L += 150 * gAngFactor * glareGeo` and chroma `C += 30 * gAngFactor * glareGeo`, gently preserves sun/moon tint post-LCH conversion, and blends back with weight `gAngFactor * glareGeo * NORM_SCALE`.

10. **Environment / Backdrop-Driven IBL Rim (`step >= 8`, `hasBackdrop > 0.5`, `envRimParams.x > 0.5`):**
    Within the soft rim band (`envGeo > 0.002`), takes a 4-tap outward fan along `normalUV` (`0.45r`, `1.0r`, and `±30°` at `0.85r`, preferring `blurredBgTex`), boosts saturation by `envRimParams.w`, gates by `smoothstep(0.08, 0.82, envLuma)` so dark regions stay clean, and screen-blends colored optical-fiber rim glow into `outCol`.

11. **Hemisphere Sky/Ground & Material 3 Accent Rim (`step >= 8`, `hemiParams.x > 0.5`):**
    Within `hemiGeo > 0.002`:
    - **Sky sheen (`hemiParams.y`):** Upward normals (`pow(max(normal.y, 0), 1.35)`) lift toward cool sky white blended with `dominantLightCol`.
    - **Ground shading (`hemiParams.z`, `!barMode`):** Downward normals (`pow(max(-normal.y, 0), 1.4)`) apply subtle grounded darkening (`<= 0.55`).
    - **Material 3 accent fill (`hemiParams.w`):** When positional lighting is enabled, aims opposite `lightDir1` (`normalize(-lightDir1 + (0, -0.35))`); otherwise aims inward toward the screen center (`normalize(centerDir + (0, -0.25))`) so left and right widgets naturally mirror each other toward the center artwork instead of sharing a fixed diagonal. Lifts toward pastel-boosted `accentColor.rgb`.

12. **Interactive Pointer Specular Sheen (`step >= 8`, `pointerState.z > 0.001`):**
    Converts Qt top-left `pointerState.xy` to Y-up `ptrP` and computes Gaussian radial falloff over `pointerState.w` (`radiusPx`). Applies a directional bevel edge catchlight aligned with `-normalize(ptrP - p)` (`ptrRimGeo`) plus a gentle flat-surface glossy bloom scaled by `accentColor.a` (`pointerSurfaceBloom`).

13. **Directional Dark Edge Rim (`step >= 9`, `!barMode`):**
    Only executes within `nmerged < darkEdgeWidth + edgeSoft + 2.0 / dpr`.
    Blends seam-free double-angle perimeter phase (`rectPerimeterPhase`) with physical normal double-angle phase (`doublePhase`) using `darkEdgeLighting`. In positional mode, projects onto `-normalize(doublePhase(lightDir1) * w1 + doublePhase(lightDir2) * w2)` (keeping dark edges smoothly perpendicular to the active light axis across the entire 24-hour cycle including 180° twilight opposition); in static mode, projects onto `(cos(2*glareAngleRad), -sin(2*glareAngleRad))`. Multiplies `outCol *= (1.0 - darkEdgeOpacity)`.

14. **Premultiplied Output:**
    `fragColor = vec4(outCol * finalAlpha, finalAlpha) * qt_Opacity;`

---

## 4. Debug `step` Modes (`config/liquid-glass.json` -> `debug.step`)

| `step` | Visualization |
|---|---|
| `0` | Normalized SDF distance gradient + white shape outline |
| `1` | Contour rings (`cos(0.5 * nmerged)`) over cyan SDF depth |
| `2` | Surface normal direction mapped to HSV hue |
| `3` | Refraction curve magnitude (`edgeFactor`) |
| `4` | Normal direction weighted by `edgeFactor * NORM_SCALE` |
| `5` | Frosted backdrop sample only (no refraction/dispersion) |
| `6` | Refracted + dispersed backdrop + self-refracted shadow (no tint/rim) |
| `7` | Adds tint + adaptive scrim + linear Fresnel rim |
| `8` | Adds linear dual-sided glare |
| `9` | **Final Liquid Glass** (LCH Fresnel, LCH Glare, directional `darkEdge` rim) |

---

## 5. Synchronization Checklist (Adding / Renaming a Uniform)

Every uniform change must touch all 5 places in order:
1. `quickshell/shaders/liquid_glass.frag` — update `uniform buf` (keep `std140` alignment/order clean) and shader logic.
2. Run `./scripts/build-shaders.sh` — regenerates tracked `quickshell/shaders/liquid_glass.frag.qsb`.
3. `quickshell/components/GlassCard.qml` — add/rename matching `readonly property` inside `ShaderEffect { id: glassShader }`.
4. `quickshell/services/GlassConfig.qml` — add default property + parse line in `applyConfigText()`.
5. `config/liquid-glass.json` — add key in matching group (and `light` block if mode-specific).
