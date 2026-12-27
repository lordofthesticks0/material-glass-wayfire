# Liquid Glass Optical Pipeline

End-to-end reference for the Qt 6 **Liquid Glass** fragment shader (`quickshell/shaders/liquid_glass.frag`), reworked from [bilalgursen/liquid-glass](https://github.com/bilalgursen/liquid-glass) (combining Apple/Unzoid frosted & clear faces with Bilal's WebGL2 liquid kit optics, curved mirror rim, and press internal luminance glow).

Related docs:
- [config-and-state.md](config-and-state.md) — `config/liquid-glass.json` schema & defaults
- [quickshell-services.md](quickshell-services.md) — `GlassConfig.qml` & `GlassPhysics.qml`
- [quickshell-components.md](quickshell-components.md) — `GlassCard.qml`, `LiquidGlassBackdrop.qml` & `SpringDriver.qml`
- [architecture-and-lifecycle.md](architecture-and-lifecycle.md) — `scripts/build-shaders.sh`
- [wayfire-glass-plugin.md](wayfire-glass-plugin.md) — Live compositor `mg-glass` GLES 3.00 ES pipeline & `GlassBridge`

---

## 1. Data Flow

```text
config/liquid-glass.json (symlinked to ~/.config/material-glass/liquid-glass.json)
  │  (FileView watchChanges + 60ms debounce)
  ▼
GlassConfig.qml (singleton; resolves global Dark/Light profiles & celestial light)
  │
  ▼
GlassCard.qml (computes padded uvRect / post-transform rect, runs GlassPhysics springs)
  │
  ├── (When mg-glass connected: primary live path)
  │   ▼
  │   GlassBridge.qml -> $XDG_RUNTIME_DIR/mg-glass.sock -> libmg-glass.so (GLES 3.00 ES)
  │   (crops live underlying framebuffer + Dual-Kawase blur; zero self-capture, 0% idle GPU)
  │
  └── (Fallback when mg-glass disconnected/unloaded)
      ▼                           ▲
      ShaderEffect (liquid_glass.frag.qsb) ◄── LiquidGlassBackdrop.qml (wallpaper ± ScreencopyView -> MultiEffect)
```

---

## 2. Uniform Buffer & Sampler Reference

GLSL version: `#version 440`.
Inputs: `layout(location = 0) in vec2 qt_TexCoord0`. Output: `layout(location = 0) out vec4 fragColor`.

### `layout(std140, binding = 0) uniform buf` (exact declaration order)

| # | Name | GLSL Type | QML Binding (`GlassCard.qml`) | Purpose |
|---|---|---|---|---|
| 1 | `qt_Matrix` | `mat4` | (Qt built-in) | Model-view-projection matrix |
| 2 | `qt_Opacity` | `float` | (Qt built-in) | Item opacity multiplier |
| 3 | `cornerRadius` | `float` | `root.radius` | Base corner radius (clamped `<= min(halfSize)`) |
| 4 | `squircleSmooth` | `float` | `_squircleSmooth` (`0..1`) | Apple squircle smoothing (`1.0` = `0.8125` smoothing; `0` = circular rounded rect) |
| 5 | `padPx` | `float` | `barMode ? 0.0 : 4.0` | Outward shader quad padding for unclipped exterior `faceHairline` & press halo |
| 6 | `itemSize` | `vec2` | `Qt.size(max(2, w), max(2, h))` | Logical card size (without `padPx`) |
| 7 | `screenSize` | `vec2` | `Qt.size(_scrW, _scrH)` | Logical screen size |
| 8 | `uvRect` | `vec4` | `(_uvX0, _uvY0, _uvX1, _uvY1)` | Normalized screen UV box of the padded, transformed `ShaderEffect` quad |
| 9 | `tintColor` | `vec4` | Straight RGBA `Qt.vector4d(...)` | Luminance-preserving colored glass tint (never `property color`) |
| 10 | `modeParams` | `vec4` | `(styleInt, darkP, hasBackdrop, barMode)` | `styleInt`: `0=hybrid`, `1=frosted`, `2=clear`, `3=liquid`; `barMode > 1.5` encodes top-bar `cropH` |
| 11 | `faceTone` | `vec4` | `(lift, gain, curve, saturation)` | Quadratic luminance tone curve (`lift + luma*(gain - curve*luma)`) & saturation |
| 12 | `faceBend` | `vec4` | `(bezelPx, pullStrength, dimAmount, frostGamma)` | Quarter-lens bezel width, pull multiplier, clear-mode dim, gamma-weighted frost exponent |
| 13 | `faceLight` | `vec4` | `(shine, sheen, hairline, hairlineCap)` | 1.02px Simpson rim specular, 6px inner sheen, 0.85px exterior dark hairline & top/bottom cap |
| 14 | `frostParams` | `vec4` | `(blurSigmaPx, dispersion, adaptiveScrim, dpr)` | Gaussian frost deviation, spectral color split, adaptive readability scrim, device pixel ratio |
| 15 | `liquidLight` | `vec4` | `(kitLightMix, rimIntensity, innerShading, topReflection)` | Blend into Bilal's kit liquid lighting (active in `liquid` and `hybrid` dark mode) |
| 16 | `liquidExtra` | `vec4` | `(fresnel, caustic, rimWidth, bezelShine)` | Fresnel rim, warm bottom caustic, rim line width, Glisse 1.22px diagonal bezel shine |
| 17 | `mirrorParams` | `vec4` | `(mirrorLine, mirrorBand, mirrorReachPx, mirrorGain)` | Curved 3-point bevel mirror / surrounding color spill controls |
| 18 | `aimParams` | `vec4` | `(lightDirX, lightDirY, lightFollow, stepMode)` | Qt Y-down light direction (pointer / celestial / studio), follow weight, debug step (`0..5`, `9`) |
| 19 | `pressGlow` | `vec4` | `(localX, localY, radiusPx, amount)` | Luminance-preserving internal press light burst (`L^(1/(1+glow))`) |
| 20 | `pressLight` | `vec4` | `(localX, localY, radiusPx, strength)` | Soft white held-press pool |
| 21 | `lightTint` | `vec4` | `(r, g, b, colorStrength)` | Ambient celestial sun/moon color temperature tint |
| 22 | `accentRim` | `vec4` | `(Theme.accent.rgb, accentRimStrength)` | Subtle Material 3 opposing accent rim |

### Samplers
- `binding = 1` (`bgTex`): `backdrop.sharpSource` (native-res with `mipmap: true`)
- `binding = 2` (`blurredBgTex`): `backdrop.blurredSource` (`MultiEffect` pre-blurred backdrop, neutral saturation)

---

## 3. Shader Pipeline Stages

1. **Qt Y-Down Local Coordinates & Analytic Squircle SDF:**
   Evaluates `local = (qt_TexCoord0 - 0.5) * (itemSize + 2*padPx)` and closed-form `squircle()` (`squircleTurn` at `0.8125` smoothing, zero Newton loops) or `barMode` flat bottom edge (`p.y - halfSize.y`).
2. **Exterior Hairline (`faceHairline`) & Press Halo:**
   Outside the glass (`cover < 1.0 && !isBar`), draws the 0.85px Simpson-weighted dark hairline (`faceLine(dist, 0.85, px)`) darkest on the flanks, plus a subtle press glow halo within `padPx`.
3. **Quarter-Lens Bezel Refraction (`tabProfile`) & Smooth Corner Field:**
   Pulls the backdrop inward along the smooth-corner `fieldSDF` normal by `halfMin * pullStrength * (1 - sqrt(t*(2-t)))` where `t = clamp(within / bezelPx, 0, 1)`.
4. **Gamma-Weighted Optical Frost (`faceFrost`) & 7-Tap Spectral Dispersion:**
   - Sharp (`blurSigma <= 0.05`): 7-tap spectral chromatic dispersion along the refraction vector.
   - Frosted (`blurSigma <= 12`): adaptive 8-tap (`blurSigma <= 4`) / 12-tap (`4 < blurSigma <= 12`) precomputed `const vec3` golden-angle spiral (with optional 16-tap `highQualityFrost` override via `modeParams.z > 1.5`) with mipmap LOD averaging `pow(col, gamma)` -> `pow(avg, 1/gamma)` (light `gamma = 1.4` lifts airy highlights; dark `gamma = 0.8` deepens obsidian glass), smoothly handing off to an 8-tap gamma-weighted gather over `blurredBgTex` for wide blurs (`> 12px`).
5. **Tone Curve, Tint & Adaptive Scrim:**
   Applies quadratic luminance mapping (`lift + luma*(gain - curve*luma)`) with chroma-damped saturation (`1 - 0.38 * smoothstep(0.12, 0.72, chroma)`), 1px double-sided edge blending, luminance-preserving colored tint (`tintRGB * (0.75 + 0.5*luma)`), and mode-aware adaptive scrim.
6. **Dual Lighting Branches (`faceFinish` vs Kit `liquid` Lighting):**
   - **Branch A (`faceFinish` + Surrounding Spill):** Subtle 3D rim contour, 6px inner sheen, razor-sharp 1.02px Simpson rim specular following pointer/celestial direction, and 3-tap outward surrounding color spill.
   - **Branch B (Kit `liquid` Lighting, blended by `kitLightMix`):** sRGB-compensated `topDim`, 3-band sculptural inner shading, heightfield Fresnel, directional `rimLine` with color bounce, curved 3-point `MIRROR` rim reflection, warm bottom `caustic`, and Glisse 1.22px diagonal `bezelShine`.
7. **Press `GLOW`, Held `LIGHT` & Premultiplied Output:**
   Applies `glass *= pow(luma, 1/(1+gAt)) / luma` for press `GLOW`, linear white mix for held `LIGHT`, and Porter-Duff premultiplied compositing of `insidePremul * cover + outsidePremul * (1 - cover)`.

---

## 4. Debug `step` Modes (`config/liquid-glass.json` -> `debug.step`)
- `0`: Normalized SDF distance + white outline
- `1`: Surface normal mapped to HSV hue
- `2`: Bezel pull magnitude
- `3`: Gamma-weighted frost / refracted backdrop only
- `4`: Tone curve + tint + adaptive scrim
- `5`: Lighting & mirror delta (`abs(glass - seen) * 3`)
- `9`: **Final Liquid Glass**
