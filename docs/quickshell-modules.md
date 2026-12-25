# Quickshell Modules (`quickshell/modules/`)

Complete specification of all 14 UI modules: 4 per-monitor `PanelWindow` roots mounted by `shell.qml`, plus 10 overlay views hosted inside `OverlayHost`.

Related docs:
- [INDEX.md](INDEX.md) — Master file map
- [architecture-and-lifecycle.md](architecture-and-lifecycle.md) — `shell.qml` & IPC triggers
- [quickshell-services.md](quickshell-services.md) — Service APIs
- [quickshell-components.md](quickshell-components.md) — `GlassCard`, `LiquidGlassBackdrop`, `PillSlider`, `CircularGauge`, `MaterialIcon`, `FedoraLogo`, `MarqueeText`

---

## Master Summary Table

| Module | Root / Host | `WlrLayer` | `namespace` | Anchors / Size | `exclusionMode` / `exclusiveZone` | `keyboardFocus` | Input `mask` | Glass Surface & Backdrop | Trigger |
|---|---|---|---|---|---|---|---|---|---|
| `TopBar.qml` | `PanelWindow` | `Top` | `material-glass-bar` | `top,left,right`; `h=34` | `exclusiveZone: 34` | `None` | Full bar | `bar` (`barMode: true`), static wallpaper | Always visible |
| `Dock.qml` | `PanelWindow` | `Top` | `material-glass-dock` | `bottom`; `w=max(760, pill+160)`, `h=112` | `exclusiveZone: autoHide ? 0 : 64` | `None` | Hidden: bottom `14px`; Shown: full window | `dock`, live `ScreencopyView` | Always visible / hover bottom `14px` |
| `DesktopWidgets.qml` | `PanelWindow` | `Bottom` | `material-glass-widget` | Full screen (margins: `t=50, b=24, l=20, r=20`) | `Ignore` | `None` | `leftCol` + `rightCol` only (0x0 when hidden) | `widget` (`widgetSurface: true`), static wallpaper | `Super+W`, Control Center, System Menu, Settings |
| `OverlayHost.qml` | `PanelWindow` | `Overlay` | `material-glass-popover` | Full screen | `Ignore` | `Exclusive` (`spotlight`), `OnDemand` (other modal), `None` | Full (modal), `358px` right strip (toasts only), else `0x0` | Shared live `ScreencopyView` | Always mapped (`visible: true`) |
| `SystemMenuPopover.qml` | Inside `OverlayHost` | (Overlay) | — | Top-left (`t=44, l=12`), `w=274` | — | (via host) | (via host) | `popover` (`elevated: true`) | Bar logo / `toggleSystemMenu` |
| `ControlCenter.qml` | Inside `OverlayHost` | (Overlay) | — | Top-right (`t=44, r=12`), `w=348` | — | (via host) | (via host) | `popover` (`elevated: true`) | Bar status pill / `Super+C` |
| `CalendarNotifPopover.qml` | Inside `OverlayHost` | (Overlay) | — | Top-center (`t=44`), `w=306` | — | (via host) | (via host) | `popover` (`elevated: true`) | Bar clock / `Super+N` |
| `NotificationsPopover.qml` | Inside `OverlayHost` | (Overlay) | — | Left below desktop bell (`t=274, l=20`), `w=340, h<=410` | — | `OnDemand` (via host) | (via host) | `popover` (`elevated: true`) | Desktop bell button / `toggleNotifications` |
| `SpotlightOverlay.qml` | Inside `OverlayHost` | (Overlay) | — | Top-center (`t=14% height`), `w=580` | — | `Exclusive` (via host) | (via host) | `popover` (`elevated: true`) + `0.30` dim scrim | `Super+Space`, `Alt+Space`, tap `Super`, dock icon |
| `DockContextMenu.qml` | Inside `OverlayHost` | (Overlay) | — | Bottom clamped above dock (`y=h-height-76`), `w=242` | — | (via host) | (via host) | `popover` (`elevated: true`) | Right-click dock item/bg |
| `NotificationToasts.qml` | Inside `OverlayHost` | (Overlay) | — | Top-right (`t=46, r=14`), `w=344` | — | (via host) | `hitRegionItem` (`358px` strip) | `popover` (`elevated: true`) | `NotifService.toasts` |
| `OsdOverlay.qml` | Inside `OverlayHost` | (Overlay) | — | Bottom-center (`b=92`), `256x54` | — | (via host) | (pass-through) | `popover` (`elevated: true`) | Volume/brightness keys & wheel |
| `WeatherPopover.qml` | Inside `OverlayHost` | (Overlay) | — | Top-left below weather pill (`y=44, x=clamped weatherAnchorX`), `w=318` | — | (via host) | (via host) | `popover` (`elevated: true`) | Bar weather pill / `toggleWeather` |
| `SettingsPopover.qml` | Inside `OverlayHost` | (Overlay) | — | Top-center (`t=48`), `max 720x640` | — | `OnDemand` (via host) | (via host) | `popover` (`elevated: true`) | Desktop gear button / `toggleSettings` |

---

## 1. `TopBar.qml`

Full-width `34px` top bar (`Theme.barHeight`). Uses static wallpaper backdrop (`useScreencopy: false`) and `barMode: true` with a `1px` bottom `Theme.glassBorder` hairline.

- **Left Cluster (`spacing: 8`, `leftMargin: 10`):**
  1. **System Menu button (`32x24` pill):** Adaptive vector `FedoraLogo` (`size: 17`, badge tracks `Theme.accent`, inner `"f"` stays white). Click toggles `"system"` popover.
  2. **Workspaces pill (`24px` tall):** Repeats `WayfireService.workspaces`. Active dot `22x7` (`Theme.accent`), occupied `9x7`, empty `7x7`. Left-click dot switches workspace; right-click pill calls `WayfireService.toggleExpo()`; wheel steps workspace `±1`.
  3. **Weather pill (`24px` tall, styled identically to `wsPill` and `statusPill`):** Displays `SystemService.weatherIcon` (`15px`) and `SystemService.weatherTemp` (`12px` DemiBold). Left-click stores pill screen X and calls `ShellState.openWeatherPopover(pos.x)` to expand `WeatherPopover`; right-click calls `SystemService.refreshWeather()`.
- **Center Cluster:**
  - **Clock pill (`24px` tall):** Optional date (`ShellConfig.clockShowDate` + `clockDateFormat`), bold display-optical-size time (`font.variableAxes: ({ "opsz": 32 })`, matching the desktop Hero Clock's big numerals) styled by `ShellConfig.effectiveTimeFormat`, `clockFontFamily`, `clockFontSize`, `clockLetterSpacing`. Click toggles `"calendar"` (`CalendarNotifPopover`).
- **Right Cluster (`spacing: 6`, `rightMargin: 10`):**
  1. **System Tray (`SystemTray.items`):** `24x24` buttons (`15x15` `IconImage`). Left-click activates (or opens menu if `onlyMenu`); right-click displays menu at `(trayBtn.x, bar.height)`; middle-click calls `secondaryActivate()`.
  2. **Control Center Status Pill (`24px` tall):** Shows Wi-Fi/Ethernet icon, Bluetooth icon (accent when connected), Volume icon, and Battery icon + percent (if `hasBattery`; green charging, red `<= 18%`). Click toggles `"control"`; wheel adjusts volume `±5%` and shows OSD.

---

## 2. `Dock.qml`

Bottom-edge floating Liquid Glass dock (`implicitHeight: 112`, `implicitWidth: max(760, dockPill.implicitWidth + 160)`). Uses **live DMABUF `ScreencopyView`** (`useScreencopy: true`) and passes exact `windowOffsetX`/`windowOffsetY` (including animated `dockSlide.y`) so glass refraction stays locked to the desktop behind it.

### Auto-Hide & Capture State Machine
- **Hot edge:** `14px` tall bottom strip with subtle `96x3.5` pill indicator when hidden.
- **Hover detection:** Root `dockStage` wraps both `hotEdge` and `dockPill` with `HoverHandler` (`stageHover`, `edgeHover`) plus `dockBgMouse.containsMouse` and `activeSlotHovers > 0` counter so hover never drops when moving across icons.
- **Show flow:** On `pointerInside` becoming true while hidden -> calls `dockBackdrop.capture()` (grabs live screen *before* dock slides in — zero feedback loop) -> starts `revealDelayTimer` (`28ms`). `dockBackdrop.onCaptured` reveals immediately (`dockRevealed = true`) if pointer is still inside.
- **Hide flow:** When `!pointerInside && !menuOpen` -> `hideTimer` (`520ms`) sets `dockRevealed = false` and clears `hoveredIndex = -1`.
- **Slide animation:** `dockSlide.y` transitions `96 <-> 0` (`240ms OutQuint`), `opacity` `0 <-> 1` (`180ms OutCubic`).
- **On startup (`Component.onCompleted`):** If `!dockAutoHide`, `initialCaptureTimer` (`250ms`) captures backdrop.

### Helpers
- `findDesktopEntry(appId)`: `DesktopEntries.byId(appId) || DesktopEntries.heuristicLookup(appId)`.
- `resolveIconSource(appId, fallbackIcon)`: prefers absolute `/...` fallbackIcon, then desktop entry icon, then `fallbackIcon`, then `application-x-executable`.
- `matchingToplevels(appId)`: case-insensitive bidirectional substring match against `ToplevelManager.toplevels`.
- `unpinnedToplevels`: running toplevels not matching any entry in `ShellState.pinnedApps`.
- `openContextMenu(itemRef, data)`: converts `itemRef` center X to global screen coords and calls `ShellState.openDockMenu(data, cx)`.
- `launchApp(appId, fallbackCmd)`: calls `entry.execute()`, else `execDetached(fallbackCmd)`, else `gtk-launch <appId>`.
- `pinRunningToplevel(tl)`: gathers label/icon/fallbackCmd and calls `ShellState.pinApp(...)`.

### Slots Inside `dockPill` (`implicitHeight: 58`, `radius: 21`, `bottomMargin: 8`)
1. **Pinned Apps (`ShellState.pinnedApps`):** `44x46` slots, magnification scale `1.22` hovered / `1.08` immediate neighbor / `1.0` rest, bounce lift `bottomMargin: 10/5/4` (`150ms OutBack`). Running dot: `14x3.5` accent (active) or `5x3.5` white (running). Tooltip pill above hovered icon (hidden when `menuOpen`).
   - Left-click: launch if stopped, else unminimize & activate first match.
   - Middle-click: always launch new instance.
   - Right-click: opens `DockContextMenu` with `mode: "pinned"`.
2. **Divider + Unpinned Open Windows (`unpinnedToplevels`):** Same interaction except middle-click closes the window and right-click opens `mode: "unpinned"`.
3. **Divider + Utility Buttons:**
   - **Mission Control (`view_cozy`):** left-click `WayfireService.toggleExpo()`, right-click Dock Settings (`mode: "dock"`).
   - **Applications (`apps`):** left-click `ShellState.togglePopover("spotlight")`, right-click Dock Settings (`mode: "dock"`).
- Right-clicking the dock background also opens `mode: "dock"`.

---

## 3. `OverlayHost.qml`

> [!WARNING]
> **Critical Invariant (Qt 6.11.3 Crash Workaround):** `OverlayHost` **MUST stay `visible: true` permanently**. Destroying/recreating the Wayland layer surface triggers a Qt 6.11.3 `QWaylandWindow::calculateScreenFromSurfaceEvents` crash, and keeping it mapped keeps `ScreencopyView` warm.

- Single shared `LiquidGlassBackdrop { id: overlayBackdrop; useScreencopy: true }`.
- **Two-phase popover reveal:**
  1. When `ShellState.activePopover` changes to non-empty -> clears `revealedPopover = ""`, calls `overlayBackdrop.capture()`, starts `revealFallback` timer (`105ms`).
  2. When `overlayBackdrop.onCaptured` fires (or `revealFallback` expires) -> sets `revealedPopover = ShellState.activePopover` so the popover fades/scales in over the freshly captured frame.
- Also captures backdrop on `onOsdVisibleChanged` (when `true` & no modal) and `NotifService.onToastsChanged` (when `toasts.length > 0` & no modal).
- **Click-outside catcher:** Full-screen `MouseArea` (`Left | Right`) visible only when `hasModalPopover`, calls `ShellState.closePopovers()`.
- **Hosts:** `SystemMenuPopover`, `WeatherPopover`, `ControlCenter`, `CalendarNotifPopover`, `NotificationsPopover`, `SpotlightOverlay`, `DockContextMenu`, `SettingsPopover`, `NotificationToasts`, `OsdOverlay`.

---

## 4. `SystemMenuPopover.qml`

Top-left popover (`w: 274`, `t: Theme.barHeight + 10`, `l: 12`, `transformOrigin: TopLeft`).
- **About card:** Adaptive vector `FedoraLogo` (`size: 26`), hardcoded `"Fedora 44 · Wayfire"`, `userName@hostName · up uptimeText`, `"RAM " + ramDetail`.
- **Menu actions (6):** Mission Control (`Super+A`), Window Spread (`Super+S`), Toggle Widgets (`Super+W`), Wayfire Config Manager (`wcm`), System Settings (`gnome-control-center`), Reload Shell (`Quickshell.reload(false)`).
- **Power row (4):** Lock (`hyprlock`), Sleep (`systemctl suspend`), Reboot (`systemctl reboot`), Log Out (`wayland-logout`, danger red accent).

---

## 5. `ControlCenter.qml`

Top-right popover (`w: 348`, `t: Theme.barHeight + 10`, `r: 12`, `transformOrigin: TopRight`).
- **Header:** Battery pill (`percent% · Charging` or `· X.XW` when `> 0.5W`) + 3 circular icon buttons: Screenshot (`wf-screenshot area`), Settings (`gnome-control-center`), Lock (`hyprlock`).
- **2x2 Quick Toggle Grid:**
  1. Wi-Fi / Ethernet (`SystemService.toggleWifi()`)
  2. Bluetooth (`SystemService.toggleBluetooth()`, shows connected device name)
  3. Focus / Do Not Disturb (`ShellState.dnd = !ShellState.dnd`, purple accent)
  4. Power Profile (`SystemService.cyclePowerProfile()`, orange Performance / green Power Saver / neutral Balanced)
- **Quick Chips Row:** Desktop Widgets (`ShellState.widgetsVisible`) and Wobbly FX (`ShellState.toggleWobbly()`).
- **Sliders Card (`PillSlider`):**
  - Sound: `0.0..1.0` (`SystemService.setVolume`, icon click `toggleMute`). Note: keybinds allow up to `1.25` via `wpctl`, slider caps at `1.0`.
  - Display (hidden if `!hasBacklight`): `0.05..1.0` (`SystemService.setBrightness`, amber fill).
- **Now Playing Mini Card (`visible: hasActiveMedia`):** `46x46` rounded album art (or `music_note`), title/artist, prev / play-pause / next buttons.

---

## 6. `CalendarNotifPopover.qml`

Top-center interactive calendar popover (`w: 306`, `t: Theme.barHeight + 10`, `transformOrigin: Top`). Notifications were moved out to `NotificationsPopover.qml`.
- **Today header:** `dddd`, `MMMM d, yyyy`.
- **Month navigation:** `chevron_left` / `chevron_right` adjust `monthOffset`; clicking month title resets `monthOffset = 0`.
- **Monday-start 42-cell grid (`6x7`):** Highlights today with `Theme.accent` circle and dims out-of-month days (`opacity: 0.45`).

---

## 7. `SpotlightOverlay.qml`

Centered launcher modal (`w: 580`, `topMargin: 14% * height`, `radius: 22`, `transformOrigin: Top`) over a `30%` dark dim scrim. Requests `WlrKeyboardFocus.Exclusive` via `OverlayHost`.
- Opening clears `query = ""`, resets `selectedIndex = 0`, and focuses `searchInput` after `25ms` `focusDelay`.
- **Keyboard shortcuts:** `Escape` closes; `Enter`/`Return` launches selected (or copies calc result); `Up`/`Down` wraps selection.
- **Inline Calculator (`calcResult`):** Activates for queries of length `>= 2` starting with `=` or matching pure arithmetic `/^[0-9+\-*/().%\s^]+$/` containing an operator. Replaces `^` with `**`, evaluates via `Function('"use strict"; return (...)')()`, rounds non-integers to 6 decimals. Pressing Enter copies result via `wl-copy`.
- **Empty-query Quick Chips:** Mission Control (`expo`), Window Spread (`scale`), Screenshot (`wf-screenshot area`), Wayfire Settings (`wcm`).
- **Fuzzy App Search (`filteredApps`):** Filters `DesktopEntries.applications` excluding `noDisplay`. Scoring: exact name `100`, prefix `80`, name substring `60`, genericName `40`, keywords/comment `25`. Sorted by score desc then alpha, capped at **9** results.
- **Inline Pin/Unpin:** Each row shows a `keep`/`keep_off` button (when selected, hovered, or already pinned) calling `ShellState.pinApp`/`unpinApp`.

---

## 8. `DockContextMenu.qml`

Dynamic context menu (`w: 242`, `radius: 16`, `transformOrigin: Bottom`), horizontally centered on `ShellState.dockMenuAnchorX` (clamped `12px` from screen edges) and placed at `y = parent.height - height - 76`.

Adapts to `ShellState.dockMenuData.mode`:
- **Common Header:** App icon + label (or `dock_to_bottom` + `"Dock Settings"` for `mode: "dock"`).
- **`mode: "pinned"` or `"unpinned"`:** New Window, Focus Window (if running), Close Window / Close All (N) (if running).
- **`mode: "unpinned"` only:** Pin to Dock.
- **`mode: "pinned"` only:** Move Left / Move Right (if `pinnedApps.length > 1`), Unpin from Dock.
- **Always shown:** Auto-Hide Dock toggle switch, Liquid Glass toggle switch.
- **`mode: "dock"` only:** Reset Pinned Apps.

---

## 9. `DesktopWidgets.qml`

Full-screen `WlrLayer.Bottom` layer (`always mapped` `visible: true` — same Qt 6.11.3 crash workaround as `OverlayHost`). Uses static wallpaper backdrop (`useScreencopy: false`) and passes `windowOffsetX: margins.left` (`20`), `windowOffsetY: margins.top` (`50`). Input mask covers **only** `leftCol` and `rightCol` (or `0x0` when hidden).

- **Left Column (`w: 296`, `spacing: 14`):**
  1. **Hero Clock (`h: 124`):** Centered layout without greeting; large `54px` bold `HH:mm` (`font.variableAxes: ({ "opsz": 32 })`) + baseline-aligned `17px` mono `ss`, above centered `dddd, MMMM d` date.
  2. **Icon Action Row (`h: 74`, `spacing: 14`):** Two equal-width (`141x74`) icon-only `GlassCard` buttons with no text:
     - **Notifications Center button (left):** Large `30px` bell icon (`notifications` / `notifications_active` / `notifications_off`) + subtle `8px` accent/purple dot badge when unread or DND. Click toggles `"notifications"` (`NotificationsPopover.qml`).
     - **Settings button (right):** Large `30px` `settings` gear icon. Click toggles `"settings"` (`SettingsPopover.qml`).
- **Right Column (`w: 306`, `spacing: 14`):**
  2. **Compact Telemetry & Quota Rings (`h: 86`):** Single vertically centered row of 4 label-free `CircularGauge` rings (`showLabel: false`, no header text or CPU temp badge): `CPU` (`memory`, `Theme.accent`), `RAM` (`developer_board`, `Theme.purple`), **Weekly Antigravity Quota** (`auto_awesome`, `SystemService.geminiWeeklyFraction`, radial `markerValue: geminiWeeklyPace`, color-coded `<= 20%` `Theme.red`, `<= 50%` `Theme.amber`, else `Theme.cyan`, click refreshes via `SystemService.refreshAgyQuota()`), and `BAT`/`CHG` (`battery_std`/`bolt`, `Theme.green` or `Theme.red <= 20%`).
  3. **Now Playing (`h: 132`):** `84x84` `ClippingRectangle` album art (or `album` icon) on the left; right column (`spacing: 10`) has a top `RowLayout` pairing single-line `MarqueeText` track title (`14px` bold, `maxChars: 12`) + artist (`12px`, `maxChars: 15`, both gated by `active: ShellState.widgetsVisible` and scrolling smoothly with soft edge fades when exceeding their character limit or width) on the left with a fixed-width right-aligned `67x58` real-time 10-bar `cava` spectrum visualizer (`SystemService.audioSpectrum`, `4px` bars, `3px` gap, `4..58px` height with `55ms OutQuad` smoothing, `Theme.accent` when active/playing else `Theme.glassBorderStrong`), above a full-width `30px` tall `RowLayout` of capsule prev / play-pause (`74px` preferred vs `46px` prev/next) / next buttons spanning the entire remaining widget width beside the album art.

---

## 10. `NotificationToasts.qml`

Stacked toast cards (`w: 344`, `t: Theme.barHeight + 12`, `r: 14`, `spacing: 10`) over `NotifService.toasts`. Exposes `readonly property alias hitRegionItem: toastCol` for `OverlayHost`'s input mask.
- Click anywhere on a toast card calls `NotifService.removeToast(id)` (leaves it in `history`).
- Displays `36x36` icon badge (`appIcon` or `notifications`), `appName`, `time`, `summary` (max 2 lines), `body` (max 3 lines).

---

## 11. `OsdOverlay.qml`

Centered bottom pill (`256x54`, `bottomMargin: 92`, `radius: Theme.radiusPill`), visible when `ShellState.osdVisible`. Displays `ShellState.osdIcon`, animated `8px` progress bar (`100ms OutCubic`), and `"Mute"` or `Math.round(osdValue * 100) + "%"`.

---

## 12. `WeatherPopover.qml`

Detailed weather dropdown (`w: 318`, `y: Theme.barHeight + 10`, `x` clamped to `ShellState.weatherAnchorX`, `transformOrigin: TopLeft`), opened by clicking the TopBar weather pill (`ShellState.activePopover === "weather"`).
- **Hero Header:** `56x56` `Theme.accentSoft` weather icon tile, `28px` bold temperature, High/Low pill (`H xx° · L yy°`), city + region, condition description, and clickable refresh pill (spinning `refresh` icon while `SystemService.weatherLoading` + `weatherUpdated` timestamp).
- **2x2 Metrics Grid:** Feels Like (`thermostat`), Humidity (`water_drop`), Wind (`air`), UV & Visibility (`wb_sunny`).
- **Sun & Pressure Strip:** Sunrise (`wb_twilight`), Sunset (`nights_stay`), and Pressure (`weatherPressure`).
- **3-Day Forecast:** Compact glass card listing `SystemService.weatherForecast` (`Today`, `Tomorrow`, day-of-week) with icon, condition, low and high temps.
- **Fallback:** Recessed loading/offline card when `!SystemService.weatherLoaded`.

---

## 13. `SettingsPopover.qml`

Full-featured live GUI configuration editor (`w: min(720, screenW - 40)`, `h: min(640, screenH - barHeight - 54)`, top-center `t: Theme.barHeight + 14`, `transformOrigin: Top`, `Escape` closes), opened via the desktop gear button (`ShellState.activePopover === "settings"`) or `qs -c material-glass ipc call shell toggleSettings`.
- **Inline Controls:** Reusable QML `component` primitives `SectionCard`, `ToggleRow`, `SliderRow` (click/drag only — wheel scrolling intentionally disabled so `Flickable` scrolling never mutates values — with override indicator & reset button), `TextFieldRow` (unfocused `Binding` sync), and `ChoiceRow`.
- **Header:** Active config file subtitle, `"Reload"` (`Quickshell.reload(false)`), and Close button.
- **4 Category Tabs:**
  1. **Shell & Theme (`general`):** Shell toggles (`Liquid Glass`, `Auto-Hide Dock`, `Desktop Widgets`, `Wobbly Windows`), scrollable Wallpaper picker (`ShellState.wallpapers` + refresh), Material 3 Dynamic Theme (`themeDynamicFromAudio`, `themeApplySystem`, all 10 `themeSchemeType` variants), all 8 Top Bar Clock settings, and Dynamic Workspaces (`dynamic`, `minCount`, `maxCount`). Writes live via `ShellConfig.setSetting(...)` & `ShellState`.
  2. **Liquid Glass (`glass`):** Surface scope selector (`Global`, `Bar`, `Dock`, `Popover`, `Widget`) with per-key and bulk `"Clear <surface>"` override resets. Exposes all 47 `liquid-glass.json` parameters across Shape & Optical Material, Glass Tint (RGBA + live swatch), Specular Glare, Time-of-Day Celestial Lighting (including manual preview hour lock & live `celestialPhase`), Environment IBL, Hemisphere & M3 Accent Rim, Pointer Catchlight, Fresnel Reflection, Directional Dark Edge, Shadow & Debug `step`. Updates live shader via `GlassConfig.setParam(...)`/`setTintParam(...)`/`setShadowPosParam(...)`.
  3. **Wayfire (`wayfire`):** Loads `~/.config/wayfire.ini` on open (`extLoader`) and writes surgically via symlink-safe `wfSaver` (`240ms` debounce, preserving comments/untouched keys; Wayfire hot-reloads in `40ms`): `[decoration]`, `[blur]`, `[animate]`, `[output:*] scale`, `[expo]`, `[scale]`, `[vswitch]`, `[idle]`, `[input]`, plus quick `"Open Wayfire Config Manager (WCM)"` launcher.
  4. **Lock Screen (`lock`):** Loads and surgically edits `~/.config/hypr/hyprlock.conf` (`hlSaver`, symlink-safe, `240ms` debounce): `general`, `background`, and `input-field` blocks, plus `"Test Lock Screen (Hyprlock)"` button.

---

## 14. `NotificationsPopover.qml`

Standalone Notification Center popover (`w: 340`, `h: min(410, max(240, screenH - barHeight - 260))`, anchored below the desktop bell/gear buttons at `l: 20, t: Theme.barHeight + 240`, `transformOrigin: TopLeft`, `Escape` closes), opened via the desktop bell button (`ShellState.activePopover === "notifications"`) or `qs -c material-glass ipc call shell toggleNotifications`.
- **Header:** `"Notifications"` title, DND toggle pill (`ShellState.dnd`), and `"Clear"` button (`NotifService.clearAll()`).
- **Empty State:** `notifications_off` / `notifications_none` icon and status label.
- **History List:** Scrollable `ListView` over `NotifService.history` showing app name, timestamp, per-item dismiss button (`NotifService.dismiss(id)`), summary (max 2 lines), and body (max 3 lines).
