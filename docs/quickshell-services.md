# Quickshell Services (`quickshell/services/`)

All 7 singletons are registered in `quickshell/services/qmldir` (`module services`) and imported from modules/components via `import "../services"` (or `import "./services"` from `shell.qml`).

Related docs:
- [INDEX.md](INDEX.md) — Master file map
- [config-and-state.md](config-and-state.md) — JSON config schemas & `~/.local/state/material-glass/`
- [cli-tools.md](cli-tools.md) — `wf-ipc` & `wf-wallpaper`
- [quickshell-components.md](quickshell-components.md) — Consumers (`GlassCard`, `LiquidGlassBackdrop`, etc.)
- [quickshell-modules.md](quickshell-modules.md) — UI modules consuming these services

---

## `qmldir` Registration
```
module services
singleton Theme 1.0 Theme.qml
singleton ShellState 1.0 ShellState.qml
singleton WayfireService 1.0 WayfireService.qml
singleton SystemService 1.0 SystemService.qml
singleton NotifService 1.0 NotifService.qml
singleton GlassConfig 1.0 GlassConfig.qml
singleton GlassBridge 1.0 GlassBridge.qml
singleton GlassPhysics 1.0 GlassPhysics.qml
singleton ShellConfig 1.0 ShellConfig.qml
singleton AntigravityService 1.0 AntigravityService.qml
singleton IslandService 1.0 IslandService.qml
```

---

## 1. `Theme` (`quickshell/services/Theme.qml`)

Design tokens, typography, radii, animation timings, **light/dark mode with time-of-day auto-scheduling**, and **live Material 3 dynamic theming** powered by `~/.local/bin/wf-theme` (`matugen` CLI with `materialyoucolor` fallback).

### Appearance Mode & Time-of-Day Auto-Schedule
- **Schedule source:** Evaluates `SystemService.nowMinuteMs` (zero extra timers) against `ShellConfig.themeLightStart` (default `"07:00"`) and `ShellConfig.themeDarkStart` (default `"19:00"`), supporting both daytime (`lightStart < darkStart`) and overnight (`lightStart > darkStart`) ranges (falling back to `ShellConfig.themeMode` when equal).
- **Manual override behavior:** Calling `setMode()`/`toggleMode()` while `ShellConfig.themeAutoSchedule` is `true` sets `_manualOverrideMode` and snapshots `_overrideBaselineScheduled = scheduledMode`; when `scheduledMode` next crosses a boundary, `_manualOverrideMode` clears automatically so the schedule resumes. Changing `ShellConfig.themeAutoSchedule` or `ShellConfig.themeMode` also clears `_manualOverrideMode`.
- **Mode propagation & instant palette swap:** `onEffectiveModeChanged` writes `ShellState.activeThemeMode = effectiveMode`, immediately applies `_cachedPalettes[effectiveMode] || _defaultPalette(effectiveMode)` at `t = 0ms` (so every surface begins transitioning in lockstep without waiting for `wf-theme`), and calls `scheduleThemeSync(true)` (`25ms` debounce). `Component.onCompleted` initializes `ShellState.activeThemeMode` and calls `scheduleThemeSync()`.
- **Signals:** `systemThemeApplied(string mode)` — emitted after `wf-theme` finishes updating GTK/GNOME/Qt/Wayfire so live `ScreencopyView` backdrops (`OverlayHost`, `Dock`) can recapture after running apps finish repainting.

### Material 3 Dynamic Source & Lifecycle
- **Source priority:**
  1. When `ShellConfig.themeDynamicFromAudio && SystemService.mediaPlaying && SystemService.mediaArtUrl !== ""` -> extracts Material 3 palette from the active track's album art (`schemeSource: "album"`).
  2. Otherwise, when `ShellState.currentWallpaper !== ""` -> extracts Material 3 palette from the active mode's wallpaper (`schemeSource: "wallpaper"`).
  3. On startup, `stateFile` (`FileView`, `preload: true`) hydrates `_cachedPalettes` (`dark` & `light` maps) from `~/.local/state/material-glass/theme.json` and immediately applies the active mode's palette.
- **Debouncing & Coalescing:**
  - `themeDebounceTimer` debounces changes (`25ms` immediate on mode toggle; `120ms` normal; `450ms` when falling back from `"album"` to `"wallpaper"` so track skips do not flash the wallpaper palette).
  - Deduplicates via `desiredKey` (`desiredSource|desiredTarget|themeSchemeType|effectiveMode|themeApplySystem`) against `_appliedKey`, coalescing overlapping changes with `_queuedSync`.
  - `_applyPaletteJson` caches both `palettes.dark` and `palettes.light` into `_cachedPalettes`, and guards live `m3*` writes with `(!d.mode || d.mode === root.effectiveMode)` so stale in-flight subprocesses cannot overwrite a newer mode toggle.
  - If an `"album"` fetch/extract fails, `themeProc` automatically falls back to `ShellState.currentWallpaper`.
- **Smooth Transitions:** All 27 Material 3 palette color properties, the 4 mode-tuned semantic status colors (`green`, `amber`, `orange`, `red`), and `lightProgress` (`0` dark <-> `1` light) animate over `450ms Easing.InOutCubic`.

### Functions
- `_parseMinutes(hhmm, fallbackMin)`: parses 24h `HH:MM` into minutes since midnight.
- `setMode(mode)` / `toggleMode()`: switches between `"dark"` and `"light"` (stores temporary session override if auto-schedule is enabled; else persists via `ShellConfig.setSetting("themeMode", m)`).
- `_defaultPalette(mode)` / `_applyColorMap(c)`: built-in Material 3 dark/light fallback palettes and live `m3*` token applier for zero-lag mode switches.
- `_applyPaletteJson(raw)`: parses `wf-theme` JSON output, updates `_cachedPalettes`, and assigns live Material 3 tokens when `d.mode === effectiveMode` plus `schemeSource`, `themeBackend`, `gnomeAccent`.
- `scheduleThemeSync(immediate)`: restarts `themeDebounceTimer` (`25ms` when `immediate`, else `450ms`/`120ms`) when `desiredKey !== _appliedKey`.
- `_runThemeSync(forceSource, forceTarget)`: spawns `themeProc` (`wf-theme apply <target> --source <src> --type <scheme> --mode <effectiveMode> [--no-system]`).

### Properties

| Property | Type | Value / Formula |
|---|---|---|
| `fontSans` | `readonly string` | `"Adwaita Sans"` |
| `fontMono` | `readonly string` | `"JetBrainsMono Nerd Font"` |
| `fontIcon` | `readonly string` | `"Material Symbols Rounded"` |
| `themeBin` / `statePath` | `readonly string` | `$HOME/.local/bin/wf-theme` / `~/.local/state/material-glass/theme.json` |
| `scheduledMode` / `effectiveMode` | `readonly string` | `"dark"\|"light"` (auto-schedule vs manual/override) |
| `isLight` / `isDark` | `readonly bool` | `effectiveMode === "light"` / `!isLight` |
| `lightProgress` | `real` | `isLight ? 1.0 : 0.0` (animated `450ms InOutCubic` for continuous glass/shader blending) |
| `schemeSource` / `themeBackend` / `gnomeAccent` | `string` | `"fallback"\|"wallpaper"\|"album"`, `"matugen"\|"materialyoucolor"\|""`, GNOME accent enum |
| `useAlbumTheme` | `readonly bool` | `ShellConfig.themeDynamicFromAudio && SystemService.mediaPlaying && SystemService.mediaArtUrl !== ""` |
| `desiredSource` / `desiredTarget` / `desiredKey` | `readonly string` | Active target resolution & dedup key (includes `effectiveMode`) |
| Material 3 palette tokens (animated `450ms InOutCubic`, `m3`-prefixed to avoid QML `on<Signal>` collisions) | `color` | `fallbackAccent`, `m3SourceColor`, `m3Primary`, `m3OnPrimary`, `m3PrimaryContainer`, `m3OnPrimaryContainer`, `m3Secondary`, `m3OnSecondary`, `m3SecondaryContainer`, `m3OnSecondaryContainer`, `m3Tertiary`, `m3OnTertiary`, `m3TertiaryContainer`, `m3OnTertiaryContainer`, `m3Surface`, `m3SurfaceDim`, `m3SurfaceBright`, `m3SurfaceContainerLowest`, `m3SurfaceContainerLow`, `m3SurfaceContainer`, `m3SurfaceContainerHigh`, `m3SurfaceContainerHighest`, `m3OnSurface`, `m3OnSurfaceVariant`, `m3Outline`, `m3OutlineVariant`, `m3Error`, `m3OnError`, `m3ErrorContainer` |
| `accent` / `accentFg` | `readonly color` | `m3Primary` / `m3OnPrimary` |
| `accentSoft` / `accentStrong` / `accentBorder` | `readonly color` | `accent` at alpha `0.20`/`0.22`, `0.32`/`0.42`, `0.50`/`0.55` (light/dark) |
| `barBg` / `dockBg` | `readonly color` | `m3SurfaceContainerLowest` (`0.78`/`0.76`) / `m3SurfaceContainerLow` (`0.76`/`0.72`) |
| `glassBg` / `glassWidgetBg` / `glassElevated` | `readonly color` | `m3Surface` (`0.84`/`0.84`) / `m3Surface` (`0.72`/`0.70`) / `m3SurfaceContainerLow` (`0.90`/`0.92`) |
| `glassTile` | `readonly color` | Light: `m3SurfaceContainerLowest` (`0.72`); Dark: `m3SurfaceContainerHigh` (`0.30`) |
| `glassTileHover` / `glassTilePressed` | `readonly color` | `m3Primary` at alpha `0.14`/`0.16`, `0.22`/`0.24` (light/dark) |
| `glassBorder` / `glassBorderStrong` | `readonly color` | `m3Outline` at alpha `0.28`/`0.26`, `0.45`/`0.44` (light/dark) |
| `specularTop` / `shadowColor` | `readonly color` | Light: `white (0.72)` / `black (0.20)`; Dark: `m3OnSurface (0.22)` / `black (0.50)` |
| `statusFg` | `readonly color` | Light: `"#ffffff"`; Dark: `"#0e1118"` (foreground on colored active status fills) |
| `trackBg` / `trackBorder` | `readonly color` | Light: `m3OnSurface (0.12 / 0.16)`; Dark: `rgba(0.03,0.04,0.07,0.22)` / `white (0.14)` |
| `inputBg` | `readonly color` | Light: `m3SurfaceContainerLowest (0.72)`; Dark: `rgba(0.04,0.05,0.09,0.42)` |
| `switchTrackOff` / `switchKnobOff` | `readonly color` | Light: `m3OnSurface (0.20)` / `"#ffffff"`; Dark: `white (0.14)` / `"#f0f4ff"` |
| `indicatorStrong` / `indicatorMuted` | `readonly color` | `m3OnSurface` at alpha `0.62`/`0.74` and `0.26`/`0.24` (light/dark) |
| `scrimBg` | `readonly color` | Light: `m3Surface (0.24)`; Dark: `rgba(0.03,0.04,0.07,0.30)` |
| `textPrimary` / `textSecondary` / `textMuted` | `readonly color` | `m3OnSurface` / `m3OnSurfaceVariant` / Light: `m3OnSurface (0.56)`, Dark: `m3Outline` |
| `purple` / `cyan` | `readonly color` | `m3Tertiary` / `m3Secondary` (harmonized with active Material 3 scheme) |
| `green` / `amber` / `orange` / `red` | `color` (animated `450ms`) | Light: `#1b8a4b` / `#b87d00` / `#c85a17` / `#c92a38`; Dark: `#57e389` / `#f8d35c` / `#ff9b54` / `#ff646f` |
| `dangerSoft` / `dangerHover` / `dangerBorder` | `readonly color` | `red` at alpha `0.16`/`0.22`, `0.26`/`0.32`, `0.55` (light/dark) |
| `trafficRed` / `trafficYellow` / `trafficGreen` | `readonly color` | `#ff5f57` / `#febc2e` / `#28c840` |
| `barHeight` | `readonly int` | `34` |
| `radiusXs` / `radiusSm` / `radiusMd` / `radiusLg` / `radiusPill` | `readonly int` | `8` / `12` / `16` / `22` / `999` |
| `animFast` / `animNormal` / `animSlow` | `readonly int` | `140` / `220` / `320` (ms) |

---

## 2. `ShellState` (`quickshell/services/ShellState.qml`)

Central mutable UI state, popover exclusivity, OSD HUD, pinned Dock apps, preferences, wallpaper list/selection, and Wayfire wobbly plugin toggle.

### Properties

| Property | Type | Default | Persistence |
|---|---|---|---|
| `activePopover` | `string` | `""` | Ephemeral; values: `""`, `"island"`, `"system"`, `"weather"`, `"calendar"`, `"notifications"`, `"control"`, `"spotlight"`, `"clipboard"`, `"dockmenu"`, `"settings"`, `"power"`, `"screenshare"` |
| `screenShareRequestId` / `screenShareReplyPath` / `screenShareItems` | `string` / `string` / `var` | `""` / `""` / `[]` | Ephemeral; active `wf-screencast-picker` request metadata & candidate sources |
| `powerAction` | `string` | `""` | Ephemeral; active countdown action (`""`, `"shutdown"`, `"reboot"`) |
| `powerCountdownSec` | `int` | `5` | Ephemeral; remaining whole seconds (`5..1`) for `PowerCountdownOverlay` |
| `powerCountdownDeadlineMs` | `double` | `0` | Ephemeral; wall-clock epoch deadline (`Date.now() + 5000`) |
| `powerCountdownTotalMs` | `readonly int` | `5000` | Ephemeral; total countdown duration in milliseconds |
| `dockMenuData` | `var` | `null` | Ephemeral; `{ mode: "dock"|"pinned"|"unpinned", appId?, label?, icon?, fallbackCmd?, pinnedIndex?, toplevels?, toplevel? }` |
| `dockMenuAnchorX` | `real` | `0` | Ephemeral; logical screen X center of right-clicked dock item |
| `weatherAnchorX` | `real` | `112` | Ephemeral; logical screen left X of the TopBar weather pill (used by `WeatherPopover`) |
| `widgetsVisible` | `bool` | `true` | Ephemeral |
| `dnd` | `bool` | `false` | Ephemeral (not persisted to `settings.json`) |
| `caffeine` | `bool` | `false` | Declared, currently unused by UI |
| `wobblyEnabled` | `bool` | `true` | Mutates `~/.config/wayfire.ini` directly (not read back on startup) |
| `liquidGlassEnabled` | `bool` | `true` | `~/.local/state/material-glass/settings.json` |
| `dockAutoHide` | `bool` | `true` | `~/.local/state/material-glass/settings.json` |
| `pinnedApps` | `var` | `defaultPinnedApps()` (8 entries) | `~/.local/state/material-glass/pinned-apps.json` |
| `activeThemeMode` | `string` | `"dark"` | Synced by `Theme.qml` (avoids circular singleton import) |
| `darkWallpaper` / `lightWallpaper` | `string` | `""` | `~/.local/state/material-glass/wallpaper-{dark,light}` (via `FileView` + `wf-wallpaper current`) |
| `currentWallpaper` | `string` | `""` | Active mode's wallpaper (`_syncCurrentWallpaper()`; mirrored to `wallpaper`) |
| `wallpapers` | `var` | `[]` | Scanned (max 16) from `~/Pictures/Wallpapers`, `~/.local/share/backgrounds`, `/usr/share/backgrounds/gnome` |
| `osdVisible` | `bool` | `false` | Auto-hidden by `osdHideTimer` (`1700ms`) |
| `osdIcon` / `osdLabel` | `string` | `"volume_up"` / `"Volume"` | Ephemeral |
| `osdValue` | `real` | `0.5` | Clamped `0..1` |
| `osdMuted` | `bool` | `false` | Ephemeral |
| `osdText` | `string` | `""` | Optional right-hand value/status text override (`"Off"`, `"Microphone Off"`, etc.) |
| `osdShowBar` | `bool` | `true` | `true`: 256px meter pill; `false`: compact icon + label toggle pill |
| `homeDir` | `readonly string` | `Quickshell.env("HOME") \|\| "/home/lordofthesticks"` | — |
| `stateDir` | `readonly string` | `homeDir + "/.local/state/material-glass"` | — |
| `pinnedPath` / `settingsPath` / `wallpaperStatePath` / `darkWallpaperStatePath` / `lightWallpaperStatePath` | `readonly string` | `stateDir + "/pinned-apps.json"` / `"/settings.json"` / `"/wallpaper"` / `"/wallpaper-dark"` / `"/wallpaper-light"` | — |

### Pinned App Object Schema
```js
{ id: "org.gnome.Nautilus", label: "Files", icon: "org.gnome.Nautilus", fallbackCmd: ["nautilus"] }
```
Default 8 apps: `org.gnome.Nautilus`, `helium`, `kitty`, `dev.zed.Zed`, `antigravity`, `vesktop`, `yt_music`, `org.gnome.Settings` (Zed, Vesktop, YT Music use absolute icon paths under `$HOME`).

### Functions

| Signature | Behavior / Side Effects |
|---|---|
| `defaultPinnedApps()` | Returns fresh array of the 8 default pinned app objects |
| `_normId(s)` | `(s \|\| "").toLowerCase().trim()` |
| `isPinned(appId)` | Substring match (`pid === target \|\| target.indexOf(pid) !== -1 \|\| pid.indexOf(target) !== -1`) |
| `pinApp(appId, label, icon, fallbackCmd)` | Appends if non-empty & not already pinned; calls `savePinnedApps()` |
| `unpinApp(appId)` | Filters out exact/substring matches; calls `savePinnedApps()` |
| `movePinnedApp(index, delta)` | Swaps `index` and `index + delta` if in bounds; calls `savePinnedApps()` |
| `resetPinnedApps()` | Resets to `defaultPinnedApps()` and calls `savePinnedApps()` |
| `savePinnedApps()` | Runs `python3 -c` (`pinnedSaver`) to write JSON to `pinnedPath` |
| `saveSettings()` | Runs `python3 -c` (`settingsSaver`) to write `{ liquidGlassEnabled, dockAutoHide }` |
| `toggleDockAutoHide()` / `toggleLiquidGlass()` | Toggles boolean and calls `saveSettings()` |
| `togglePopover(name)` | Sets `activePopover = (activePopover === name) ? "" : name` |
| `openWeatherPopover(anchorX)` | Updates `weatherAnchorX` (if finite `> 0`) and calls `togglePopover("weather")` |
| `openDockMenu(data, anchorX)` | Sets `dockMenuData`, `dockMenuAnchorX`, `activePopover = "dockmenu"` |
| `closePopovers()` | Cancels any pending power countdown (`cancelPowerAction()`) and sets `activePopover = ""` |
| `requestPowerAction(action)` | Starts a 5-second countdown (`"shutdown"` or `"reboot"`), opens `"power"` overlay, and starts `powerCountdownTimer` |
| `cancelPowerAction()` | Stops `powerCountdownTimer`, clears `powerAction`, and closes `"power"` overlay |
| `executePowerActionNow()` | Immediately cancels timer, clears state, and runs `systemctl poweroff` or `systemctl reboot` |
| `showOsd(icon, label, value, muted, textOverride, showBar)` | Sets OSD props (clamps `value` to `0..1`, optional `textOverride` and `showBar` defaulting to `""` / `true`), sets `osdVisible = true`, restarts `osdHideTimer` (`1700ms`) |
| `_syncCurrentWallpaper()` | Sets `currentWallpaper` to `lightWallpaper \|\| darkWallpaper` in light mode, else `darkWallpaper \|\| lightWallpaper` |
| `syncActiveWallpaperState()` | Persists `currentWallpaper` for `activeThemeMode` via `wf-wallpaper set --mode <activeThemeMode> --state-only` |
| `setWallpaper(path, mode)` | Updates `lightWallpaper` or `darkWallpaper` (defaulting `mode` to `activeThemeMode`), calls `_syncCurrentWallpaper()`, and persists via `wf-wallpaper set --mode <targetMode> --state-only <path>` |
| `refreshWallpapers()` | Re-runs `wpScanner` |
| `toggleWobbly()` | Toggles `wobblyEnabled` and regex-edits `~/.config/wayfire.ini` `plugins = ...` via `python3 -c` |

### FileViews, Processes & Timers
- `osdHideTimer`: `1700ms`, sets `osdVisible = false`.
- `powerCountdownTimer`: `100ms` repeating wall-clock timer updating `powerCountdownSec` and firing `executePowerActionNow()` at deadline (auto-cancelled if `activePopover` leaves `"power"`).
- `pinnedFile`, `settingsFile`, `darkWpStateFile`, `lightWpStateFile` (`preload: true`), and `legacyWpStateFile` (`preload: false`): native `FileView` startup hydrators. `darkWpStateFile` falls back to `legacyWpStateFile`, then `darkWpCurrentProc` (`wf-wallpaper current dark`); `lightWpStateFile` falls back to `lightWpCurrentProc` (`wf-wallpaper current light`).
- `pinnedSaver`, `settingsSaver`, `wpSetter`, `wpActiveMirror`, `wobblyToggleProc`: on-demand `Process` instances (`wpActiveMirror` updates `wallpaper-<mode>` and mirrors `wallpaper` immediately on `onActiveThemeModeChanged`).
- `wpScanner`: lazy-scanned (`running: false` at startup); runs automatically on first `activePopover === "settings"` (when `wallpapers.length === 0`) or explicit `refreshWallpapers()`. Scans `~/Pictures/Wallpapers`, `~/.local/share/backgrounds`, `/usr/share/backgrounds/gnome` for `.png`/`.jpg`/`.jpeg`/`.webp`, deduplicates, returns first 16 sorted paths.

> **Pitfall:** `isPinned`/`unpinApp` use bidirectional substring matching, so a short app ID can match a longer one. Also `toggleWobbly()` modifies the repo-tracked `config/wayfire.ini` through the symlink.

---

## 3. `GlassConfig` (`quickshell/services/GlassConfig.qml`)

Live-reloading Liquid Glass Studio parameter store watching `~/.config/material-glass/liquid-glass.json`.

### FileView, Timers & Debounce
- `configFile`: `FileView { path: root.configPath; watchChanges: true; preload: true }`.
- `onLoaded`: calls `applyConfigText(text())`.
- `onFileChanged`: restarts `reloadTimer` (`60ms` debounce so atomic editor rename-replace saves settle before `configFile.reload()`), skipped while `_suppressReload` is active during GUI saves.
- `saveTimer` (`220ms`) + `suppressResetTimer` (`400ms`) + `configSaver` (`Process`): debounces live GUI edits from `SettingsPopover.qml` and atomically writes the grouped JSON to `os.path.realpath(configPath)` (preserving the `~/.config/material-glass/liquid-glass.json` symlink).
- `celestialTimer`: `Timer { interval: 30000; running: true; repeat: true }` calling `updateCelestialLight()` every 30 seconds (plus once on `Component.onCompleted` and inside `applyConfigText()`).

### Properties
See [config-and-state.md §1](config-and-state.md#1-configliquid-glassjson) for the complete table of all 47 parameters (including `lighting.timeOfDay`, `lighting.environment`, `lighting.hemisphere`, and `lighting.pointer`), types, ranges, and defaults.
Additionally:
- `homeDir` (`readonly string`): `Quickshell.env("HOME") || "/home/lordofthesticks"`
- `configPath` (`readonly string`): `homeDir + "/.config/material-glass/liquid-glass.json"`
- `revision` (`int`, default `0`): Monotonic counter incremented on every valid reload so `GlassCard` bindings cleanly re-evaluate.
- `lightOverrides` (`var`, default `_defaultLightOverrides()`): Independent global Light-mode overrides (`tint`, `adaptiveScrim`, `blurRadius`, `glareFactor`, `hemi*`, `refFresnelFactor`, `darkEdgeFactor`, `shadowFactor`). All surfaces adhere to the global Dark and Light profiles (no per-surface overrides).
- `timeOfDayEnabled` (`bool`, `true`), `timeOfDayOverrideHour` (`real`, `-1`), `timeOfDayLightElevation` (`real`, `0.55`), `timeOfDayColorStrength` (`real`, `0.55`), `timeOfDayNightIntensity` (`real`, `0.82`), `timeOfDayAmbientFill` (`real`, `0.22`), `timeOfDayDynamicShadow` (`bool`, `true`).
- `envRimEnabled` (`bool`, `true`), `envRimStrength` (`real`, `0.45`), `envRimSampleRadius` (`real`, `28`), `envRimSaturation` (`real`, `1.35`).
- `hemiEnabled` (`bool`, `true`), `hemiSkyStrength` (`real`, `0.28`), `hemiGroundDarken` (`real`, `0.16`), `hemiAccentRimStrength` (`real`, `0.24`).
- `pointerEnabled` (`bool`, `true`), `pointerStrength` (`real`, `0.45`), `pointerRadius` (`real`, `180`), `pointerSurfaceBloom` (`real`, `0.14`).
- **Computed celestial light state (shared across all `GlassCard` surfaces):**
  - `celestialHour` (`real`, default `12.0`): Active decimal hour `[0, 24)`.
  - `celestialPhase` (`string`, default `"noon"`): One of `"dawn"`, `"morning"`, `"noon"`, `"afternoon"`, `"sunset"`, `"dusk"`, `"night"`.
  - `lightPos1` (`vector4d`): Primary celestial light `(screenUvX, screenUvY, weight, zElevation)`.
  - `lightPos2` (`vector4d`): Secondary light (twilight counterpart or opposing ambient fill) `(screenUvX, screenUvY, weight, zElevation)`.
  - `lightColor1` (`vector4d`): Primary light `(r, g, b, colorStrength)`.
  - `lightColor2` (`vector4d`): Secondary light `(r, g, b, enabled ? 1.0 : 0.0)`.

### Functions

| Signature | Behavior |
|---|---|
| `_num(v, fallback)` / `_bool(v, fallback)` / `_tint(v, fallback)` / `_pos(v, fallback)` | Safe type-checked extractors |
| `_smoothstep(edge0, edge1, x)` / `_mix(a, b, t)` / `_mixRgb(c1, c2, t)` | Interpolation helpers for celestial light curves & color temperature |
| `valForMode(mode, key, fallback)` / `val(key, fallback)` | Resolves global parameter for `"light"` (`lightOverrides` -> `root` -> `fallback`) or `"dark"` (`root` -> `fallback`); `val` delegates to `"dark"` |
| `rawTintForMode(mode)` / `tintForMode(mode)` / `tintFor()` | Resolves `{r,g,b,a}` or normalized `Qt.rgba(...)` for the given mode |
| `rawShadowPosForMode(mode)` / `shadowPosForMode(mode)` / `shadowPosFor()` | Resolves `{x,y}` or `Qt.vector2d(x, y)` for the given mode |
| `_defaultLightOverrides()` / `_extractFlatMap(obj)` / `_serializeLightBlock()` | Default global Light Glass preset plus grouped-to-flat parser and serializer for the `light` JSON section |
| `updateCelestialLight()` | Computes Sun arc (`06:00` left -> `12:00` overhead -> `18:00` right, perimeter ellipse `rx=0.68, ry=0.64, horizonY=0.40`) and Moon arc (`18:00` left -> `00:00` overhead -> `06:00` right, `rx=0.64, ry=0.58, horizonY=0.36`), warm-to-daylight / cool-moonlight RGB color temperatures, smooth dawn/dusk dual-light crossfade, and opposing ambient sky fill; updates `celestialHour`, `celestialPhase`, `lightPos1/2`, `lightColor1/2` |
| `computeDynamicShadow(basePos, cardCenterUvX, cardCenterUvY, aspect, lp1, lp2)` | Projects a subtle, clamped (`±1.35 * mag`, grounded downward `<= -0.25 * mag`) WebGL Y-up shadow offset pointing away from the intensity-weighted active screen-space light |
| `_cornerTransition(angle)` | Computes Apple G2 continuous-curvature cubic parameters `(b, c, d, 3b + c - sin(angle))` |
| `_fitTransition(smoothing, available)` | 32-iteration binary search fitting transition angle `<= smoothing * PI/4` within available straight-edge ratio |
| `buildSmoothCorners(width, height, radius, smoothingPct)` | Returns `{ horizontal: vector4d, vertical: vector4d }` (`(0,0,0,0)` if `radius <= 0.001` or `smoothing <= 0.0001`) |
| `_stripJsonComments(raw)` | Strips `/* ... */` and `// ...` comments (preserving `://` URLs) |
| `applyConfigText(raw)` | Parses JSON (accepts grouped config including `lighting.{timeOfDay,environment,hemisphere,pointer}` and independent global `light` block, flat JSON, or studio `{ controls: {...} }` export), clamps ranges, updates all props & `lightOverrides`, calls `updateCelestialLight()`, increments `revision` |
| `hasOverride(mode, key)` / `overrideCount(mode)` | Inspects whether a key (or how many keys) are overridden in `lightOverrides` for `"light"` mode (`false`/`0` for `"dark"`) |
| `setParam(key, value, mode)` | Mutates global value in the `"dark"` (default) or `"light"` profile live, calls `updateCelestialLight()`, increments `revision`, restarts `saveTimer` |
| `setTintParam(channel, value, mode)` | Mutates `r`/`g`/`b` (`0..255`) or `a` (`0..1`) of global tint for the given mode, increments `revision`, restarts `saveTimer` |
| `setShadowPosParam(axis, value, mode)` | Mutates `x`/`y` of global `shadowPosition` for the given mode, increments `revision`, restarts `saveTimer` |
| `clearOverride(mode, key)` / `clearAllOverrides(mode)` | Removes one Light-mode override (falling back to Dark) or resets `lightOverrides` to `_defaultLightOverrides()`, increments `revision`, restarts `saveTimer` |
| `saveConfig()` | Serializes full grouped `liquid-glass.json` schema (global dark top-level + global `light` block) and writes atomically to `os.path.realpath(configPath)` via `configSaver` |

---

## 4. `ShellConfig` (`quickshell/services/ShellConfig.qml`)

Live-reloading shell UI configuration watching `~/.config/material-glass/shell.json`.

### FileView, Timers & Persistence
- Identical reload pattern to `GlassConfig`: `watchChanges: true`, `preload: true`, `60ms` `reloadTimer`, `_suppressReload` guard during GUI saves.
- `saveTimer` (`220ms`) + `suppressResetTimer` (`400ms`) + `configSaver` (`Process`): debounces live GUI edits from `SettingsPopover.qml` and atomically writes `shell.json` to `os.path.realpath(configPath)` (preserving the symlink).

### Properties
See [config-and-state.md §2](config-and-state.md#2-configshelljson) for full JSON key mapping.
- `homeDir`, `configPath`, `revision` (`int`, default `0`).
- `clockShowDate` (`false`), `clockDateFormat` (`"ddd MMM d"`), `clockShowSeconds` (`true`), `clockUse12Hour` (`false`), `clockTimeFormat` (`""`), `clockLetterSpacing` (`0.0`), `clockFontSize` (`14`), `clockFontFamily` (`""`).
- `mediaAnimate` (`true`), `mediaAllowedPlayers` (`["Aeri"]`; empty array `[]` allows all MPRIS players; order sets priority).
- `workspacesDynamic` (`true`), `workspacesMinCount` (`2`), `workspacesMaxCount` (`9`).
- `themeMode` (`"dark"`), `themeAutoSchedule` (`false`), `themeLightStart` (`"07:00"`), `themeDarkStart` (`"19:00"`), `themeDynamicFromAudio` (`true`), `themeSchemeType` (`"scheme-tonal-spot"`, validated against `matugen`'s 10 scheme types), `themeApplySystem` (`true`).
- `effectiveTimeFormat` (`readonly string`): returns `clockTimeFormat` if non-empty; else `"h:mm:ss AP"`/`"h:mm AP"` if 12h; else `"HH:mm:ss"`/`"HH:mm"`.

### Functions
- `_num`, `_bool`, `_str`, `_timeStr` (validates & zero-pads 24h `HH:MM`), `_stripJsonComments`, `applyConfigText(raw)` (clamps `clockFontSize >= 8`, `workspacesMinCount` `1..12`, `workspacesMaxCount` `minCount..12`, validates `themeMode`/`themeLightStart`/`themeDarkStart`, increments `revision`).
- `setSetting(key, value)`: updates property live (with range clamping, `workspacesMaxCount >= workspacesMinCount`, `themeMode` restricted to `"dark"`/`"light"`, and time normalization via `_timeStr`), increments `revision`, restarts `saveTimer`.
- `saveConfig()`: writes pretty-printed `shell.json` atomically to `os.path.realpath(configPath)` via `configSaver`.

---

## 5. `WayfireService` (`quickshell/services/WayfireService.qml`)

Live compositor state bridge powered by `~/.local/bin/wf-ipc` and GNOME-style dynamic horizontal workspace management.

### Properties

| Property | Type | Default | Source |
|---|---|---|---|
| `ipcBin` | `readonly string` | `$HOME/.local/bin/wf-ipc` | — |
| `connected` | `bool` | `false` | `wf-ipc watch` JSON |
| `currentX` / `currentY` | `int` | `0` / `0` | Active workspace coords |
| `gridWidth` / `gridHeight` | `int` | `2` / `1` | Workspace grid dimensions |
| `workspaces` | `var` | 2 empty workspace objects | `[{ x, y, index, active, count }, ...]` |
| `focusedView` | `var` | `null` | `{ id, app_id, title, activated, minimized, ws_x, ws_y }` |
| `focusedAppName` | `string` | `"Desktop"` | `prettyAppName(app_id, title)` |
| `focusedTitle` | `string` | `""` | Active view title |
| `views` | `var` | `[]` | Array of mapped toplevels on focused output |
| `_pendingVwidth` | `int` | `-1` | Debounced target for `vwidthTimer` |
| `_lastWsSignature` | `string` | `""` | Tracks `currentX\|gridWidth\|gridHeight\|counts` so title-only events skip `reconcileDynamicWorkspaces()` |

### Functions
- `prettyAppName(appId, title)`: checks hardcoded 17-app map (`kitty`, `foot`, `org.gnome.Ptyxis`, `org.gnome.Nautilus`, `helium`, `google-chrome`, `firefox`, `dev.zed.Zed`, `antigravity`, `vesktop`, `discord`, `steam`, `org.gnome.Settings`, `org.gnome.Calendar`, `org.gnome.Calculator`, `com.obsproject.Studio`, `wcm`), then `DesktopEntries.heuristicLookup(appId)`, then capitalized last segment after `.`.
- `applyState(rawLine)`: JSON-parses line from `wf-ipc`, updates all properties, and calls `reconcileDynamicWorkspaces()` only when `_lastWsSignature` changes.
- `reconcileDynamicWorkspaces()`: active only when `connected && ShellConfig.workspacesDynamic && gridHeight === 1`. Computes:
  ```js
  desired = clamp(max(currentX + 2, highestOccupied + 1), minW, maxW)
  ```
  Delays resizing past Wayfire's slide animation (`270ms` when growing, `320ms` when shrinking; retries in `80ms` if fallback `vwidthProc.running`).
- `_sendCmd(line, fallbackArgs)`: writes command directly to `watchProc` stdin when `watchProc.running && connected` (<1ms, zero forks); falls back to `Quickshell.execDetached([ipcBin, ...fallbackArgs])` when disconnected.
- `switchWorkspace(x, y)`: clamped to grid bounds, sends `ws <x> <y>` via `_sendCmd`.
- `stepWorkspace(delta)`: `switchWorkspace(currentX + delta, currentY)`.
- `toggleExpo()`, `toggleScale()`, `toggleScaleAll()`: call `ShellState.closePopovers()` then send `expo`/`scale`/`scale-all` via `_sendCmd`.
- `focusView(id)`, `closeView(id)`: send `focus`/`close <id>` via `_sendCmd`.

### Processes, Timers & Connections
- `watchProc`: bidirectional `wf-ipc watch` (`stdinEnabled: true`) with `SplitParser`; restarts via `reconnectTimer` (`2500ms`) on exit.
- `vwidthProc`: fallback `wf-ipc vwidth <n>` used only when `watchProc` is disconnected; normally `vwidthTimer` writes `vwidth <n>\n` directly to `watchProc` stdin.
- `vwidthTimer`: dynamic interval (`270`/`320`/`80` ms).
- `Connections { target: ShellConfig }`: calls `reconcileDynamicWorkspaces()` on `onRevisionChanged`.

---

## 6. `SystemService` (`quickshell/services/SystemService.qml`)

Hardware, networking, audio, power, MPRIS media, telemetry, clock, weather, and Antigravity Gemini quota aggregation.

### Integrations & Properties

| Subsystem | Source / API | Properties | Functions |
|---|---|---|---|
| Clock | `SystemClock` (`precision: Seconds`) | `now` (`readonly date`), `nowMinuteMs` (`readonly real`, minute-quantized epoch ms so minute-level bindings fire 1x/min) | `greeting()` (`<5` Late night focus, `<12` Good morning, `<17` Good afternoon, `<21` Good evening, else Good night) |
| Audio | `Quickshell.Services.Pipewire` (`PwObjectTracker` on `defaultAudioSink`, `defaultAudioSource`, and all `audioSinks` filtered from `Pipewire.nodes.values`) + `wpctl get-volume @DEFAULT_AUDIO_SOURCE@` (`micStateProc`) | `audioSinks` (`readonly var` of non-stream `PwNode` audio sinks), `sink`, `activeSinkLabel` (`readonly string`), `volume` (`0..1.25`, default `0.5`), `muted` (`bool`), `source`, `micVolume` (`0..1`), `micMuted` (`bool`) | `audioSinkLabel(node)`, `audioSinkIcon(node)` (`headphones`/`monitor`/`usb`/`speaker`), `setDefaultAudioSink(node)` (`Pipewire.preferredDefaultAudioSink`), `setVolume(val)` (clamps `0..1.25`, auto-unmutes if `>0`; fallback `wpctl`), `toggleMute()` (fallback `wpctl`), `toggleMicMute()` (fallback `wpctl`), `refreshMicForOsd()` (emits `micOsdReady(muted, volume)`), `volumeIcon()`, `micIcon()` (`mic`/`mic_off`) |
| Brightness | `brightnessctl -m` / `brightnessctl set <pct>% -q` | `brightness` (`0..1`, default `0.7`), `hasBacklight` (`bool`, default `true`) | `refreshBrightness()`, `setBrightness(val)` (clamps `0.05..1.0`) |
| Keyboard Backlight | Event-driven persistent `kbdBrightProc` (`select.poll` on `/sys/class/leds/*kbd_backlight*/brightness_hw_changed` `POLLPRI` + `gdbus monitor` on `org.freedesktop.UPower.KbdBacklight` + stdin `refresh`/`osd`, deduplicated within `220ms`) | `hasKbdBacklight` (`bool`), `kbdBrightness` (`int`), `kbdMaxBrightness` (`int`), `kbdBrightnessFraction` (`readonly real`, `0..1`) | `kbdBrightnessIcon()` (`backlight_high_off`/`backlight_low`/`backlight_high`), `refreshKbdBrightness(emitOsd)` (emits `kbdBacklightEvent(level, maxLevel)` on hardware/UPower/IPC changes) |
| Battery / Power | `Quickshell.Services.UPower` (`UPower.displayDevice`, `PowerProfiles`) | `batteryDevice`, `hasBattery`, `batteryPercent` (`0..100`), `batteryCharging`, `batteryWatts`, `onBattery`, `powerProfileName` (`"Power Saver"` / `"Balanced"` / `"Performance"`) | `batteryIcon()`, `cyclePowerProfile()` (cycles Saver -> Balanced -> Performance if supported -> Saver) |
| Networking | `Quickshell.Networking` + persistent event-driven `netProc` (`nmcli monitor` + `select.select` 60s signal refresh + `nmcli dev wifi list --rescan no`, `stdinEnabled: true`, auto-restarts after `5000ms` on exit; also refreshes on `ControlCenter` open) | `wifiEnabled` (`readonly bool`), `wifiSsid` (`string`), `wifiSignal` (`int`), `ethernetConnected` (`bool`) | `toggleWifi()` (calls `refreshNetwork()`), `refreshNetwork()` (writes `"refresh\n"` to `netProc`), `wifiIcon()` (`lan`/`wifi_off`/`wifi_find`/`wifi`/`wifi_2_bar`/`wifi_1_bar`) |
| Bluetooth | `Quickshell.Bluetooth` (`defaultAdapter`) | `btAdapter`, `btEnabled` (`bool`), `btConnectedName` (`string`) | `toggleBluetooth()` (fallback `bluetoothctl power on/off`) |
| MPRIS Media | `Quickshell.Services.Mpris` | `availableMediaPlayers` (live player descriptors for Settings chips), `activePlayer` (filtered by `ShellConfig.mediaAllowedPlayers`, preferring playing -> configured priority / rich metadata+art when unfiltered -> non-stopped), `hasActiveMedia`, `mediaPlaying`, `mediaPlaybackState`, `mediaTitle` (default `"Nothing Playing"`), `mediaArtist` (falls back to `identity`), `mediaAlbum`, `mediaIdentity`, `mediaArtUrl` (stabilized across transient empty-art metadata updates for the same `(player, title, artist)` key and mirrored for `http(s)://` sources into `~/.cache/material-glass/art/<sha256[:16]>.img` via `curl` with strict timeouts so Qt `Image` always loads local `file://` paths and avoids stalled `QNetworkAccessManager` HTTP/2 pools), `mediaLength`, `mediaCanSeek`, `mediaCanRaise` | `mediaPlayerMatchIndex(player, allowedList)` (matches `identity`, `desktopEntry`, `dbusName`, stripped bus name/prefix); callers invoke `.previous()`, `.next()`, `.togglePlaying()`, `.raise()` on `activePlayer` |
| Audio Visualizer | `cava` (`cavaProc`, `exec cava -p /dev/fd/3` inline config: `pulse`/`auto`, `45fps`, `10` bars, `autosens=1`, `sensitivity=70`, `50–12000Hz`, `sleep_timer=3`, `noise_reduction=75`, `raw` ASCII `0..100` `;`-delimited via `SplitParser`); runs only while `ShellState.widgetsVisible && cavaAvailable`; auto-restarts after `3000ms` (`cavaRestartTimer`) on unexpected exit (disables `cavaAvailable` on exit code `127`); skips updates while already silent | `audioSpectrumBars` (`readonly int`, `10`), `audioSpectrum` (`var`, 10 normalized `0..1` floats), `audioSpectrumActive` (`bool`, `true` when any bar `> 0.01`), `cavaAvailable` (`bool`, default `true`) | `_resetAudioSpectrum()` (zeros `audioSpectrum` and clears `audioSpectrumActive`) |
| Telemetry & Account | Persistent `telemetryProc` (`python3 -u` loop sleeping `3.0s` between `SplitParser` JSON lines; reads `hostname`/`kernel`, `/etc/passwd` + `org.freedesktop.Accounts` `IconFile`/`RealName` with `/var/lib/AccountsService/icons/$USER` / `~/.face` fallbacks, and globs thermal zones once at startup, reads `disk_usage('/')` every 20 ticks / `60s`, auto-restarts after `5000ms` via `telemetryRestartTimer`) | `cpuUsage` (`0..1`, delta from `_prevCpuTotal`/`_prevCpuIdle`), `ramUsage` (`0..1`), `ramDetail`, `diskUsage` (`0..1`), `diskDetail`, `cpuTemp` (`int` °C, `20..110`), `uptimeText`, `userName`, `realName`, `avatarPath`, `hostName` (default `"fedora"`), `kernelVersion` | — |
| Weather | Native QML `XMLHttpRequest` fetching `https://wttr.in/?format=j1` (`7000ms` `weatherTimeoutTimer`, zero `python3` forks) on `Component.onCompleted` and every `1200000ms` (20 min) | `weatherLoaded`, `weatherLoading` (`bool`), `weatherTemp` (e.g. `"24°"`), `weatherFeels`, `weatherDesc` (default `"Loading sky..."`, fallback `"Offline"`), `weatherCity` (default `"Local"`), `weatherRegion`, `weatherHumidity`, `weatherWind` (e.g. `"12 km/h NW"`), `weatherUv`, `weatherVisibility`, `weatherPressure`, `weatherHigh`, `weatherLow`, `weatherSunrise`, `weatherSunset`, `weatherUpdated` (`HH:mm`), `weatherForecast` (up to 3 days `[{ label, high, low, icon, desc }]`), `weatherIcon` | `refreshWeather()` (no-op while loading), `mapWeatherCode(code)` (maps wttr WWO codes to Material icons) |
| Antigravity Quota | `sh -c` running `agy usage --json` (resolved from `PATH` or `~/.local/bin/agy`) on startup and every `300000ms` (5 min, `agyQuotaTimer`); extracts the Gemini group's `weekly` (`gemini-weekly`) and `5h` (`gemini-5h`) buckets | `agyQuotaLoaded` (`bool`), `agyQuotaLoading` (`readonly bool`, `agyQuotaProc.running`), `agyQuotaError` (`string`), `agyQuotaUpdated` (`string`, `HH:mm`), `geminiWeeklyFraction` (`real`, `0..1`), `geminiWeeklyPercent` (`int`), `geminiWeeklyResetMs` (`real`, epoch ms or `0`), `geminiWeeklyPace` (`readonly real`, `0..1` remaining time / 7 days bound to `nowMinuteMs`, or `-1` if no reset time), `gemini5hFraction` (`real`, `0..1`), `gemini5hPercent` (`int`), `gemini5hResetMs` (`real`, epoch ms or `0`) | `refreshAgyQuota()` (no-op while already running; restarts `agyQuotaTimer`), `formatQuotaReset(resetMs, fraction)` (reactive against `nowMinuteMs` — 1x/min; returns `"Full"`/`"—"`, `"Now"`, `"Xd Yh"`, `"Xh Ym"`, `"Xm"`, or `"<1m"`) |

> **Note:** `cpuUsage` reports `0.0` on the very first poll (needs two samples to compute delta).

---

## 7. `NotifService` (`quickshell/services/NotifService.qml`)

D-Bus notification server via `Quickshell.Services.Notifications` (`NotificationServer`).

### `NotificationServer` Flags
`keepOnReload: true`, `bodySupported: true`, `bodyMarkupSupported: true`, `actionsSupported: true`, `imageSupported: true`, `persistenceSupported: true`.

### Properties
- `history` (`var`, default `[]`): newest-first, capped at **30** entries.
- `toasts` (`var`, default `[]`): newest-first, capped at **4** entries.
- `unreadCount` (`readonly int`): `history.length`.

### Notification Entry Schema
```js
{
  id: notif.id,
  notif: notif,            // tracked Notification object
  appName: notif.appName || "Notification",
  appIcon: notif.appIcon || "",
  summary: notif.summary || "",
  body: notif.body || "",
  image: notif.image || "",
  urgency: notif.urgency,
  time: Qt.formatTime(new Date(), "HH:mm")
}
```

### Toast & DND Behavior
- Every incoming notification is marked `notif.tracked = true` and prepended to `history` (deduplicating by `id`).
- Toast is shown unless `ShellState.dnd === true` **and** `urgency !== NotificationUrgency.Critical`.
- Auto-dismiss timeout: `10000ms` for `Critical`, `5200ms` otherwise.
- Implemented via dynamic `Qt.createQmlObject('import QtQuick; Timer { repeat: false }', root)` which self-destructs after firing.
- Connects `notif.closed` to `removeToast(notif.id)`.

### Functions
- `scheduleToastDismiss(id, ms)` — creates one-shot timer calling `removeToast(id)` then `t.destroy()`.
- `removeToast(id)` — removes from `toasts` only (stays in `history`).
- `dismiss(id)` — calls `found.notif.dismiss()` (wrapped in try/catch), removes from both `history` and `toasts`.
- `clearAll()` — dismisses every notification in `history` and clears both arrays.

---

## 8. `AntigravityService` (`quickshell/services/AntigravityService.qml`)

Zero-polling reader for the `system-state-bridge` plugin (`~/.cache/antigravity-state/revision` watched via `FileView { watchChanges: true }` + debounced atomic `state.json` reads).

- **Active agent tracking:** `activeAgents` filters top-level conversations (`!isSubagent`) in `running`, `needs_input`, `waitingOnBackground`, or recent `error` states (with staleness guards), sorted by urgency then recency. `primaryAgent` resolves the user-selected or highest-priority agent (plus a `2.1s` `celebratingConversation` hold on clean completion). Stale checklist state (`steps` / `stepsSummary`) from stopped or prior turns is cleared automatically unless the current turn starts a new checklist.
- **Activity formatting:** `describeNow(conv)` maps `pendingQuestion`, `pendingReview`, `error`/`limit_reached`, single/parallel `activeTools`, `waitingOnBackground`, and `thinking` into structured icons, headlines, monospace details, elapsed timestamps, and option chips. `focusAntigravityWindow()` activates the Antigravity window via `WayfireService`.
- **Transition signals:** `stepCompleted(convId, stepTitle, doneCount, totalCount)` (suppressed on the final checklist step so it doesn't collide with turn completion), `agentCompleted(convId, title, title)` (emitted once the turn finishes cleanly using `threadTitle(conv)` from `conversation_summaries.db` with fallback to `preview`/`lastUserInput`/`workspaceLabel`), and `questionAsked(convId, toolCallId, questionText)` (suppressed during initial hydration).

---

## 9. `IslandService` (`quickshell/services/IslandService.qml`)

Coordinates compact/expanded Dynamic Island geometry handoff (`compactWidth`, `compactHeight: 26`, `compactTopY`, `morphActive`), activity selection (`compactMode`: preferred `ShellConfig.islandCompactActivity` with automatic fallback to the other active activity or `"idle"`), and the clash-safe **peek banner priority queue**.

- **Priority queue:** `question (3) > done (2) > step (1) = media (1)` (FIFO on ties), `1.2s` minimum dwell before higher-priority preemption (`banner_to_banner`), coalescing (media replaces queued media, multiple steps merge per conversation, done drops queued steps, duplicate `toolCallId` ignored), `350ms` media debounce (skips `Paused -> Playing` resume), `8s` staleness pruning (except questions), max queue depth 4, and automatic suppression/flush when expanded.
- **On-demand 48-bar CAVA spectrum:** spawns a 48-bar `cava` `Process` (`expandedSpectrum`, `expandedSpectrumActive`) strictly while `isExpanded && hasMedia && SystemService.mediaPlaying && cavaAvailable`.

---

## 10. `DisplayService` (`quickshell/services/DisplayService.qml`)

Singleton display management bridge backed by `~/.local/bin/wf-displays` (`wlr-randr --json` + symlink-safe Wayfire `[output:<NAME>]` config hot-reload).

- **State properties:** `displays` (array of connected display objects), `activeMode` (`"single"` / `"extend"` / `"mirror"` / `"builtin-only"` / `"external-only"`), `effectiveMode`, `extendSide` (`"right"` / `"left"` / `"above"` / `"below"`), `primaryOutput`, `externalCount`, `hasExternal`, `busy`, `errorMessage`, plus formatted `modeLabel`, `shortModeLabel`, and `modeIcon` for `ControlCenter.qml` and `DisplayModeOverlay.qml`.
- **Methods:** `refresh()`, `applyMode(mode, side)`, `setExtendSide(side)`, `setPositions(posMap)`, and `setScale(outputName, scaleVal)` (each action triggers a `320ms` `postApplyRefresh` once Wayfire finishes reloading `wayfire.ini`).
- **Reactive updates:** Auto-refreshes on startup, on `Quickshell.screens.length` changes (debounced `220ms` hotplug detection), and whenever `ShellState.activePopover` switches to `"displays"` or `"control"`.
