# Quickshell Modules (`quickshell/modules/`)

Complete specification of all 16 UI modules: 5 per-monitor `PanelWindow` roots mounted by `shell.qml`, plus 11 overlay views hosted inside `OverlayHost`.

Related docs:
- [INDEX.md](INDEX.md) — Master file map
- [architecture-and-lifecycle.md](architecture-and-lifecycle.md) — `shell.qml` & IPC triggers
- [quickshell-services.md](quickshell-services.md) — Service APIs
- [quickshell-components.md](quickshell-components.md) — `GlassCard`, `LiquidGlassBackdrop`, `PillSlider`, `CircularGauge`, `MaterialIcon`, `FedoraLogo`, `MarqueeText`

---

## Master Summary Table

| Module | Root / Host | `WlrLayer` | `namespace` | Anchors / Size | `exclusionMode` / `exclusiveZone` | `keyboardFocus` | Input `mask` | Glass Surface & Backdrop | Trigger |
|---|---|---|---|---|---|---|---|---|---|
| `WallpaperLayer.qml` | `PanelWindow` | `Background` | `material-glass-wallpaper` | Full screen | `Ignore` | `None` | Empty (`Region {}`) | Dual-slot `Image` (`650ms` crossfade) | Always visible |
| `TopBar.qml` | `PanelWindow` | `Top` | `material-glass-bar` | `top,left,right`; `h=70` (`34px` bar strip + shadow headroom) | `exclusiveZone: 34` | `None` | `leftPill` + `dynamicIsland` + `rightPill` only | Transparent bar background; two unified floating `GlassCard` pills (`leftPill`, `rightPill`), static wallpaper fallback | Always visible |
| `Dock.qml` | `PanelWindow` | `Top` | `material-glass-dock` | `bottom`; `w=max(760, pill+160)`, `h=112` | `exclusiveZone: autoHide ? 0 : 64` | `None` | Hidden: bottom `14px`; Shown: full window | Global glass, live `ScreencopyView` | Always visible / hover bottom `14px` |
| `DesktopWidgets.qml` | `PanelWindow` | `Bottom` | `material-glass-widget` | Full screen (internal column margins `t=50, l=20, r=20` so global shadows never clip) | `Ignore` | `None` | `leftCol` + `rightCol` only (0x0 when hidden) | Global glass (`widgetSurface: true` fallback), static wallpaper | `Super+W`, Control Center, System Menu, Settings |
| `OverlayHost.qml` | `PanelWindow` | `Overlay` | `material-glass-popover` | Full screen | `Ignore` | `Exclusive` (`spotlight`, `clipboard`, `power`, `screenshare`), `OnDemand` (other modal), `None` | Full (modal), `358px` right strip (revealed toasts only), else `0x0` | Shared live `ScreencopyView` | Always mapped (`visible: true`) |
| `DynamicIslandBar.qml` | Inside `TopBar` | (Top) | — | Top-center (`h=26`, `w=76..360`) | — | (via bar) | (via bar) | Solid `#000000` (dark) / `#FFFFFF` (light) + M3 accents | Always visible (hides during expanded morph) |
| `DynamicIslandExpanded.qml` | Inside `OverlayHost` | (Overlay) | — | Top-center (`y=4`), `w=islandExpandedWidth (420)`, `h<=70%` | — | `OnDemand` (via host) | (via host) | Solid `#000000` (dark) / `#FFFFFF` (light) + `RectangularShadow` | Click compact island / `toggleIsland` |
| `SystemMenuPopover.qml` | Inside `OverlayHost` | (Overlay) | — | Top-left (`t=44, l=12`), `w=274` | — | (via host) | (via host) | Global glass (`elevated: true` fallback) | Bar logo / `toggleSystemMenu` |
| `ControlCenter.qml` | Inside `OverlayHost` | (Overlay) | — | Top-right (`t=44, r=12`), `w=348` | — | (via host) | (via host) | Global glass (`elevated: true` fallback) | Bar status pill / `Super` / `Super+C` |
| `CalendarNotifPopover.qml` | Inside `OverlayHost` | (Overlay) | — | Top-center (`t=44`), `w=306` | — | (via host) | (via host) | Global glass (`elevated: true` fallback) | Bar clock / `Super+N` |
| `NotificationsPopover.qml` | Inside `OverlayHost` | (Overlay) | — | Left below desktop bell (`t=274, l=20`), `w=340, h<=410` | — | `OnDemand` (via host) | (via host) | Global glass (`elevated: true` fallback) | Desktop bell button / `toggleNotifications` |
| `SpotlightOverlay.qml` | Inside `OverlayHost` | (Overlay) | — | Top-center (`t=14% height`), `w=580` | — | `Exclusive` (via host) | (via host) | Global glass (`elevated: true` fallback) + `0.30` dim scrim | `Super+R`, dock icon |
| `ClipboardPopover.qml` | Inside `OverlayHost` | (Overlay) | — | Top-center (`t=14% height`), `w<=540, h<=540` | — | `Exclusive` (via host) | (via host) | Global glass (`elevated: true` fallback) + `Theme.scrimBg` scrim | `Super+V` / `toggleClipboard` |
| `DockContextMenu.qml` | Inside `OverlayHost` | (Overlay) | — | Bottom clamped above dock (`y=h-height-76`), `w=242` | — | (via host) | (via host) | Global glass (`elevated: true` fallback) | Right-click dock item/bg |
| `NotificationToasts.qml` | Inside `OverlayHost` | (Overlay) | — | Top-right (`t=46, r=14`), `w=344` | — | (via host) | `hitRegionItem` (`358px` strip) | Global glass (`elevated: true` fallback) | `NotifService.toasts` |
| `OsdOverlay.qml` | Inside `OverlayHost` | (Overlay) | — | Bottom-center (`b=92`), `256x54` (meter) or `>=192x54` (toggle) | — | (via host) | (pass-through) | Global glass (`elevated: true` fallback) | Volume, mic mute (`Fn+F4`), screen & keyboard brightness keys/EC events |
| `WeatherPopover.qml` | Inside `OverlayHost` | (Overlay) | — | Top-left below weather pill (`y=44, x=clamped weatherAnchorX`), `w=318` | — | (via host) | (via host) | Global glass (`elevated: true` fallback) | Bar weather pill / `toggleWeather` |
| `SettingsPopover.qml` | Inside `OverlayHost` | (Overlay) | — | Top-center (`t=48`), `max 720x640` | — | `OnDemand` (via host) | (via host) | Global glass (`elevated: true` fallback) | Desktop gear button / `toggleSettings` |
| `ScreenSharePicker.qml` | Inside `OverlayHost` | (Overlay) | — | Centered (`w=440` single / `w<=680` multi) | — | `Exclusive` (via host) | (via host) | Global glass (`elevated: true` fallback) + `Theme.scrimBg` scrim | `wf-screencast-picker` (`xdg-desktop-portal-wlr`) |

---

## 1. `TopBar.qml`

Transparent full-width top bar (`exclusiveZone: Theme.barHeight` = `34px`, `implicitHeight: Theme.barHeight + 36` so fallback drop shadows never clip) with **no full-bar glass strip or divider** — the desktop background shows straight through. Input `mask` is restricted to `leftPill`, `dynamicIsland`, and `rightPill` so empty bar space stays click-through. All three floating pills align horizontally at `y: IslandService.compactTopY` (`4px`) and `height: IslandService.compactHeight` (`26px`, `radius: height * 0.5`).

- **Left Pill (`leftPill`, unified `GlassCard` at `leftMargin: 12`, `spacing: 3`, `1x12` subtle vertical dividers between segments; inner segments `22px` tall, transparent at rest with concentric hover/active pill tint & press glow on `leftPill`):**
  1. **System Menu button (`30x22`):** Adaptive vector `FedoraLogo` (`size: 16`, badge tracks `Theme.accent`, inner `"f"` stays white). Click toggles `"system"` popover.
  2. **Workspaces segment (`22px` tall):** Repeats `WayfireService.workspaces`. Active dot `22x7` (`Theme.accent`), occupied `9x7`, empty `7x7`. Left-click dot switches workspace; right-click calls `WayfireService.toggleOverview()`; wheel steps workspace `±1`.
  3. **Weather segment (`22px` tall):** Displays `SystemService.weatherIcon` (`15px`) and `SystemService.weatherTemp` (`12px` DemiBold). Left-click stores screen X and calls `ShellState.openWeatherPopover(pos.x)` to expand `WeatherPopover`; right-click calls `SystemService.refreshWeather()`.
- **Center Cluster:**
  - **Dynamic Island (`DynamicIslandBar.qml`, `26px` tall):** Pitch-black (dark mode) / pure-white (light mode) Apple-style Dynamic Island pill with a `1px` `islandBorder` outline and Material 3 accents. Hosts the live clock (keeping all `ShellConfig.clock*` keys), configurable compact activity (`Antigravity` static system-themed symbol + circular progress ring, or `Media` album art + tap-to-pause faux visualizer), and vertical scroll-down/scroll-up peek banners. Left-click expands `"island"`; right-click opens `"calendar"`.
- **Right Pill (`rightPill`, unified `GlassCard` at `rightMargin: 12`, `spacing: 3`, `1x12` subtle vertical divider shown when tray items exist; inner segments `22px` tall, transparent at rest with concentric hover/active pill tint & press glow on `rightPill`):**
  1. **System Tray (`SystemTray.items`):** `24x22` buttons (`15x15` `IconImage`). Left-click activates (or opens menu if `onlyMenu`); right-click displays menu at mapped `(pos.x, Theme.barHeight)`; middle-click calls `secondaryActivate()`.
  2. **Control Center Status segment (`22px` tall):** Shows Wi-Fi/Ethernet icon, Bluetooth icon (accent when connected), Volume icon, and Battery icon + percent (if `hasBattery`; green charging, red `<= 18%`). Click toggles `"control"`; wheel adjusts volume `±5%` and shows OSD.

---

## 2. `Dock.qml`

Bottom-edge floating Liquid Glass dock (`implicitHeight: 112`, `implicitWidth: max(760, dockPill.implicitWidth + 160)`). Uses **live DMABUF `ScreencopyView`** (`useScreencopy: true`) and passes exact `windowOffsetX`/`windowOffsetY` (including animated `dockSlide.y`) so glass refraction stays locked to the desktop behind it.

### Auto-Hide & Capture State Machine
- **Hot edge:** `14px` tall bottom strip with subtle `96x3.5` pill indicator when hidden.
- **Hover detection:** Root `dockStage` wraps both `hotEdge` and `dockPill` with `HoverHandler` (`stageHover`, `edgeHover`) plus `dockBgMouse.containsMouse` and an `activeSlotHovers > 0` counter (paired via `onContainsMouseChanged` + `Component.onDestruction` cleanup so dynamic delegate recreation never leaks hover state).
- **Show flow:** When `GlassBridge.connected` is `true`, reveals immediately (`dockRevealed = true`, zero capture delay) with live `mg-glass` compositor refraction. Otherwise (fallback), on `pointerInside` becoming true while hidden -> calls `dockBackdrop.capture(0)` (grabs live screen immediately *before* dock slides in — zero feedback loop) -> starts `revealDelayTimer` (`46ms` fallback). `dockBackdrop.onCaptured` reveals immediately (~42ms) if pointer is still inside.
- **Hide flow:** When `!pointerInside && !menuOpen` -> `hideTimer` (`520ms`) sets `dockRevealed = false` and clears `hoveredIndex = -1`.
- **Slide animation:** Analytical spring (`_dockSpring` initialized in `Component.onCompleted`, driven by `GlassPhysics.dockOpen`/`dockClose`) animates `dockPill.slideY` `96 <-> 0` while `opacity` transitions `0 <-> 1` (`160ms OutCubic`).
- **On startup (`Component.onCompleted`):** If `!dockAutoHide`, `initialCaptureTimer` (`250ms`) captures backdrop.
- **Live theme/wallpaper recapture:** When `ShellState.currentWallpaper` (`700ms`), `Theme.effectiveMode` (`750ms`), or `Theme.systemThemeApplied` (`550ms`) fires while `dockShown` is `true`, `dockThemeRecapture` briefly hides the `dockPill` wrapper (`_recapturing: true` -> `opacity: 0` with no animation), calls `dockBackdrop.capture(32)`, and restores opacity in `onCaptured` (with `160ms` `dockRecaptureFallback`).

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
   - **Overview (`view_cozy`):** left-click `WayfireService.toggleOverview()`, right-click Dock Settings (`mode: "dock"`).
   - **Applications (`apps`):** left-click `ShellState.togglePopover("spotlight")`, right-click Dock Settings (`mode: "dock"`).
- Right-clicking the dock background also opens `mode: "dock"`.

---

## 3. `OverlayHost.qml`

> [!WARNING]
> **Critical Invariant (Qt 6.11.3 Crash Workaround):** `OverlayHost` **MUST stay `visible: true` permanently**. Destroying/recreating the Wayland layer surface triggers a Qt 6.11.3 `QWaylandWindow::calculateScreenFromSurfaceEvents` crash, and keeping it mapped keeps `ScreencopyView` warm (fallback mode) and its `mg-glass` transformer attached.
>
> **Live `mg-glass` fast-path:** When `GlassBridge.connected` is `true`, `overlayBackdrop` is `suspended`, `ScreencopyView` / `_recapturing` hides are bypassed, and popovers, toasts, and OSD reveal immediately without the `~42ms` capture delay (using `Qt.callLater` for modal popovers so lazy `PopoverLoader` cards still play their bouncy spring reveal).

- Single shared `LiquidGlassBackdrop { id: overlayBackdrop; useScreencopy: true }`.
- **Two-phase overlay reveal (popovers, toasts, and OSD):**
  1. When `ShellState.activePopover` changes to non-empty -> stops pending theme recaptures, records `hadOverlay` (`revealedPopover !== "" || toastsRevealed || osdRevealed`), clears `revealedPopover = ""`, `toastsRevealed = false`, and `osdRevealed = false`, calls `overlayBackdrop.capture(hadOverlay ? 16 : 0)` (immediate capture from idle; 1-frame defer only when clearing a visible overlay so toasts/OSD never get baked into the popover backdrop), and restarts `revealFallback` (`115ms`).
  2. When `NotifService.toasts` becomes non-empty while `!toastsRevealed` (or `ShellState.osdVisible` becomes `true` while `!osdRevealed`): if another overlay is already visible (`hasModalPopover`, `toastsRevealed`, or `osdRevealed`), reveals immediately using the existing clean backdrop (preventing self-capture feedback loops on stacked toasts or dismissal); otherwise captures cleanly via `overlayBackdrop.capture(0)` and restarts `revealFallback` (`115ms`).
  3. When `overlayBackdrop.onCaptured` fires (~42ms from idle) or `revealFallback` expires -> reveals active `revealedPopover`, `toastsRevealed`, and/or `osdRevealed` so every overlay fades/scales in over the freshly captured frame.
- **Live theme/wallpaper recapture while open:** All overlay children (`PopoverLoader`s, `NotificationToasts`, `OsdOverlay`) sit inside `Item { id: overlayContent; opacity: host._recapturing ? 0.0 : 1.0 }`. When `ShellState.currentWallpaper` (`700ms`), `Theme.effectiveMode` (`750ms`), or `Theme.systemThemeApplied` (`550ms`, after `wf-theme` finishes updating GTK/Qt/Electron apps) fires while `hasVisibleOverlay` is true, `themeRecaptureTimer` sets `_recapturing = true` (zero focus loss, zero `PopoverLoader` unload, zero scroll reset), calls `overlayBackdrop.capture(32)`, and clears `_recapturing = false` on `overlayBackdrop.onCaptured` (with `160ms` `recaptureFallback`).
- **Click-outside catcher:** Full-screen `MouseArea` (`Left | Right`) visible only when `hasModalPopover`, calls `ShellState.closePopovers()`.
- **Lazy `PopoverLoader` hosting:** All 10 modal popovers (`SystemMenuPopover`, `WeatherPopover`, `ControlCenter`, `CalendarNotifPopover`, `NotificationsPopover`, `SpotlightOverlay`, `ClipboardPopover`, `DockContextMenu`, `SettingsPopover`, `PowerCountdownOverlay`) are wrapped in an inline `component PopoverLoader: Loader` that activates immediately when `ShellState.activePopover === popoverName` (loading during the ~42ms capture window) and unloads `320ms` after closing (after the close animation finishes), eliminating idle RAM and hidden `GlassCard` binding churn while keeping the `OverlayHost` `PanelWindow` permanently mapped. `NotificationToasts` and `OsdOverlay` stay eagerly hosted.

---

## 4. `SystemMenuPopover.qml`

Top-left popover (`w: 274`, `t: Theme.barHeight + 10`, `l: 12`, `transformOrigin: TopLeft`).
- **About card (`h: 62`):** Adaptive vector `FedoraLogo` (`size: 26`), `"Fedora 44"`, and `userName@hostName`.
- **Menu actions (6):** Overview (`Super+\``), Window Spread (`Super+S`), Toggle Widgets (`Super+W`), Wayfire Config Manager (`wcm`), System Settings (`gnome-control-center`), Reload Shell (`Quickshell.reload(false)`).

---

## 5. `ControlCenter.qml`

Top-right popover (`w: 348`, `t: Theme.barHeight + 10`, `r: 12`, `transformOrigin: TopRight`). Triggered by the top-bar status pill, tapping `Super`, or `Super+C`.
- **Account Info Card (`h: 58`):** Circular `40x40` `ClippingRectangle` displaying the user's GDM profile picture (`SystemService.avatarPath` from AccountsService, fallback `person` icon), display name (`SystemService.realName || SystemService.userName`), `userName@hostName`, and subtle right-side `logout` hint icon. Hovering over the card for `500ms` (`logoutRevealTimer` + synced bottom dwell progress hairline `dwellAnim`) crossfades the card into a danger-red `"Log Out"` / `"Click to end session"` action (`logout` icon) that executes `wayland-logout` when clicked (clicking before reveal is a no-op; leaving hover or closing the popover resets via `resetLogoutReveal()`).
- **Utility Bar:** Battery pill (`percent% · Charging` or `· X.XW` when `> 0.5W`) + 2 circular icon buttons: Screenshot (`wf-screenshot area`) and Settings (`gnome-control-center`).
- **2x2 Quick Toggle Grid:**
  1. Wi-Fi / Ethernet (`SystemService.toggleWifi()`)
  2. Bluetooth (`SystemService.toggleBluetooth()`, shows connected device name)
  3. Focus / Do Not Disturb (`ShellState.dnd = !ShellState.dnd`, purple accent)
  4. Power Profile (`SystemService.cyclePowerProfile()`, orange Performance / green Power Saver / neutral Balanced)
- **Quick Chips Row (3 chips):** Light/Dark Mode (`Theme.toggleMode()`, `light_mode`/`dark_mode`), Widgets (`ShellState.widgetsVisible`), and Wobbly (`ShellState.toggleWobbly()`).
- All active tile icons, switches, and danger buttons across Control Center and the other popovers use `Theme` mode-adaptive tokens (`accentFg`, `m3OnTertiary`, `statusFg`, `dangerSoft`/`dangerHover`/`dangerBorder`, `trackBg`, `inputBg`, `switchTrackOff`/`switchKnobOff`, `indicatorStrong`/`indicatorMuted`, `scrimBg`).
- **Sliders Card (`PillSlider`):**
  - Sound: `0.0..1.0` (`SystemService.setVolume`, icon click `toggleMute`) with an expandable **Output Device Selector** pill on the Sound header row showing the active sink icon + `SystemService.activeSinkLabel`; clicking expands a collapsible list of `SystemService.audioSinks` (capped at `156px` scrollable) that switches the default PipeWire output via `SystemService.setDefaultAudioSink(node)` (`Pipewire.preferredDefaultAudioSink`). Note: keybinds allow up to `1.25` via `wpctl`, slider caps at `1.0`.
  - Display: header row pairs `"Display"` with a clickable **Display Mode** pill (`DisplayService.modeIcon` + `DisplayService.shortModeLabel` + `chevron_right`, always visible) that opens `DisplayModeOverlay.qml` (`ShellState.activePopover = "displays"`), above the brightness `PillSlider` (`visible: SystemService.hasBacklight`, `0.05..1.0`, `SystemService.setBrightness`, amber fill).
- **Now Playing Mini Card (`visible: hasActiveMedia`):** `46x46` rounded album art (or `music_note`), title/artist, prev / play-pause / next buttons.
- **Power Actions Row (4):** Lock (`hyprlock`), Sleep (`systemctl suspend`), Reboot (`ShellState.requestPowerAction("reboot")` -> 5s `PowerCountdownOverlay`), Shutdown (`power_settings_new`, `ShellState.requestPowerAction("shutdown")` -> 5s `PowerCountdownOverlay`, danger red accent).

---

## 6. `CalendarNotifPopover.qml`

Top-center interactive calendar popover (`w: 306`, `t: Theme.barHeight + 10`, `transformOrigin: Top`). Notifications were moved out to `NotificationsPopover.qml`.
- **Today header:** `dddd`, `MMMM d, yyyy`.
- **Month navigation:** `chevron_left` / `chevron_right` adjust `monthOffset`; clicking month title resets `monthOffset = 0`.
- **Monday-start 42-cell grid (`6x7`):** Highlights today with `Theme.accent` circle and dims out-of-month days (`opacity: 0.45`).

---

## 7. `SpotlightOverlay.qml`

Centered launcher modal (`w: 580`, `topMargin: 14% * height`, `radius: 22`, `transformOrigin: Top`) over a `30%` dark dim scrim. Requests `WlrKeyboardFocus.Exclusive` via `OverlayHost`.
- Opening (`Component.onCompleted` and `onVisibleChanged`) clears `query` / `searchInput.text`, resets `selectedIndex = 0`, and immediately focuses `searchInput` (`focus: true` + `forceActiveFocus()` on open, `onRevealedChanged`, `Window.activeChanged`, and `16ms` `focusDelay` fallback) so typing starts inside the search box immediately after `Super+R`.
- **Keyboard shortcuts:** `Escape` closes; `Enter`/`Return` launches selected (or copies calc result); `Up`/`Down` wraps selection.
- **Inline Calculator (`calcResult`):** Activates for queries of length `>= 2` starting with `=` or matching pure arithmetic `/^[0-9+\-*/().%\s^]+$/` containing an operator. Replaces `^` with `**`, evaluates via `Function('"use strict"; return (...)')()`, rounds non-integers to 6 decimals. Pressing Enter copies result via `wl-copy`.
- **Empty-query Quick Chips:** Overview (`overview`), Window Spread (`scale`), Screenshot (`wf-screenshot area`), Wayfire Settings (`wcm`).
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

Full-screen `WlrLayer.Bottom` layer (`always mapped` `visible: true` — same Qt 6.11.3 crash workaround as `OverlayHost`). Uses static wallpaper backdrop (`useScreencopy: false`). Keeps zero `PanelWindow` margins (positioning `leftCol` and `rightCol` via internal anchor margins `left/right: 20`, `top: Theme.barHeight + 16`) so global exterior drop shadows on widget cards are never clipped at window edges. Input mask covers **only** `leftCol` and `rightCol` (or `0x0` when hidden).

- **Left Column (`w: 296`, `spacing: 14`):**
  1. **Hero Day & Date (`h: 112`):** Centered layout bound to minute-quantized `SystemService.nowMinuteMs` (since `TopBar` already shows the live clock); large `34px` bold weekday (`dddd`, `HorizontalFit` down to `24px`, `font.variableAxes: ({ "opsz": 32 })`) above centered `14px` medium current date (`MMMM d, yyyy`). Hoverable/clickable to toggle `"calendar"` (`CalendarNotifPopover.qml`); highlights only on pointer hover (the top bar clock pill holds the active-calendar highlight).
  2. **Icon Action Row (`h: 74`, `spacing: 14`):** Two equal-width (`141x74`) icon-only `GlassCard` buttons with no text:
     - **Notifications Center button (left):** Large `30px` bell icon (`notifications` / `notifications_active` / `notifications_off`) + subtle `8px` accent/purple dot badge when unread or DND. Click toggles `"notifications"` (`NotificationsPopover.qml`).
     - **Settings button (right):** Large `30px` `settings` gear icon. Click toggles `"settings"` (`SettingsPopover.qml`).
- **Right Column (`w: 306`, `spacing: 14`):**
  2. **Compact Telemetry & Quota Rings (`h: 86`):** Single vertically centered row of 4 label-free `CircularGauge` rings (`showLabel: false`, no header text): `CPU` (`memory`, `Theme.accent`), `RAM` (`developer_board`, `Theme.purple`), **Antigravity Quota** (`auto_awesome`, outer ring `SystemService.geminiWeeklyFraction` with radial `markerValue: geminiWeeklyPace`, hides the center `valueText` when full (`geminiWeeklyPercent >= 100`) to show a centered `20px` icon cleanly inside the inner ring, color-coded `<= 20%` `Theme.red`, `<= 50%` `Theme.amber`, else `Theme.cyan`, plus a thin text-free concentric inner ring `innerValue: gemini5hFraction` showing 5h limits, color-coded `<= 20%` `Theme.red`, `<= 50%` `Theme.amber`, else `Theme.accent`; click refreshes via `SystemService.refreshAgyQuota()`), and **CPU Temperature** (`thermostat`, scaled to `100°C` via `min(1.0, cpuTemp / 100.0)`, `valueText: cpuTemp + "°C"` or `"--"`, color-coded `>= 80°C` `Theme.red`, `>= 65°C` `Theme.amber`, else `Theme.green`, or `Theme.textMuted` when `<= 0`).
  3. **Now Playing (`h: 132`, auto-hidden when idle):** Driven by `hasMedia` (`SystemService.hasActiveMedia && SystemService.mediaTitle !== "Nothing Playing"`) and `mediaShown` (synced via `syncMediaVisibility()`). Hidden (`visible: opacity > 0.001`, `enabled: mediaShown`) when no media is loaded so `rightCol`'s input mask collapses to the telemetry card alone; stays visible while playing **or** paused. When media loads/starts playing, slowly appears via a `hidden -> shown` state transition (`opacity 0 -> 1` in `750ms OutCubic`, `scale 0.95 -> 1.0` and `Translate` `mediaSlide.y -14 -> 0` in `800ms OutQuint`, with `windowOffsetY: mediaSlide.y` keeping refraction UVs locked). When `hasMedia` clears (player closed or empty `"Nothing Playing"` state), waits `350ms` (`mediaHideDelay`, preventing flicker on brief track-change metadata blanks) before fading out (`420ms InOutCubic`). Contains `84x84` `ClippingRectangle` album art (or `album` icon) on the left; right column (`spacing: 10`) has a top `RowLayout` pairing single-line `MarqueeText` track title (`14px` bold, `maxChars: 12`) + artist (`12px`, `maxChars: 15`, both gated by `active: ShellState.widgetsVisible && mediaCard.visible` and scrolling smoothly with soft edge fades when exceeding their character limit or width) on the left with a fixed-width right-aligned `67x58` real-time 10-bar `cava` spectrum visualizer (`SystemService.audioSpectrum`, `4px` bars, `3px` gap, `4..58px` height with `55ms OutQuad` smoothing, `Theme.accent` when active/playing else `Theme.glassBorderStrong`), above a full-width `30px` tall `RowLayout` of capsule prev / play-pause (`74px` preferred vs `46px` prev/next) / next buttons spanning the entire remaining widget width beside the album art.

---

## 10. `NotificationToasts.qml`

Stacked toast cards (`w: 344`, `t: Theme.barHeight + 12`, `r: 14`, `spacing: 10`, symmetric `12px` vertical padding `implicitHeight: tRow.implicitHeight + 24`) over `NotifService.toasts`. Controlled by `property bool revealed` (`visible: revealed && NotifService.toasts.length > 0`) from `OverlayHost`'s two-phase capture so toasts never self-capture into `overlayBackdrop`, animating in with `opacity` (`150ms OutCubic`) and `scale` (`0.97 -> 1.0`, `190ms OutBack`, `transformOrigin: TopRight`). Exposes `readonly property alias hitRegionItem: toastCol` for `OverlayHost`'s input mask.
- Click anywhere on a toast card calls `NotifService.removeToast(id)` (leaves it in `history`).
- Displays `36x36` icon badge (`appIcon` or `notifications`), `appName`, `time`, `summary` (max 2 lines), `body` (max 3 lines).

---

## 11. `OsdOverlay.qml`

Centered bottom pill (`height: 54`, `bottomMargin: 92`, `radius: Theme.radiusPill`), controlled by `property bool revealed` (`visible: revealed && ShellState.osdVisible`) from `OverlayHost`'s two-phase capture (with a `16ms` recapture guard if an OSD hid within `120ms` to prevent self-capture ghosting) with `opacity` (`140ms OutCubic`) and `scale` (`0.96 -> 1.0`, `180ms OutBack`, `transformOrigin: Bottom`). Supports two modes:
- **Meter mode (`ShellState.osdShowBar === true`, `w: 256`):** Volume, screen brightness, and keyboard backlight — displays `ShellState.osdIcon`, animated `8px` progress bar (`100ms OutCubic`), and `ShellState.osdText` (e.g. `"Off"` / `"50%"` / `"100%"`) or fallback `"Mute"` / `Math.round(osdValue * 100) + "%"`.
- **Compact toggle mode (`ShellState.osdShowBar === false`, `w: max(192, toggleRow.implicitWidth + 36)`):** Microphone mute toggle (`Fn+F4`) — centered `mic` / `mic_off` icon (`Theme.red` when muted, `Theme.accent` when active) + status label (`"Microphone On"` / `"Microphone Off"`).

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
  1. **Shell & Theme (`general`):** Shell toggles (`Liquid Glass`, `Auto-Hide Dock`, `Desktop Widgets`, `Wobbly Windows`), **Wallpaper** picker with Dark/Light `Target Mode` `ChoiceRow` (`settingsWin.wpEditMode`, showing assigned basename and writing via `ShellState.setWallpaper(path, mode)`), **Material 3 Dynamic Theme** (`Appearance Mode` `Dark`/`Light` disabling auto-schedule on manual pick, `Auto-Switch by Time of Day` toggle showing active mode, `Light Mode Starts (HH:MM)` / `Dark Mode Starts (HH:MM)` inputs, `themeDynamicFromAudio`, `themeApplySystem`, all 10 `themeSchemeType` variants), all 8 Top Bar Clock settings, **Dynamic Island** settings, **Music & Media** source selector (`Specific Apps` / `All Apps` `ChoiceRow`, comma-separated `Allowed Apps` `TextFieldRow`, and one-click toggle chips for live detected & configured MPRIS players writing `media.allowedPlayers`), and Dynamic Workspaces (`dynamic`, `minCount`, `maxCount`). Writes live via `ShellConfig.setSetting(...)` & `ShellState`.
  2. **Liquid Glass (`glass`):** Independent global **Dark Glass / Light Glass** mode profile selector (`settingsWin.glassMode`, synced to `Theme.effectiveMode` on open, with a `"Reset light defaults (N)"` button for Light Glass overrides and a quick `"Preview Light/Dark Mode"` button when editing the inactive mode). All glass surfaces adhere to these global profiles. Exposes all 47 `liquid-glass.json` parameters across Shape & Optical Material, Glass Tint (RGBA + live swatch), Specular Glare, Time-of-Day Celestial Lighting (including manual preview hour lock & live `celestialPhase`), Environment IBL, Hemisphere & M3 Accent Rim, Pointer Catchlight, Fresnel Reflection, Directional Dark Edge, Shadow & Debug `step`. Updates live shader via `GlassConfig.setParam(..., glassMode)`/`setTintParam(...)`/`setShadowPosParam(...)`.
  3. **Wayfire (`wayfire`):** Loads `~/.config/wayfire.ini` on open (`extLoader`) and writes surgically via symlink-safe `wfSaver` (`240ms` debounce, preserving comments/untouched keys; Wayfire hot-reloads in `40ms`): `[decoration]`, `[blur]`, `[animate]`, `[mg-switcher]` (`overlay_delay_ms`, `include_minimized`, `all_workspaces`), `[output:*] scale`, `[expo]`, `[scale]`, `[vswitch]`, `[idle]`, `[input]`, plus quick `"Open Wayfire Config Manager (WCM)"` launcher.
  4. **Lock Screen (`lock`):** Loads and surgically edits `~/.config/hypr/hyprlock.conf` (`hlSaver`, symlink-safe, `240ms` debounce): `general`, `background`, and `input-field` blocks, plus `"Test Lock Screen (Hyprlock)"` button.

---

## 14. `NotificationsPopover.qml`

Standalone Notification Center popover (`w: 340`, `h: min(410, max(240, screenH - barHeight - 260))`, anchored below the desktop bell/gear buttons at `l: 20, t: Theme.barHeight + 240`, `transformOrigin: TopLeft`, `Escape` closes), opened via the desktop bell button (`ShellState.activePopover === "notifications"`) or `qs -c material-glass ipc call shell toggleNotifications`.
- **Header:** `"Notifications"` title, DND toggle pill (`ShellState.dnd`), and `"Clear"` button (`NotifService.clearAll()`).
- **Empty State:** `notifications_off` / `notifications_none` icon and status label.
- **History List:** Scrollable `ListView` over `NotifService.history` showing app name, timestamp, per-item dismiss button (`NotifService.dismiss(id)`), summary (max 2 lines), and body (max 3 lines).

---

## 15. `WallpaperLayer.qml`

Full-screen `WlrLayer.Background` (`namespace: "material-glass-wallpaper"`, `exclusionMode: ExclusionMode.Ignore`, `keyboardFocus: WlrKeyboardFocus.None`, empty `mask: Region {}`, `visible: true` permanently — same Qt 6.11.3 Wayland workaround as `OverlayHost` and `DesktopWidgets`). Fallback window background color tracks `Theme.m3SurfaceContainerLowest`.
- **Dual-slot GPU crossfade (`bgA`/`bgB`):** Renders `ShellState.currentWallpaper` with `Image.PreserveAspectCrop`, `asynchronous: true`, `cache: true`, `smooth: true`, `mipmap: true`. First load paints immediately at `opacity: 1.0`, records `_displayedPath` from `incoming.source`, and starts a one-shot `300ms` `swaybgCleanupTimer` (guarded by `_swaybgCleaned`) that runs `pkill -x swaybg` so the boot `swaybg` fallback surface does not linger underneath on `WlrLayer.Background` (which otherwise caused Wayfire's Alt+Tab `switcher` to render the stale boot wallpaper on top). Subsequent mode or wallpaper changes load into the inactive slot (`z: 2`), animate `opacity: 0.0 -> 1.0` over `650ms Easing.InOutCubic` once `Image.Ready`, swap active slots, and flush any `_queuedPath` received mid-transition.

---

## 16. `ClipboardPopover.qml`

Centered searchable `cliphist` clipboard history modal (`w: min(540, parent.width - 40)`, `h: min(540, max(260, parent.height - 14% - 88))`, `topMargin: 14% * height`, `radius: 22`, `transformOrigin: Top`, `elevated: true`) over `Theme.scrimBg` scrim. Requests `WlrKeyboardFocus.Exclusive` via `OverlayHost` and is triggered by `Super+V` (`qs -c material-glass ipc call shell toggleClipboard`).
- **Lifecycle & Loading (`onOpened`):** Called from both `Component.onCompleted` and `onVisibleChanged` when visible; clears `query`, resets `selectedIndex = 0`, restarts `focusDelay` (`25ms`) to focus `searchInput`, and spawns `loaderProc` (`python3 -c` running `cliphist -preview-width 160 list`, up to 100 entries).
- **Image Preview Thumbnails:** Detects `[[ binary data <size> <fmt> [<dims>] ]]` image entries (`png`, `jpg`/`jpeg`, `webp`, `bmp`, `gif`), decodes up to the 24 newest images via `cliphist decode <id>` into `~/.cache/material-glass/cliphist/<id>.<ext>` (atomic write, auto-pruning stale cached files), and renders `88x50` `ClippingRectangle` thumbnails (`Image.PreserveAspectCrop`, `asynchronous: true`, `cache: false`, `sourceSize.height: 100`) with formatted metadata (`FMT · W×H · SIZE`). Non-image binary entries show a `data_object` icon badge; text entries show a `notes` badge and 2-line wrapped preview.
- **Search & Actions:** Live case-insensitive substring filtering across `preview`, `meta`, and `"image screenshot picture"` keywords for image items. Header shows item count badge (`N` or `M / N`) and `"Clear"` (`delete_sweep`) wipe button (`cliphist wipe` + removes thumbnail cache). Each row exposes a hover/selected per-entry delete button (`delete_outline` -> `printf '%s\n' "$raw" | cliphist delete` + removes cached thumbnail).
- **Keyboard Shortcuts:** `Escape` closes; `Up`/`Down` wraps selection and scrolls `clipList` (`ListView.Contain`); `Enter`/`Return` (or row click) copies via `cliphist decode "<id>" | wl-copy` and closes; `Delete` (when search input is empty) or `Shift+Delete` deletes the selected entry in place.

---

## 17. `PowerCountdownOverlay.qml`

Centered 5-second power confirmation modal (`w: 336`, `radius: 24`, `revealEdge: Item.Center`, `elevated: true`) over `Theme.scrimBg`, hosted via `OverlayHost` (`popoverName: "power"`, `WlrKeyboardFocus.Exclusive`). Triggered by Reboot and Shutdown in `ControlCenter.qml` via `ShellState.requestPowerAction("reboot" | "shutdown")`.
- **Countdown Ring & Copy:** GPU `Shape` / `PathAngleArc` smoothly drains `1.0 -> 0.0` over `5000ms` around the centered power/restart icon and live tabular seconds counter (`5..1`), paired with `"Shutting Down"` / `"Restarting"` and `"Shutting down in N seconds"` / `"Restarting in N seconds"`.
- **Actions & Keyboard:** `"Cancel"` button, clicking outside the card, or pressing `Escape` cancels the countdown cleanly via `ShellState.cancelPowerAction()`. `"Shut Down Now"` / `"Restart Now"` button or pressing `Enter`/`Return` executes immediately via `ShellState.executePowerActionNow()` (no keyboard shortcut hint text is displayed in the UI).

---

## 18. `DynamicIslandBar.qml` & `DynamicIslandExpanded.qml`

Apple-style Dynamic Island with strict high-contrast styling (solid `#000000` + `#FFFFFF` text in dark mode; solid `#FFFFFF` + `#000000` text in light mode; Material 3 `m3Primary` / `m3Tertiary` / `m3Error` accents; zero Liquid Glass shader).

- **Compact (`DynamicIslandBar.qml`):** Centered in `TopBar.qml` (`h: 26`, `r: 13`, spring-animated width via `dockOpen`/`dockClose`, staggered `dockIcon` side-slot pops, smoothly interpolated center insets, `SpringDriver` hover/press). Displays the preferred active activity (`ShellConfig.islandCompactActivity`: `"antigravity"` or `"media"`, with fallback to the other active activity or clock-only idle). Shifting between music, agent, and peek icons cross-morphs left and right slots with staggered spring scale/slide/fade and a subtle droplet breath on the pill, while preserving outgoing glyphs during collapse-to-idle. Temporarily scrolls peek banners down over the clock (`popoverOpenSlide`, `MarqueeText` overflow, continuous scroll on banner→banner transitions) driven by `IslandService`. Tapping the media faux visualizer toggles play/pause; left-clicking the pill expands `"island"`; right-clicking toggles `"calendar"`.
- **Expanded (`DynamicIslandExpanded.qml`):** Hosted in `OverlayHost` (`popoverName: "island"`, kept alive until `IslandService.morphActive` settles), bypassing screencopy capture delay and morphing smoothly from `(IslandService.compactWidth, 26, r: 13)` to `(islandExpandedWidth, targetHeight, r: 30)` and back to `(IslandService.compactTargetWidth, 26, r: 13)` with a full-fidelity compact ghost handoff (left/right glyphs + clock), unfurling/tucking interior choreography, and `RectangularShadow`. When media or Antigravity agents are active, shows a utility header (clock, date, animated vertical-roll `"Agents"` / `"Media"` switcher pill, Calendar shortcut button) above an animated persistent-section stage that glides **Antigravity Mission Control** and **Media** smoothly on priority swaps and crossfades/resizes cleanly when activities appear or finish. When idle (no active media or agents), hides the utility header and centers a minimal greeting, large tabular clock with seconds, and fine-print day & date (clicking the date opens `"calendar"`). Configured via `SettingsPopover.qml` (**Dynamic Island** card) and `qs -c material-glass ipc call shell toggleIsland`.

---

## 19. `ScreenSharePicker.qml`

Centered PipeWire / `xdg-desktop-portal-wlr` screen-share picker modal (`w: 440` for a single source, `w: min(680, parent.width - 48)` 2-column grid for multiple sources, `radius: 24`, `revealEdge: Item.Center`, `elevated: true`) over `Theme.scrimBg`, hosted via `OverlayHost` (`popoverName: "screenshare"`, `WlrKeyboardFocus.Exclusive`). Opened via `qs -c material-glass ipc call shell openScreenSharePicker <payloadJson>` from `bin/wf-screencast-picker`.
- **Display Cards:** 16:9 `ClippingRectangle` previews displaying pre-captured `grim` snapshots (or monitor/window fallback icons), top-left connector pill (`eDP-1`, etc.), top-right `Theme.accent` selection checkmark, friendly display title (`Built-in Display` for `eDP*`/`LVDS*`/`DSI*`, or monitor description), and live physical resolution + scale metadata derived from `Quickshell.screens`.
- **Actions & Keyboard:** Single-click selects a source; double-click, `"Share"` button, or `Enter`/`Return`/`Space` confirms via `ShellState.selectScreenShare(raw)`. Arrow keys / `Tab` / `1`–`9` switch between sources; `"Cancel"`, close button, clicking outside, or `Escape` declines cleanly via `ShellState.cancelScreenShare()`.

---

## 20. `DisplayModeOverlay.qml`

Centered Liquid Glass multi-monitor projection switcher (`w: min(640, parent.width - 48)`, `radius: 24`, `revealEdge: Item.Center`, `elevated: true`) over `Theme.scrimBg`, hosted via `OverlayHost` (`popoverName: "displays"`, `WlrKeyboardFocus.Exclusive`). Triggered by `Super+P` (`qs -c material-glass ipc call shell toggleDisplays`) or the Display pill button in `ControlCenter.qml`.
- **4 Projection Mode Cards:** Built-in Only (`1`), Mirror (`2`), Extend (`3`), and External Only (`4`) with custom dual-screen schematic graphics, `SpringDriver` hover/press animations, active checkmark badges, and automatic dimming/guarding of external modes when only one display is connected.
- **Interactive Arrange Displays Canvas & Centered Presets:** Visible when an external display is connected and Extend is active or focused. Pairs centered quick-preset pills (`Left`, `Right`, `Above`, `Below` via `DisplayService.setExtendSide(...)`) with a proportional draggable monitor canvas featuring magnetic perimeter snapping (zero gaps/overlaps), center/top/bottom/left/right alignment snapping with live accent guide lines, frozen viewport during drag, and instant atomic apply on release via `DisplayService.setPositions(...)`.
- **Connected Displays List:** Shows each output's title, connector badge (`eDP-1`, etc.), live status (`Primary` / `Active` / `Mirroring <src>` / `Off`), resolution & refresh rate, and a per-display fractional scale stepper (`1.0×`–`2.0×`) via `DisplayService.setScale(...)`.
- **Keyboard Shortcuts:** `1`–`4` immediately switch modes; arrow keys / `Tab` move focus across available modes; `Enter`/`Return`/`Space` applies; `Escape` or `Super+P` closes.
