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

Symlinked to `~/.config/material-glass/liquid-glass.json`. **Hot-reloads live on save** via `GlassConfig.qml` (`FileView` with `watchChanges: true` + `60ms` debounce) and can also be edited live via the GUI in `SettingsPopover.qml` (debounced symlink-safe atomic writes via `GlassConfig.saveConfig()`). Supports JS-style `//` and `/* */` comments (stripped by `GlassConfig._stripJsonComments`), grouped keys, flat JSON, or presets exported directly from [liquid-glass-studio](https://github.com/iyinchao/liquid-glass-studio) (`{ "controls": { ... } }`).

> **Note:** Several values in `config/liquid-glass.json` override the fallback defaults coded inside `GlassConfig.qml` (both are listed below).

### Top-Level Parameters

| Group | Key | Type | File Value | `GlassConfig.qml` Default | Range / Units | Description |
|---|---|---|---|---|---|---|
| `shape` | `shapeSmoothing` | number | `100` | `100` | `0..100` | Apple G2 continuous-curvature corner smoothing (%) |
| `material` | `refThickness` | number | `24` | `24` | `1..80` px | Curved bezel refraction thickness |
| `material` | `refDistance` | number | `0.05` | `0.055` | `0..0.2` | Refraction UV displacement strength |
| `material` | `refFactor` | number | `1.45` | `1.45` | `1..4` (IOR) | Index of refraction for Snell's law |
| `material` | `refDispersion` | number | `10` | `8` | `0..50` | RGB chromatic dispersion strength |
| `material` | `tint` | `{r,g,b,a}` | `{28,34,48,0.1}` | `{16,20,32,0.14}` | `r,g,b`: `0..255`, `a`: `0..1` | Glass tint color (shader applies `tint.a * 0.8 + scrim`) |
| `material` | `adaptiveScrim` | number | `0.12` | `0.18` | `0..1` | Extra darkening over bright background pixels (`0` = exact studio) |
| `material` | `blurRadius` | number | `5` | `18` | `0..200` px | Frosted blur radius (also drives `LiquidGlassBackdrop.blurStrength = blurRadius / 20`) |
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

### Per-Surface Overrides (`surfaces.<name>`)
Keys inside `surfaces` use **flat** parameter names (no group nesting). Resolved by `GlassConfig.val(surfaceName, key, fallback)`, `tintFor(surfaceName)`, and `shadowPosFor(surfaceName)`.

| Surface | Used By | Overrides in `config/liquid-glass.json` |
|---|---|---|
| `bar` | `TopBar.qml` (`barMode: true`) | `refThickness: 12`, `refDistance: 0.022`, `refDispersion: 4`, `glareFactor: 18`, `refFresnelFactor: 14`, `darkEdgeFactor: 0`, `shadowFactor: 0`, `envRimStrength: 0.25`, `hemiSkyStrength: 0.12`, `hemiAccentRimStrength: 0.12`, `pointerStrength: 0.28`, `pointerSurfaceBloom: 0.06` |
| `dock` | `Dock.qml` (`surface: "dock"`) | `refThickness: 22`, `refFactor: 1.48`, `glareFactor: 48`, `shadowFactor: 28`, `shadowExpand: 18`, `shadowPosition: {x: 0, y: -4}` |
| `popover` | `SystemMenuPopover`, `WeatherPopover`, `ControlCenter`, `CalendarNotifPopover`, `NotificationsPopover`, `SpotlightOverlay`, `DockContextMenu`, `SettingsPopover`, `NotificationToasts`, `OsdOverlay` (`elevated: true`) | `{}` (inherits all top-level defaults) |
| `widget` | `DesktopWidgets.qml` (`widgetSurface: true`) | `tint: {r: 24, g: 30, b: 44, a: 0.09}`, `shadowFactor: 0` |

> **Studio Preset Import Fallback:** If a loaded JSON has a top-level `controls` key and no `surfaces` key, `GlassConfig` automatically sets `surfaces.bar` (`refThickness <= 12`, `refDistance <= 0.024`, `glareFactor <= 28`, `darkEdgeFactor: 0`, `shadowFactor: 0`) and `surfaces.widget` (`shadowFactor: 0`).

---

## 2. `config/shell.json`

Symlinked to `~/.config/material-glass/shell.json`. **Hot-reloads live on save** via `ShellConfig.qml` (`FileView` with `watchChanges: true` + `60ms` debounce) and can also be edited live via `SettingsPopover.qml` (`ShellConfig.setSetting()` / `saveConfig()`). Supports `//` and `/* */` comments.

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
| `topBar.media.animate` | bool | `true` | `true` | — | Retained in `ShellConfig` schema (top-bar media pill was replaced by weather pill) |
| `workspaces.dynamic` | bool | `true` | `true` | — | `WayfireService.reconcileDynamicWorkspaces()` |
| `workspaces.minCount` | int | `2` | `2` | clamped `1..12` | `WayfireService.reconcileDynamicWorkspaces()` |
| `workspaces.maxCount` | int | `9` | `9` | clamped `minCount..12` | `WayfireService.reconcileDynamicWorkspaces()` |
| `theme.dynamicFromAudio` | bool | `true` | `true` | — | `Theme.qml` (when `true`, playing album art overrides wallpaper Material 3 palette) |
| `theme.schemeType` | string | `"scheme-tonal-spot"` | `"scheme-tonal-spot"` | Valid `matugen` scheme (`scheme-tonal-spot`, `scheme-vibrant`, `scheme-expressive`, `scheme-fidelity`, `scheme-content`, `scheme-fruit-salad`, `scheme-monochrome`, `scheme-neutral`, `scheme-rainbow`, `scheme-smart`) | `Theme.qml` -> `wf-theme --type` |
| `theme.applySystem` | bool | `true` | `true` | — | `Theme.qml` (when `false`, passes `--no-system` so GTK/GNOME/Wayfire are untouched) |

---

## 3. `config/wayfire.ini`

Symlinked to `~/.config/wayfire.ini`. Auto-reloaded on save (`[workarounds] auto_reload_config = true`, `config_reload_delay = 40`). Key visual, animation, blur, display, overview, idle, and input options can also be edited live via `SettingsPopover.qml` (Wayfire tab).

### `[core]`
- **Active plugins (32):**
  `alpha`, `animate`, `autostart`, `blur`, `command`, `material-glass-decor`, `expo`, `extra-gestures`, `fast-switcher`, `foreign-toplevel`, `grid`, `gtk-shell`, `idle`, `ipc`, `ipc-rules`, `move`, `oswitch`, `place`, `preserve-output`, `resize`, `scale`, `scale-title-filter`, `session-lock`, `shortcuts-inhibit`, `switcher`, `vswipe`, `vswitch`, `window-rules`, `wm-actions`, `xdg-activation`, `zoom`, `wobbly`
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
- `00_env = dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP WAYFIRE_SOCKET`
- `01_polkit = /usr/libexec/lxqt-policykit-agent`
- `02_wallpaper = /home/lordofthesticks/.local/bin/wf-wallpaper restore`
- `03_quickshell = qs -c material-glass`
- `04_cliphist = wl-paste --watch cliphist store`
- `05_gestures = /home/lordofthesticks/.local/bin/wf-touchpad-gestures`

### `[input]`
- `xkb_layout = us`, `kb_repeat_delay = 320`, `kb_repeat_rate = 38`
- `cursor_theme = Bibata-Modern-Classic`, `cursor_size = 24`
- `tap_to_click = true`, `tap_and_drag = true`, `natural_scroll = true`, `disable_touchpad_while_typing = true`
- `gesture_sensitivity = 1.15`, `touchpad_scroll_speed = 1.0`, `mouse_natural_scroll = false`

### `[animate]`
- `open_animation = zoom`, `close_animation = zoom`, `minimize_animation = squeezimize`
- `enabled_for = (type equals "toplevel" | (type equals "x-or" & focusable equals true))`
- `duration = 260ms sigmoid`, `startup_duration = 500ms sigmoid`
- `fade_enabled_for = (type equals "overlay" & !(app_id equals "selection"))`, `fade_duration = 180ms sigmoid` (excludes `slurp`'s `"selection"` overlay so its border doesn't linger during `grim` capture)
- `zoom_enabled_for = none`, `zoom_duration = 260ms sigmoid`, `squeezimize_duration = 220ms sigmoid`

### `[blur]`
- `method = kawase`, `blur_by_default = type is "toplevel"`
- `kawase_offset = 2.0`, `kawase_degrade = 2`, `kawase_iterations = 3`, `saturation = 1.18`

### `[decoration]` (read by custom `libmaterial-glass-decor.so`)
- `font = Adwaita Sans`, `font_color = \#f4f6fbff`
- `title_height = 34`, `border_size = 2`
- `button_order = minimize maximize close`
- `active_color = \#161923f2`, `inactive_color = \#10121ae6`
- Note: Plugin also reads `decoration/ignore_views` and `decoration/forced_views` (not set in `wayfire.ini`, so Wayfire defaults apply).

### `[expo]`
- `toggle = <super> KEY_A | <super> KEY_TAB`
- `background = \#0a0c12ee`, `duration = 260ms sigmoid`, `offset = 16`, `keyboard_interaction = true`, `inactive_brightness = 0.72`, `transition_length = 220`

### `[scale]` & `[scale-title-filter]`
- `toggle = <super> KEY_S`, `toggle_all = <super> KEY_GRAVE | swipe up 3`
- `duration = 260ms sigmoid`, `spacing = 44`, `outer_margin = 48`
- `inactive_alpha = 0.85`, `minimized_alpha = 0.55`, `include_minimized = true`, `middle_click_close = true`
- `title_overlay = all`, `title_font_size = 14`, `title_position = center`, `bg_color = \#0b0d14cc`, `text_color = \#f5f7faff`
- `[scale-title-filter]`: `bg_color = \#161923ee`, `text_color = \#ffffffff`, `font_size = 22`, `overlay = true`, `share_filter = false`

### `[vswipe]` & `[vswitch]`
- `[vswipe]`: `enable_horizontal = true`, `enable_vertical = false`, `enable_smooth_transition = true`, `fingers = 3`, `duration = 240ms sigmoid`, `gap = 28.0`, `threshold = 0.30`, `delta_threshold = 20.0`, `background = \#0b0d14ff`
- `[vswitch]`: `duration = 260ms sigmoid`, `gap = 24`, `background = \#0b0d14ff`, `wraparound = false`

### `[place]`, `[move]`, `[resize]`, `[grid]`, `[wm-actions]`, `[switcher]`, `[fast-switcher]`, `[zoom]`, `[idle]`, `[workarounds]`
- `[place]`: `mode = center`
- `[move]`: `activate = <super> BTN_LEFT`, `enable_snap = true`, `enable_snap_off = true`, `snap_threshold = 12`, `quarter_snap_threshold = 45`, `workspace_switch_after = 400`
- `[resize]`: `activate = <super> BTN_RIGHT`
- `[grid]`: `duration = 240ms sigmoid`, `type = crossfade`
- `[switcher]`: `speed = 260ms sigmoid`, `view_thumbnail_scale = 0.85`, `view_thumbnail_rotation = 26`
- `[fast-switcher]`: `inactive_alpha = 0.72`
- `[zoom]`: `modifier = <super> <alt>`, `speed = 0.01`, `smoothing_duration = 240`
- `[idle]`: `dpms_timeout = 600`, `screensaver_timeout = 300`, `toggle = none`
- `[workarounds]`: `auto_reload_config = true`, `config_reload_delay = 40`, `keep_last_toplevel_activated = true`, `all_dialogs_modal = false`

### Complete Keybind & Gesture Reference

| Binding | Section | Action / Command |
|---|---|---|
| `Super+Q` / `Alt+F4` | `[core]` | Close active window (`close_top_view`) |
| `Ctrl+Alt+Backspace` | `[core]` | Exit Wayfire |
| `Super+A` / `Super+Tab` | `[expo]` | Toggle Mission Control workspace overview |
| `Super+S` | `[scale]` | Toggle window spread (current workspace) |
| `Super+\`` / `3-finger swipe up` | `[scale]` + `wf-touchpad-gestures` | Toggle all-workspace window spread |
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
| `Super+D` | `[wm-actions]` | Toggle show desktop |
| `Alt+Tab` / `Alt+Shift+Tab` | `[switcher]` | Next/prev window (thumbnail switcher) |
| `Alt+\`` / `Alt+Shift+\`` | `[fast-switcher]` | Fast window switcher |
| `Super+Alt` + scroll | `[zoom]` | Screen zoom |
| `Super+Space` / `Alt+Space` / tap `Super` | `[command]` | `qs -c material-glass ipc call shell toggleSpotlight` |
| `Super+W` | `[command]` | `qs -c material-glass ipc call shell toggleWidgets` |
| `Super+N` | `[command]` | `qs -c material-glass ipc call shell toggleCalendar` |
| `Super+C` | `[command]` | `qs -c material-glass ipc call shell toggleControlCenter` |
| `Super+Enter` / `Super+T` | `[command]` | `kitty` |
| `Super+E` | `[command]` | `nautilus` |
| `Super+B` | `[command]` | `gtk-launch helium.desktop` |
| `Super+L` | `[command]` | `hyprlock` |
| `Print` / `Super+Shift+S` / `Super+Shift+4` | `[command]` | `/home/lordofthesticks/.local/bin/wf-screenshot area` |
| `Shift+Print` / `Super+Shift+3` | `[command]` | `/home/lordofthesticks/.local/bin/wf-screenshot full` |
| `XF86AudioRaiseVolume` (repeatable) | `[command]` | `wpctl set-volume -l 1.25 @DEFAULT_AUDIO_SINK@ 5%+ && qs -c material-glass ipc call shell showVolumeOsd` |
| `XF86AudioLowerVolume` (repeatable) | `[command]` | `wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%- && qs -c material-glass ipc call shell showVolumeOsd` |
| `XF86AudioMute` | `[command]` | `wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle && qs -c material-glass ipc call shell showVolumeOsd` |
| `XF86MonBrightnessUp` (repeatable) | `[command]` | `brightnessctl set 5%+ -q && qs -c material-glass ipc call shell showBrightnessOsd` |
| `XF86MonBrightnessDown` (repeatable) | `[command]` | `brightnessctl set 5%- -q && qs -c material-glass ipc call shell showBrightnessOsd` |
| `XF86AudioPlay` | `[command]` | `playerctl play-pause` |
| `XF86AudioNext` | `[command]` | `playerctl next` |
| `XF86AudioPrev` | `[command]` | `playerctl previous` |

---

## 4. `config/hyprlock.conf`

Symlinked to `~/.config/hypr/hyprlock.conf`. Launched by `Super+L`, `ControlCenter.qml`, `SystemMenuPopover.qml`, or `SettingsPopover.qml` (Lock Screen tab, which also edits `general`, `background`, and `input-field` parameters).

| Section | Key Settings |
|---|---|
| `general` | `hide_cursor = false`, `grace = 2`, `no_fade_in = false` |
| `background` | `path = screenshot` (blurred live capture, NOT `wf-wallpaper`), `blur_passes = 4`, `blur_size = 7`, `noise = 0.012`, `contrast = 0.92`, `brightness = 0.72`, `vibrancy = 0.22` |
| `label` (date) | `cmd[update:1000] date +"%A, %B %-d"`, `Adwaita Sans Bold` `20`, `rgba(235, 240, 250, 0.85)`, pos `(0, 295)` center/center |
| `label` (clock) | `cmd[update:1000] date +"%H:%M"`, `Adwaita Sans Bold` `96`, `rgba(255, 255, 255, 0.96)`, shadow passes `2` size `6` `rgba(0, 0, 0, 0.35)`, pos `(0, 200)` center/center |
| `label` (user) | `$USER`, `Adwaita Sans Medium` `15`, `rgba(240, 244, 252, 0.92)`, pos `(0, -145)` center/center |
| `input-field` | size `260x42`, `rounding = 21`, `outline_thickness = 1`, `dots_size = 0.24`, `dots_spacing = 0.26`, `dots_center = true`, `outer_color = rgba(255, 255, 255, 0.24)`, `inner_color = rgba(22, 24, 34, 0.55)`, `font_color = rgba(248, 250, 255, 0.95)`, `fade_on_empty = false`, `placeholder_text = <span foreground="##b4bfd4">Enter Password</span>`, `check_color = rgba(114, 178, 255, 0.85)`, `fail_color = rgba(255, 102, 114, 0.9)`, `fail_text = <i>$FAIL ($ATTEMPTS)</i>`, pos `(0, -195)` center/center |

---

## 5. Runtime State (`~/.local/state/material-glass/`)

Not tracked in git. Created automatically on first write.

| File | Format / Schema | Default (if absent) | Readers | Writers | Timing |
|---|---|---|---|---|---|
| `pinned-apps.json` | JSON array of `{ id: string, label: string, icon: string, fallbackCmd: string[] }` | 8 apps from `ShellState.defaultPinnedApps()`: Nautilus, Helium, Kitty, Zed, Antigravity, Vesktop, YT Music, Settings | `ShellState.qml` (`pinnedLoader` on startup) | `ShellState.savePinnedApps()` via `python3 -c` | Immediate on pin / unpin / move / reset |
| `settings.json` | `{ "liquidGlassEnabled": bool, "dockAutoHide": bool }` | `{ "liquidGlassEnabled": true, "dockAutoHide": true }` | `ShellState.qml` (`settingsLoader` on startup) | `ShellState.saveSettings()` via `python3 -c` | Immediate on toggle in `DockContextMenu.qml` |
| `wallpaper` | Plain text absolute file path (no trailing newline) | `~/Pictures/Wallpapers/unika.png`, else first image found in `~/Pictures/Wallpapers` or `/usr/share/backgrounds/gnome` | `bin/wf-wallpaper` (`restore`/`current`), `ShellState.qml` (`wpCurrentProc`) | `bin/wf-wallpaper <path>` (and `restore`) | Immediate on wallpaper change or restore |
| `theme.json` | JSON `{ ok, backend, source, image, schemeType, mode, gnomeAccent, colors: { ... } }` | Generated on first `wf-theme apply` | `Theme.qml` (`stateFile` startup hydration), `bin/wf-theme current` | `bin/wf-theme apply` (atomic write) | Immediate on playing album art / wallpaper / `shell.json` theme change |

**Generated caches & live system theme outputs (not tracked in git):**
- `~/.cache/material-glass/art/` — downloaded remote album art cache (max 32 files).
- `~/.cache/material-glass/palettes/` — extracted Material 3 palette JSON cache (max 64 files).
- `~/.config/gtk-4.0/colors.css` & `~/.config/gtk-3.0/colors.css` (imported from each `gtk.css`) — Material 3 `@define-color` overrides written by `bin/wf-theme`.
- GNOME `gsettings` `org.gnome.desktop.interface accent-color` & Wayfire live in-memory decoration/expo/scale colors updated by `bin/wf-theme`.

> **Pitfall:** `ShellState.toggleWobbly()`, `wf-ipc vwidth`, and `SettingsPopover.qml` modify `~/.config/wayfire.ini`, `~/.config/hypr/hyprlock.conf`, `~/.config/material-glass/shell.json`, and `~/.config/material-glass/liquid-glass.json` through their symlinks (updating the tracked repo files in `config/` while keeping symlinks intact via `os.path.realpath`).
