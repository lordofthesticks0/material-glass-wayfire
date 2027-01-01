# Configuration & Runtime State

This document provides the complete schema for every configuration file in `config/` and every runtime state file under `~/.local/state/material-glass/`.

Related docs:
- [INDEX.md](INDEX.md) — Master file map
- [architecture-and-lifecycle.md](architecture-and-lifecycle.md) — Symlinks, autostart, IPC
- [liquid-glass-pipeline.md](liquid-glass-pipeline.md) — How `liquid-glass.json` drives GLSL uniforms
- [quickshell-services.md](quickshell-services.md) — `GlassConfig`, `ShellConfig`, `ShellState`
- [wayfire-decor-plugin.md](wayfire-decor-plugin.md) — `[decoration]` options read by C++ plugin

---

## 1. `config/liquid-glass.json`

Symlinked to `~/.config/material-glass/liquid-glass.json` (gitignored locally; tracked template is `config/liquid-glass.json.example`, which `install.sh` seeds from if absent and `GlassConfig.qml` falls back to automatically if `liquid-glass.json` is missing). **Hot-reloads live on save** via `GlassConfig.qml` (`FileView` with `watchChanges: true` + `60ms` debounce) and can also be edited live via the GUI in `SettingsPopover.qml` (debounced symlink-safe atomic writes via `GlassConfig.saveConfig()`). Supports JS-style `//` and `/* */` comments (stripped by `GlassConfig._stripJsonComments`), grouped keys, flat JSON, or presets exported directly from [liquid-glass-studio](https://github.com/iyinchao/liquid-glass-studio) (`{ "controls": { ... } }`).

> **Note:** Several values in `config/liquid-glass.json` override the fallback defaults coded inside `GlassConfig.qml` (both are listed below).

### Top-Level Parameters

| Group | Key | Type | File Value | `GlassConfig.qml` Default | Range / Units | Description |
|---|---|---|---|---|---|---|
| `shape` | `shapeSmoothing` | number | `100` | `100` | `0..100` | Apple G2 continuous-curvature corner smoothing (%) |
| `material` | `refThickness` | number | `36` | `24` | `1..80` px | Curved bezel refraction thickness |
| `material` | `refDistance` | number | `0.064` | `0.055` | `0..0.2` | Refraction UV displacement strength |
| `material` | `refFactor` | number | `1.96` | `1.45` | `1..4` (IOR) | Index of refraction for Snell's law |
| `material` | `refDispersion` | number | `14` | `8` | `0..50` | RGB chromatic dispersion strength |
| `material` | `tint` | `{r,g,b,a}` | `{28,34,48,0.1}` | `{16,20,32,0.14}` | `r,g,b`: `0..255`, `a`: `0..1` | Glass tint color (shader applies `tint.a * 0.8 + scrim`) |
| `material` | `adaptiveScrim` | number | `0.08` | `0.18` | `0..1` | Extra darkening over bright background pixels (`0` = exact studio) |
| `material` | `blurRadius` | number | `10` | `18` | `0..200` px | Frosted blur radius (also drives `LiquidGlassBackdrop.blurStrength = blurRadius / 20`) |
| `material` | `blurEdge` | bool | `true` | `true` | `true`/`false` | `true`: full surface blur; `false`: blur fades toward edge |
| `lighting` | `glareAngle` | number | `-45` | `-45` | `-180..180` deg | Fallback static specular glare & dark edge angle (used when `timeOfDay.enabled` is `false`) |
| `lighting` | `glareFactor` | number | `42` | `90` | `0..120` (%) | Specular glare intensity (`0` disables static/directional glare stripe) |
| `lighting` | `glareRange` | number | `32` | `32` | `0..100` | Specular glare band width |
| `lighting` | `glareHardness` | number | `20` | `20` | `0..100` (%) | Specular glare falloff offset |
| `lighting` | `glareConvergence` | number | `50` | `50` | `0..100` (%) | Specular angular sharpness (`pow` exponent `0.1 + c*2.0`) |
| `lighting` | `glareOppositeFactor` | number | `65` | `80` | `0..100` (%) | Relative intensity of opposite-side secondary glare |
| `lighting.timeOfDay` | `enabled` | bool | `true` | `true` | `true`/`false` | Enables screen-space positional Sun/Moon lighting driven by time of day (flat/surface key: `timeOfDayEnabled`) |
| `lighting.timeOfDay` | `overrideHour` | number | `-1` | `-1` | `-1` or `0..24` | `-1` tracks live local clock; `0..24` locks a decimal hour for previewing (e.g. `6.2` dawn, `12` noon, `17.8` sunset, `23` night) |
| `lighting.timeOfDay` | `lightElevation` | number | `0.55` | `0.55` | `0.15..2.0` | Virtual 3D height of celestial light in front of screen (in screen-heights; lower = stronger parallax across cards) |
| `lighting.timeOfDay` | `colorStrength` | number | `0.55` | `0.55` | `0..1` | Strength of sun/moon color temperature tinting on specular glare & Fresnel rim (flat/surface key: `timeOfDayColorStrength`) |
| `lighting.timeOfDay` | `nightIntensity` | number | `0.82` | `0.82` | `0.2..1.2` | Moonlight specular intensity multiplier relative to daytime sunlight |
| `lighting.timeOfDay` | `ambientFill` | number | `0.22` | `0.22` | `0..0.8` | Secondary opposing sky/horizon ambient fill intensity during non-twilight hours |
| `lighting.timeOfDay` | `dynamicShadow` | bool | `true` | `true` | `true`/`false` | Subtly shifts exterior & self-refracted shadows away from the active screen-space light (flat/surface key: `timeOfDayDynamicShadow`) |
| `lighting.environment` | `enabled` | bool | `true` | `true` | `true`/`false` | Enables backdrop-driven IBL rim bounce from surrounding wallpaper/windows (flat/surface key: `envRimEnabled`) |
| `lighting.environment` | `strength` | number | `0.45` | `0.45` | `0..1.5` | Backdrop IBL rim bounce intensity (flat/surface key: `envRimStrength`) |
| `lighting.environment` | `sampleRadius` | number | `28` | `28` | `4..80` px | Outward backdrop sampling radius along bevel normal (flat/surface key: `envRimSampleRadius`) |
| `lighting.environment` | `saturation` | number | `1.35` | `1.35` | `0..2.5` | Chroma boost applied to bounced backdrop color (flat/surface key: `envRimSaturation`) |
| `lighting.hemisphere` | `enabled` | bool | `true` | `true` | `true`/`false` | Enables sky-to-ground hemisphere gradient & Material 3 accent secondary rim (flat/surface key: `hemiEnabled`) |
| `lighting.hemisphere` | `skyStrength` | number | `0.34` | `0.28` | `0..1` | Upward top-bevel ambient sky sheen intensity (flat/surface key: `hemiSkyStrength`) |
| `lighting.hemisphere` | `groundDarken` | number | `0.18` | `0.16` | `0..0.6` | Downward bottom-bevel grounded bounce darkening, skipped in `barMode` (flat/surface key: `hemiGroundDarken`) |
| `lighting.hemisphere` | `accentRimStrength` | number | `0.34` | `0.24` | `0..1` | Opposing / screen-center-facing Material 3 `Theme.accent` rim fill intensity (flat/surface key: `hemiAccentRimStrength`) |
| `lighting.pointer` | `enabled` | bool | `true` | `true` | `true`/`false` | Enables passive `HoverHandler` cursor specular catchlight & bloom (flat/surface key: `pointerEnabled`) |
| `lighting.pointer` | `strength` | number | `0.65` | `0.45` | `0..1.5` | Cursor-reactive bevel catchlight intensity (flat/surface key: `pointerStrength`) |
| `lighting.pointer` | `radius` | number | `200` | `180` | `40..500` px | Gaussian radial falloff size around cursor (flat/surface key: `pointerRadius`) |
| `lighting.pointer` | `surfaceBloom` | number | `0.14` | `0.14` | `0..0.5` | Subtle flat-surface glossy reflection bloom under cursor (flat/surface key: `pointerSurfaceBloom`) |
| `reflection` | `refFresnelFactor` | number | `18` | `24` | `0..100` (%) | LCH Fresnel rim brightness |
| `reflection` | `refFresnelRange` | number | `32` | `32` | `0..100` | Fresnel rim width |
| `reflection` | `refFresnelHardness` | number | `20` | `20` | `0..100` (%) | Fresnel falloff offset |
| `darkEdge` | `darkEdgeFactor` | number | `18` | `60` | `0..100` (%) | Post-glare directional dark rim opacity (`0` disables directional dark cuts) |
| `darkEdge` | `darkEdgeWidth` | number | `1.5` | `1.5` | `0..10` px | Dark rim stroke width |
| `darkEdge` | `darkEdgeRange` | number | `75` | `75` | `0..100` (%) | Perimeter angular coverage |
| `darkEdge` | `darkEdgeFade` | number | `67` | `67` | `0..100` (%) | Angular fade length as fraction of coverage |
| `darkEdge` | `darkEdgeSoftness` | number | `0.3` | `0.3` | `0..5` px | Radial edge softness (floored at `0.5 / dpr`) |
| `darkEdge` | `darkEdgeLighting` | number | `25` | `25` | `0..100` (%) | Blend between perimeter-arc phase (`0`) and normal phase (`1`) |
| `shadow` | `shadowFactor` | number | `35` | `35` | `0..100` (%) | Exterior `RectangularShadow` + self-refracted inner shadow strength |
| `shadow` | `shadowExpand` | number | `26` | `26` | `2..100` px | Shadow blur/spread radius |
| `shadow` | `shadowPosition` | `{x,y}` | `{0,-10}` | `{0,-10}` | px (WebGL Y-up) | Negative `y` casts shadow downward (`RectangularShadow` negates `y`) |
| `debug` | `step` | int | `9` | `9` | `0..9` | Shader debug visualization step (`9` = final Liquid Glass) |

### Global Profile Behavior (All Surfaces)
All `GlassCard` surfaces across the shell (`TopBar`, `Dock`, `DesktopWidgets`, popovers, `NotificationToasts`, and `OsdOverlay`) adhere directly to these global Dark and Light parameters — there are no per-surface overrides.

- **Automatic thin-surface bevel safeguard (`GlassCard.qml`):** To prevent large global `refThickness` and rim-range values from overlapping or washing out thin surfaces (`34px` `TopBar`, `54px` `OsdOverlay`, `58px` `Dock`), `GlassCard` automatically caps effective `refThickness` to `max(4, minDim * 0.38)` (using `height` in `barMode`), scales `refDistance` proportionally (`_effectiveRefThickness / _refThickness`), and scales `fresnelRange` / `glareRange` by `sqrt(clamp(minDim / 110, 0.55, 1.0))`.
- **Structural `barMode` (`TopBar.qml`):** `barMode: true` structurally disables rounded SDF corners, exterior/inner drop shadows, and directional dark edges for the full-width top bar. All other cards (including `DesktopWidgets`) inherit global shadows and edges uniformly.

### Independent Light Mode Profile (`light`)
Top-level keys configure **Dark Mode** Liquid Glass. An independent top-level `light` section configures **Light Mode** Liquid Glass (falling back to Dark Mode values for any omitted key, smoothly interpolated via `Theme.lightProgress` in `GlassCard.qml` and editable via the **Dark Glass / Light Glass** toggle in `SettingsPopover.qml`):

- **`config/liquid-glass.json` `light` global values:** `material.refThickness: 36`, `material.refDistance: 0.05`, `material.refFactor: 2.75`, `material.tint: {r: 255, g: 255, b: 255, a: 0}`, `material.adaptiveScrim: 0.28`, `material.blurRadius: 11`, `lighting.glareFactor: 53`, `lighting.hemisphere: {skyStrength: 0.42, groundDarken: 0.04, accentRimStrength: 0.22}`, `darkEdge.darkEdgeFactor: 6`, `shadow.shadowFactor: 18`.
- **`GlassConfig._defaultLightOverrides()` reset defaults (when `light` is absent or reset):** `tint: {255, 255, 255, 0.62}`, `adaptiveScrim: 0.28`, `blurRadius: 20`, `glareFactor: 50`, `hemiSkyStrength: 0.42`, `hemiGroundDarken: 0.04`, `hemiAccentRimStrength: 0.22`, `refFresnelFactor: 24`, `darkEdgeFactor: 6`, `shadowFactor: 18`.

---

## 2. `config/shell.json`

Symlinked to `~/.config/material-glass/shell.json` (gitignored locally; tracked template is `config/shell.json.example`, which `install.sh` seeds from if absent and `ShellConfig.qml` / `bin/wf-wallpaper` fall back to automatically if `shell.json` is missing). **Hot-reloads live on save** via `ShellConfig.qml` (`FileView` with `watchChanges: true` + `60ms` debounce) and can also be edited live via `SettingsPopover.qml` (`ShellConfig.setSetting()` / `saveConfig()`). Supports `//` and `/* */` comments.

| Path | Type | File Value | `ShellConfig.qml` Default | Constraints | Consumer(s) |
|---|---|---|---|---|---|
| `topBar.clock.showDate` | bool | `false` | `false` | — | `TopBar.qml` clock pill |
| `topBar.clock.dateFormat` | string | `"ddd MMM d"` | `"ddd MMM d"` | Qt date format | `TopBar.qml` clock pill |
| `topBar.clock.showSeconds` | bool | `true` | `true` | Ignored if `timeFormat` non-empty | `ShellConfig.effectiveTimeFormat` -> `TopBar.qml` |
| `topBar.clock.use12Hour` | bool | `false` | `false` | Ignored if `timeFormat` non-empty | `ShellConfig.effectiveTimeFormat` -> `TopBar.qml` |
| `topBar.clock.timeFormat` | string | `""` | `""` | Non-empty overrides `use12Hour` & `showSeconds` | `ShellConfig.effectiveTimeFormat` -> `TopBar.qml` |
| `topBar.clock.letterSpacing` | number | `0` | `0.0` | px | `TopBar.qml` clock text |
| `topBar.clock.fontSize` | int | `14` | `14` | clamped `>= 8` px | `TopBar.qml` clock text |
| `topBar.clock.fontFamily` | string | `""` | `""` | Empty falls back to `Theme.fontSans` | `TopBar.qml` clock text |
| `topBar.media.animate` | bool | `true` | `true` | — | Retained in `ShellConfig` schema |
| `topBar.island.compactActivity` | string | `"antigravity"` | `"antigravity"` | `"antigravity"` \| `"media"` | `IslandService.compactMode` & `DynamicIslandExpanded` section ordering |
| `topBar.island.peekHoldMs` | int | `3500` | `3500` | clamped `1500..10000` ms | `IslandService` peek banner hold duration |
| `topBar.island.peekMedia` | bool | `true` | `true` | — | `IslandService` media change/start peek banner gate |
| `topBar.island.peekAgentSteps` | bool | `true` | `true` | — | `IslandService` Antigravity step-done peek banner gate |
| `topBar.island.peekAgentDone` | bool | `true` | `true` | — | `IslandService` Antigravity completion peek banner gate |
| `topBar.island.peekAgentQuestion` | bool | `true` | `true` | — | `IslandService` Antigravity `ask_question` peek banner gate |
| `topBar.island.expandedWidth` | int | `420` | `420` | clamped `340..560` px | `DynamicIslandExpanded.qml` expanded width |
| `media.allowedPlayers` | string[] | `["Aeri"]` | `["Aeri"]` | Case-insensitive match on MPRIS `identity`, `desktopEntry`, `dbusName`, or bus prefix; empty `[]` (or `"*"`/`"all"`) allows all players; order sets priority | `SystemService.activePlayer` (all music widgets, Dynamic Island, `Theme.dynamicFromAudio`) |
| `workspaces.dynamic` | bool | `true` | `true` | — | `WayfireService.reconcileDynamicWorkspaces()` |
| `workspaces.minCount` | int | `3` | `2` | clamped `1..12` | `WayfireService.reconcileDynamicWorkspaces()` |
| `workspaces.maxCount` | int | `9` | `9` | clamped `minCount..12` | `WayfireService.reconcileDynamicWorkspaces()` |
| `theme.mode` | string | `"dark"` | `"dark"` | `"dark"` \| `"light"` | `Theme.effectiveMode` (when `autoSchedule.enabled` is `false`) |
| `theme.autoSchedule.enabled` | bool | `false` | `false` | — | `Theme.effectiveMode` & `bin/wf-wallpaper` |
| `theme.autoSchedule.lightStart` | string | `"07:00"` | `"07:00"` | 24h `HH:MM` (zero-padded by `ShellConfig._timeStr`) | `Theme.scheduledMode` & `bin/wf-wallpaper` |
| `theme.autoSchedule.darkStart` | string | `"19:00"` | `"19:00"` | 24h `HH:MM` (zero-padded by `ShellConfig._timeStr`) | `Theme.scheduledMode` & `bin/wf-wallpaper` |
| `theme.dynamicFromAudio` | bool | `true` | `true` | — | `Theme.qml` (when `true`, playing album art overrides wallpaper Material 3 palette) |
| `theme.schemeType` | string | `"scheme-tonal-spot"` | `"scheme-tonal-spot"` | Valid `matugen` scheme (`scheme-tonal-spot`, `scheme-vibrant`, `scheme-expressive`, `scheme-fidelity`, `scheme-content`, `scheme-fruit-salad`, `scheme-monochrome`, `scheme-neutral`, `scheme-rainbow`, `scheme-smart`) | `Theme.qml` -> `wf-theme --type` |
| `theme.applySystem` | bool | `true` | `true` | — | `Theme.qml` (when `false`, passes `--no-system` so GTK/GNOME/Wayfire are untouched) |
| `idle.autoLockEnabled` | bool | `true` | `true` | — | `shell.qml` `IdleMonitor` (`ext-idle-notify-v1` -> `LockState.lock(true)`) |
| `idle.lockTimeout` | int | `300` | `300` | clamped `30..3600` s | `shell.qml` `IdleMonitor.timeout` |
| `idle.lockGraceSec` | int | `2` | `2` | clamped `0..15` s | `LockState.qml` idle-lock grace period before requiring password |
| `idle.respectInhibitors` | bool | `true` | `true` | — | `shell.qml` `IdleMonitor.respectInhibitors` |

---

## 3. `config/wayfire.ini`

Symlinked to `~/.config/wayfire.ini`. Auto-reloaded on save (`[workarounds] auto_reload_config = true`, `config_reload_delay = 40`). Key visual, animation, blur, display, overview, idle, and input options can also be edited live via `SettingsPopover.qml` (Wayfire tab).

### `[core]`
- **Active plugins (33):**
  `alpha`, `animate`, `autostart`, `blur`, `command`, `material-glass-decor`, `mg-animate`, `mg-overview`, `mg-switcher`, `expo`, `extra-gestures`, `fast-switcher`, `foreign-toplevel`, `grid`, `gtk-shell`, `idle`, `ipc`, `ipc-rules`, `move`, `oswitch`, `place`, `preserve-output`, `resize`, `scale`, `scale-title-filter`, `session-lock`, `shortcuts-inhibit`, `vswipe`, `vswitch`, `window-rules`, `wm-actions`, `xdg-activation`, `zoom` (plus optional runtime-toggled `wobbly`)
  - **Mutated at runtime:** `ShellState.toggleWobbly()` edits `~/.config/wayfire.ini` directly using Python regex to add/remove `wobbly` from `plugins = ...`.
- `vwidth = 2`, `vheight = 1` (dynamically mutated at runtime via `wf-ipc vwidth <n>` -> `wayfire/set-config-options`).
- `preferred_decoration_mode = client`, `xwayland = true`, `background_color = \#0b0d14ff`.
- `close_top_view = <super> KEY_Q | <alt> KEY_F4`
- `exit = <ctrl> <alt> KEY_BACKSPACE`
- `focus_buttons = BTN_LEFT | BTN_MIDDLE | BTN_RIGHT`, `focus_buttons_passthrough = true`.

### `[output:eDP-1]`
- `mode = auto`, `position = auto`, `scale = 1.25`, `transform = normal`.

### `[autostart]`
- `autostart_wf_shell = false`
- `00_env = sh -c 'QT_QPA_PLATFORMTHEME=gtk3 dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_TYPE WAYFIRE_SOCKET QT_QPA_PLATFORMTHEME; systemctl --user unset-environment GTK_THEME; systemctl --user start material-glass-session.target; systemctl --user restart xdg-desktop-portal-wlr xdg-desktop-portal 2>/dev/null || true'`
- `01_polkit = /usr/libexec/lxqt-policykit-agent`
- `02_wallpaper = /home/lordofthesticks/.local/bin/wf-wallpaper restore`
- `03_quickshell = env -u GTK_THEME QT_QPA_PLATFORMTHEME=gtk3 LD_PRELOAD=/home/lordofthesticks/.local/share/material-glass/libqs-wloutput-fix.so qs -c material-glass`
- `04_cliphist = wl-paste --watch cliphist store`
- `05_gestures = /home/lordofthesticks/.local/bin/wf-touchpad-gestures`

### `[input]`
- `xkb_layout = us`, `kb_repeat_delay = 320`, `kb_repeat_rate = 38`
- `cursor_theme = Bibata-Modern-Classic`, `cursor_size = 24`
- `tap_to_click = true`, `tap_and_drag = true`, `natural_scroll = true`, `disable_touchpad_while_typing = true`
- `gesture_sensitivity = 1.15`, `touchpad_scroll_speed = 1.0`, `mouse_natural_scroll = false`

### `[animate]`
- `open_animation = mg_open`, `close_animation = mg_close`, `minimize_animation = mg_minimize` (registered by `libmg-animate.so`; see [wayfire-animate-plugin.md](wayfire-animate-plugin.md))
- `enabled_for = (type equals "toplevel" | (type equals "x-or" & focusable equals true))`
- `duration = 260ms sigmoid`, `startup_duration = 500ms sigmoid`
- `fade_enabled_for = (type equals "overlay" & !(app_id equals "selection"))`, `fade_duration = 180ms sigmoid` (excludes `slurp`'s `"selection"` overlay so its border doesn't linger during `grim` capture)
- `zoom_enabled_for = none`, `zoom_duration = 260ms sigmoid`, `squeezimize_duration = 220ms sigmoid`

### `[blur]`
- `method = kawase`, `blur_by_default = (app_id is "kitty" | app_id is "foot" | app_id is "Alacritty" | app_id is "com.mitchellh.ghostty" | app_id is "org.gnome.Ptyxis")` (scoped to translucent terminals so opaque windows avoid unnecessary blur passes)
- `kawase_offset = 2.0`, `kawase_degrade = 2`, `kawase_iterations = 2`, `saturation = 1.18`

### `[decoration]` (read by custom `libmaterial-glass-decor.so`)
- `font = Adwaita Sans`, `font_color = \#f2f2f2ff`
- `title_height = 34`, `border_size = 2`
- `button_order = minimize maximize close`
- `active_color = \#000000ff`, `inactive_color = \#000000ff`
- Note: Plugin also reads `decoration/ignore_views` and `decoration/forced_views` (not set in `wayfire.ini`, so Wayfire defaults apply).

### `[expo]`
- `toggle = <super> KEY_A | <super> KEY_TAB`
- `background = \#0a0c12ee`, `duration = 260ms sigmoid`, `offset = 16`, `keyboard_interaction = true`, `inactive_brightness = 0.72`, `transition_length = 220`

### `[scale]` & `[scale-title-filter]`
- `toggle = <super> KEY_S`, `toggle_all = none` (replaced by custom `mg-overview` plugin bound via `[command] binding_overview`)
- `duration = 260ms sigmoid`, `spacing = 44`, `outer_margin = 48`
- `inactive_alpha = 0.85`, `minimized_alpha = 0.55`, `include_minimized = true`, `middle_click_close = true`
- `title_overlay = all`, `title_font_size = 14`, `title_position = center`, `bg_color = \#0b0d14cc`, `text_color = \#f5f7faff`
- `[scale-title-filter]`: `bg_color = \#161923ee`, `text_color = \#ffffffff`, `font_size = 22`, `overlay = true`, `share_filter = false`

### `[vswipe]` & `[vswitch]`
- `[vswipe]`: `enable_horizontal = true`, `enable_vertical = false`, `enable_smooth_transition = true`, `fingers = 3`, `duration = 240ms sigmoid`, `gap = 28.0`, `threshold = 0.30`, `delta_threshold = 20.0`, `background = \#0b0d14ff`
- `[vswitch]`: `duration = 260ms sigmoid`, `gap = 24`, `background = \#0b0d14ff`, `wraparound = false`

### `[place]`, `[move]`, `[resize]`, `[grid]`, `[wm-actions]`, `[mg-switcher]`, `[fast-switcher]`, `[zoom]`, `[idle]`, `[workarounds]`
- `[place]`: `mode = center`
- `[move]`: `activate = <super> BTN_LEFT`, `enable_snap = true`, `enable_snap_off = true`, `snap_threshold = 12`, `quarter_snap_threshold = 45`, `workspace_switch_after = 400`
- `[resize]`: `activate = <super> BTN_RIGHT`
- `[grid]`: `duration = 240ms sigmoid`, `type = none` (spring morph driven by `mg-animate`)
- `[mg-switcher]` (read by custom `libmg-switcher.so`, hot-reloaded on activation): `overlay_delay_ms = 150`, `include_minimized = true`, `all_workspaces = false`
- `[fast-switcher]`: `inactive_alpha = 0.72`
- `[zoom]`: `modifier = <super> <alt>`, `speed = 0.01`, `smoothing_duration = 240`
- `[idle]`: `dpms_timeout = 600`, `screensaver_timeout = 300`, `toggle = none`
- `[workarounds]`: `auto_reload_config = true`, `config_reload_delay = 40`, `keep_last_toplevel_activated = true`, `all_dialogs_modal = false`

### Complete Keybind & Gesture Reference

| Binding | Section | Action / Command |
|---|---|---|
| `Super+Q` / `Alt+F4` | `[core]` | Close active window (`close_top_view`) |
| `Ctrl+Alt+Backspace` | `[core]` | Exit Wayfire |
| `Super+A` / `Super+Tab` | `[expo]` | Toggle stock Wayfire Expo workspace grid |
| `Super+S` | `[scale]` | Toggle window spread (current workspace) |
| `Super+\`` / `3-finger swipe up` | `[command]` + `wf-touchpad-gestures` | Toggle Material Glass **Overview** (`mg-overview/toggle`, rounded cards, active-window spring bounce, workspace drag-and-drop & close buttons) |
| `3-finger swipe L/R` | `[vswipe]` | Smooth horizontal workspace swipe |
| `Super+Alt+Left/Right` / `Ctrl+Alt+Left/Right` | `[vswitch]` | Switch workspace left/right |
| `Super+Shift+Left/Right` / `Ctrl+Alt+Shift+Left/Right` | `[vswitch]` | Move window to workspace left/right |
| `Super+1..9` | `[vswitch]` | Jump to workspace 1..9 |
| `Super+Shift+1..9` | `[vswitch]` | Move window to workspace 1..9 |
| `Super+Left-Drag` | `[move]` | Move window (with snap & workspace edge switch) |
| `Super+Right-Drag` | `[resize]` | Resize window |
| `Super+Left` / `Right` / `Up` / `Down` | `[grid]` | Snap left / right / maximize / restore |
| `Super+KP7/8/9/1/2/3` | `[grid]` | Snap top-left / top / top-right / bottom-left / bottom / bottom-right |
| `Super+F` | `[wm-actions]` | Toggle fullscreen |
| `Super+M` | `[wm-actions]` | Toggle maximize |
| `Super+H` | `[wm-actions]` | Minimize |
| `Super+Shift+P` | `[wm-actions]` | Toggle sticky |
| `Super+Shift+T` | `[wm-actions]` | Toggle always-on-top |
| `Super+D` | `mg-animate` (`[wm-actions]` disabled) | Toggle show desktop (staggered sweep down & spring restore; IPC `mg-animate/show-desktop`) |
| `Alt+Tab` / `Alt+Shift+Tab` | `mg-switcher` (`[mg-switcher]`) | Next/prev window (Material Glass floating overlay after `overlay_delay_ms`, instant zero-animation focus) |
| `Alt+\`` / `Alt+Shift+\`` | `[fast-switcher]` | Fast window switcher |
| `Super+Alt` + scroll | `[zoom]` | Screen zoom |
| `Super+R` | `[command]` | `qs -c material-glass ipc call shell toggleSpotlight` |
| `Super+V` | `[command]` | `qs -c material-glass ipc call shell toggleClipboard` |
| `Super+W` | `[command]` | `qs -c material-glass ipc call shell toggleWidgets` |
| `Super+N` | `[command]` | `qs -c material-glass ipc call shell toggleCalendar` |
| `Super` / `Super+C` | `[command]` | `qs -c material-glass ipc call shell toggleControlCenter` |
| `Super+P` | `[command]` | `qs -c material-glass ipc call shell toggleDisplays` |
| `Super+Enter` / `Super+T` | `[command]` | `kitty` |
| `Super+E` | `[command]` | `env -u GTK_THEME nautilus` |
| `Super+B` | `[command]` | `gtk-launch helium.desktop` |
| `Super+L` | `[command]` | `sh -c 'qs -c material-glass ipc call shell lock \|\| exec hyprlock'` |
| `Print` / `Super+Shift+S` / `Super+Shift+4` | `[command]` | `/home/lordofthesticks/.local/bin/wf-screenshot area` |
| `Super+Print` / `Shift+Print` / `Super+Shift+3` | `[command]` | `/home/lordofthesticks/.local/bin/wf-screenshot full` |
| `XF86AudioRaiseVolume` (repeatable) | `[command]` | `wpctl set-volume -l 1.25 @DEFAULT_AUDIO_SINK@ 5%+ && qs -c material-glass ipc call shell showVolumeOsd` |
| `XF86AudioLowerVolume` (repeatable) | `[command]` | `wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%- && qs -c material-glass ipc call shell showVolumeOsd` |
| `XF86AudioMute` | `[command]` | `wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle && qs -c material-glass ipc call shell showVolumeOsd` |
| `KEY_MICMUTE` / `KEY_F20` (`Fn+F4`) | `[command]` | `wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle && qs -c material-glass ipc call shell showMicOsd` |
| `XF86MonBrightnessUp` (repeatable) | `[command]` | `brightnessctl set 5%+ -q && qs -c material-glass ipc call shell showBrightnessOsd` |
| `XF86MonBrightnessDown` (repeatable) | `[command]` | `brightnessctl set 5%- -q && qs -c material-glass ipc call shell showBrightnessOsd` |
| `KEY_KBDILLUMUP` / `KEY_KBDILLUMDOWN` (repeatable) | `[command]` | `brightnessctl -d '*kbd_backlight*' set 1+/- -q && qs -c material-glass ipc call shell showKbdBrightnessOsd` (EC `Fn+Space` changes are also auto-monitored by `SystemService`) |
| `KEY_KBDILLUMTOGGLE` | `[command]` | `qs -c material-glass ipc call shell showKbdBrightnessOsd` |
| `XF86AudioPlay` | `[command]` | `playerctl play-pause` |
| `XF86AudioNext` | `[command]` | `playerctl next` |
| `XF86AudioPrev` | `[command]` | `playerctl previous` |

---

## 4. `config/hyprlock.conf`

Symlinked to `~/.config/hypr/hyprlock.conf`. Retained as an automatic fallback locker when Quickshell is unavailable (`Super+L` tries `qs -c material-glass ipc call shell lock` first and falls back to `hyprlock`). Primary locking is handled natively by `quickshell/modules/LockScreen.qml` (`WlSessionLock` + `PamContext` in `LockState.qml`) via `Super+L`, `ControlCenter.qml`, `SettingsPopover.qml`, and `shell.qml`'s `IdleMonitor`.

| Section | Key Settings |
|---|---|
| `general` | `hide_cursor = false`, `grace = 2`, `no_fade_in = false` |
| `background` | `path = screenshot` (blurred live capture, NOT `wf-wallpaper`), `blur_passes = 4`, `blur_size = 7`, `noise = 0.012`, `contrast = 0.92`, `brightness = 0.72`, `vibrancy = 0.22` |
| `label` (date) | `cmd[update:60000] date +"%A, %B %-d"`, `Adwaita Sans Bold` `20`, `rgba(235, 240, 250, 0.85)`, pos `(0, 295)` center/center |
| `label` (clock) | `$TIME` (native Hyprlock 24h clock, zero subprocess forks), `Adwaita Sans Bold` `96`, `rgba(255, 255, 255, 0.96)`, shadow passes `2` size `6` `rgba(0, 0, 0, 0.35)`, pos `(0, 200)` center/center |
| `label` (user) | `$USER`, `Adwaita Sans Medium` `15`, `rgba(240, 244, 252, 0.92)`, pos `(0, -145)` center/center |
| `input-field` | size `260x42`, `rounding = 21`, `outline_thickness = 1`, `dots_size = 0.24`, `dots_spacing = 0.26`, `dots_center = true`, `outer_color = rgba(255, 255, 255, 0.24)`, `inner_color = rgba(22, 24, 34, 0.55)`, `font_color = rgba(248, 250, 255, 0.95)`, `fade_on_empty = false`, `placeholder_text = <span foreground="##b4bfd4">Enter Password</span>`, `check_color = rgba(114, 178, 255, 0.85)`, `fail_color = rgba(255, 102, 114, 0.9)`, `fail_text = <i>$FAIL ($ATTEMPTS)</i>`, pos `(0, -195)` center/center |

---

## 5. Runtime State (`~/.local/state/material-glass/`)

Not tracked in git. Created automatically on first write.

| File | Format / Schema | Default (if absent) | Readers | Writers | Timing |
|---|---|---|---|---|---|
| `pinned-apps.json` | JSON array of `{ id: string, label: string, icon: string, fallbackCmd: string[] }` | 8 apps from `ShellState.defaultPinnedApps()`: Nautilus, Helium, Kitty, Zed, Antigravity, Vesktop, YT Music, Settings | `ShellState.qml` (`pinnedFile` `FileView` on startup) | `ShellState.savePinnedApps()` via `python3 -c` | Immediate on pin / unpin / move / reset |
| `settings.json` | `{ "liquidGlassEnabled": bool, "dockAutoHide": bool }` | `{ "liquidGlassEnabled": true, "dockAutoHide": true }` | `ShellState.qml` (`settingsFile` `FileView` on startup) | `ShellState.saveSettings()` via `python3 -c` | Immediate on toggle in `DockContextMenu.qml` |
| `displays.json` | `{ "extendSide": "right"\|"left"\|"above"\|"below", "lastMode": string, "customLayouts": { "<outputs>": { "<name>": [x, y] } } }` | `{ "extendSide": "right" }` | `bin/wf-displays` (`status` / `apply`) | `bin/wf-displays apply` / `set-positions` (atomic write) | Immediate on display mode, preset, or canvas drag change |
| `wallpaper` | Plain text absolute file path (no trailing newline) mirroring the active mode's wallpaper | `~/Pictures/Wallpapers/unika.png` (dark fallback) | `bin/wf-wallpaper` (migration/mirror), `ShellState.qml` (`legacyWpStateFile` fallback) | `bin/wf-wallpaper`, `ShellState.onActiveThemeModeChanged` (`wpActiveMirror`) | Immediate on active mode change or wallpaper set |
| `wallpaper-dark` | Plain text absolute file path (no trailing newline) for dark mode | `~/Pictures/Wallpapers/unika.png` (or legacy `wallpaper`, else first image found) | `bin/wf-wallpaper`, `ShellState.qml` (`darkWpStateFile`) | `bin/wf-wallpaper set --mode dark`, `ShellState.setWallpaper(path, "dark")` | Immediate on dark wallpaper change or restore |
| `wallpaper-light` | Plain text absolute file path (no trailing newline) for light mode | `~/Pictures/Wallpapers/strivemay.png` (else 2nd sorted image, else dark default) | `bin/wf-wallpaper`, `ShellState.qml` (`lightWpStateFile`) | `bin/wf-wallpaper set --mode light`, `ShellState.setWallpaper(path, "light")` | Immediate on light wallpaper change or restore |
| `theme.json` | JSON `{ ok, backend, source, image, schemeType, mode, gnomeAccent, colors: { ... }, palettes: { dark: { ... }, light: { ... } } }` | Generated on first `wf-theme apply` | `Theme.qml` (`stateFile` startup hydration & instant mode switching), `bin/wf-theme current` | `bin/wf-theme apply` (atomic write) | Immediate on playing album art / wallpaper / `shell.json` theme change |

**Generated caches & live system theme outputs (not tracked in git):**
- `~/.cache/material-glass/art/` — downloaded remote album art cache (max 32 files).
- `~/.cache/material-glass/palettes/` — extracted Material 3 palette JSON cache (max 64 files).
- `~/.cache/material-glass/cliphist/` — decoded image preview thumbnails for `ClipboardPopover.qml` (up to 24 newest image entries, auto-pruned on refresh and wiped on Clear).
- `~/.config/gtk-4.0/colors.css` (imported from `gtk.css`) — dual-mode Material 3 `@define-color` overrides (light defaults + `@media (prefers-color-scheme: dark)` dark block) written by `bin/wf-theme` for live GTK 4 / libadwaita switching.
- `~/.local/share/themes/Material-Glass/` & `~/.local/share/themes/Material-Glass-dark/` (`index.theme` + `gtk-3.0/gtk.css`) — switchable Material 3 GTK 3 themes (importing built-in Adwaita light/dark) written by `bin/wf-theme`; `~/.config/gtk-3.0/colors.css` is kept as a comment stub so user-priority CSS never blocks live swaps.
- `~/.config/gtk-3.0/settings.ini` `[Settings]` — `gtk-theme-name` (`Material-Glass`/`Material-Glass-dark`) written by `bin/wf-theme`; `gtk-application-prefer-dark-theme` is removed from both `gtk-3.0/settings.ini` and `gtk-4.0/settings.ini` (and `gtk-theme-name` from `gtk-4.0/settings.ini`) so running apps follow live portal/`gsettings` switches.
- GNOME `gsettings` `org.gnome.desktop.interface` (`accent-color`, `color-scheme`, `gtk-theme` = `Material-Glass`/`Material-Glass-dark`) & Wayfire live in-memory decoration/core/vswipe/vswitch/expo/scale colors updated by `bin/wf-theme`.

> **Pitfall:** `ShellState.toggleWobbly()`, `wf-ipc vwidth`, and `SettingsPopover.qml` modify `~/.config/wayfire.ini`, `~/.config/hypr/hyprlock.conf`, `~/.config/material-glass/shell.json`, and `~/.config/material-glass/liquid-glass.json` through their symlinks (updating the tracked repo files in `config/` while keeping symlinks intact via `os.path.realpath`).
