# Quickshell Modules (`quickshell/modules/`)

Complete specification of all 11 UI modules: 4 per-monitor `PanelWindow` roots mounted by `shell.qml`, plus 7 overlay views hosted inside `OverlayHost`.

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
| `DesktopWidgets.qml` | `PanelWindow` | `Bottom` | `material-glass-widget` | Full screen (margins: `t=50, b=24, l=20, r=20`) | `Ignore` | `None` | `leftCol` + `rightCol` only (0x0 when hidden) | `widget` (`widgetSurface: true`), static wallpaper | `Super+W`, bar icon, Control Center, System Menu |
| `OverlayHost.qml` | `PanelWindow` | `Overlay` | `material-glass-popover` | Full screen | `Ignore` | `Exclusive` (`spotlight`), `OnDemand` (other modal), `None` | Full (modal), `358px` right strip (toasts only), else `0x0` | Shared live `ScreencopyView` | Always mapped (`visible: true`) |
| `SystemMenuPopover.qml` | Inside `OverlayHost` | (Overlay) | — | Top-left (`t=44, l=12`), `w=274` | — | (via host) | (via host) | `popover` (`elevated: true`) | Bar logo / `toggleSystemMenu` |
| `ControlCenter.qml` | Inside `OverlayHost` | (Overlay) | — | Top-right (`t=44, r=12`), `w=348` | — | (via host) | (via host) | `popover` (`elevated: true`) | Bar status pill / `Super+C` |
| `CalendarNotifPopover.qml` | Inside `OverlayHost` | (Overlay) | — | Top-center (`t=44`), `632x396` | — | (via host) | (via host) | `popover` (`elevated: true`) | Bar clock / `Super+N` |
| `SpotlightOverlay.qml` | Inside `OverlayHost` | (Overlay) | — | Top-center (`t=14% height`), `w=580` | — | `Exclusive` (via host) | (via host) | `popover` (`elevated: true`) + `0.30` dim scrim | `Super+Space`, `Alt+Space`, tap `Super`, bar icon, dock icon |
| `DockContextMenu.qml` | Inside `OverlayHost` | (Overlay) | — | Bottom clamped above dock (`y=h-height-76`), `w=242` | — | (via host) | (via host) | `popover` (`elevated: true`) | Right-click dock item/bg |
| `NotificationToasts.qml` | Inside `OverlayHost` | (Overlay) | — | Top-right (`t=46, r=14`), `w=344` | — | (via host) | `hitRegionItem` (`358px` strip) | `popover` (`elevated: true`) | `NotifService.toasts` |
| `OsdOverlay.qml` | Inside `OverlayHost` | (Overlay) | — | Bottom-center (`b=92`), `256x54` | — | (via host) | (pass-through) | `popover` (`elevated: true`) | Volume/brightness keys & wheel |

---

## 1. `TopBar.qml`

Full-width `34px` top bar (`Theme.barHeight`). Uses static wallpaper backdrop (`useScreencopy: false`) and `barMode: true` with a `1px` bottom `Theme.glassBorder` hairline.

- **Left Cluster (`spacing: 8`, `leftMargin: 10`):**
  1. **System Menu button (`32x24` pill):** Adaptive vector `FedoraLogo` (`size: 17`, badge tracks `Theme.accent`, inner `"f"` stays white). Click toggles `"system"` popover.
  2. **Workspaces pill (`24px` tall):** Repeats `WayfireService.workspaces`. Active dot `22x7` (`Theme.accent`), occupied `9x7`, empty `7x7`. Left-click dot switches workspace; right-click pill calls `WayfireService.toggleExpo()`; wheel steps workspace `±1`.
  3. **Live Media pill (`visible: SystemService.hasActiveMedia`, max text budget `340px`):**
     - Smart single-side elision (`minTitle: 110`, `minArtist: 90`): keeps the shorter of title/artist intact and only elides the longer one; falls back to `56%/44%` split if both exceed budget.
     - `playBlend` (`650ms InOutCubic`) crossfades between `music_note` icon (or static `graphic_eq` when `!ShellConfig.mediaAnimate`) and a 4-bar `FrameAnimation` dual-sine equalizer (`eqState.phase`).
     - Left-click toggles play/pause; right-click skips to next track.
- **Center Cluster:**
  - **Clock pill (`24px` tall):** Optional date (`ShellConfig.clockShowDate` + `clockDateFormat`), tabular-num time (`"tnum": 1`) styled by `ShellConfig.effectiveTimeFormat`, `clockFontFamily`, `clockFontSize`, `clockLetterSpacing`. Shows purple `do_not_disturb_on` icon when `ShellState.dnd`, else `6px` accent dot when `NotifService.unreadCount > 0`. Click toggles `"calendar"`.
- **Right Cluster (`spacing: 6`, `rightMargin: 10`):**
  1. **System Tray (`SystemTray.items`):** `24x24` buttons (`15x15` `IconImage`). Left-click activates (or opens menu if `onlyMenu`); right-click displays menu at `(trayBtn.x, bar.height)`; middle-click calls `secondaryActivate()`.
  2. **Widgets Toggle (`26x24`):** `widgets` icon, toggles `ShellState.widgetsVisible`.
  3. **Spotlight Trigger (`26x24`):** `search` icon, toggles `"spotlight"`.
  4. **Control Center Status Pill (`24px` tall):** Shows Wi-Fi/Ethernet icon, Bluetooth icon (accent when connected), Volume icon, and Battery icon + percent (if `hasBattery`; green charging, red `<= 18%`). Click toggles `"control"`; wheel adjusts volume `±5%` and shows OSD.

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
- **Hosts:** `SystemMenuPopover`, `ControlCenter`, `CalendarNotifPopover`, `SpotlightOverlay`, `DockContextMenu`, `NotificationToasts`, `OsdOverlay`.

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

Top-center popover (`632x396`, `t: Theme.barHeight + 10`, `transformOrigin: Top`).
- **Left Pane — Notification Center:**
  - Header with DND toggle pill and Clear button (`NotifService.clearAll()`).
  - Empty state icon (`notifications_off` / `notifications_none`).
  - Scrollable `ListView` over `NotifService.history`: app name, timestamp, per-item close (`NotifService.dismiss(id)`), summary (max 2 lines), body (max 3 lines).
- **Right Pane (`274px`) — Interactive Calendar:**
  - Today header (`dddd`, `MMMM d, yyyy`).
  - Month navigation (`chevron_left` / `chevron_right` adjust `monthOffset`; clicking month title resets `monthOffset = 0`).
  - Monday-start 42-cell grid (`6x7`), highlights today with `Theme.accent` circle and dims out-of-month days (`opacity: 0.45`).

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
  1. **Hero Clock (`h: 142`):** Greeting + `userName`, uptime pill, `48px` bold `HH:mm` + `16px` mono `ss`, full date.
  2. **Weather (`h: 112`):** `SystemService.weatherIcon`, temp, city, desc, feels/humidity. Click calls `SystemService.refreshWeather()`.
  3. **Antigravity Quota (`h: 184`):** Gemini-only quota indicator powered by `SystemService` (`agy usage --json`). Header has `auto_awesome` icon, `"Antigravity Quota"` title, and a clickable status/refresh pill (spinning `refresh` icon + `"Sync"` / `"Retry"` / `agyQuotaUpdated` timestamp); clicking anywhere on the card also calls `SystemService.refreshAgyQuota()`. Left side renders a single `124x124` 2D `Canvas` with **concentric rings** (`520ms OutCubic` sweep, `<= 20%` `Theme.red`, `<= 50%` `Theme.amber`): outer **Weekly** ring (`9.5px` stroke, `Theme.accent` healthy) with a radial white pace strip (`2px` white over `3.6px` dark backing, spanning `outerR ± (outerStroke/2 + 1)`) positioned at `SystemService.geminiWeeklyPace` (remaining time / 7 days), enclosing an inner **5-Hour** ring (`7.5px` stroke, `5px` radial gap, `Theme.cyan` healthy), with the Weekly percent + `"GEMINI"` centered inside. Right side shows a stacked color-coded legend for **Weekly** and **5 Hour** with exact percentages and live `schedule` + `SystemService.formatQuotaReset(...)` countdowns. Shows a recessed loading/offline fallback card while `!SystemService.agyQuotaLoaded`.
- **Right Column (`w: 306`, `spacing: 14`):**
  4. **System Telemetry (`h: 148`):** CPU temp badge (turns red `>= 80°C`) + 4 `CircularGauge` rings (`CPU`, `RAM`, `DISK`, `BAT`/`CHG`).
  5. **Now Playing (`h: 132`):** `84x84` `ClippingRectangle` album art (or `album` icon) on the left; right column (`spacing: 10`) has a top `RowLayout` pairing single-line `MarqueeText` track title (`14px` bold, `maxChars: 12`) + artist (`12px`, `maxChars: 15`, both gated by `active: ShellState.widgetsVisible` and scrolling smoothly with soft edge fades when exceeding their character limit or width) on the left with a fixed-width right-aligned `67x58` real-time 10-bar `cava` spectrum visualizer (`SystemService.audioSpectrum`, `4px` bars, `3px` gap, `4..58px` height with `55ms OutQuad` smoothing, `Theme.accent` when active/playing else `Theme.glassBorderStrong`), above a full-width `30px` tall `RowLayout` of capsule prev / play-pause (`74px` preferred vs `46px` prev/next) / next buttons spanning the entire remaining widget width beside the album art.
  6. **Wallpapers & Spaces (`h: 158`):** Shows `"Space X/W"`, horizontal scrollable thumbnail strip (`82x56`) over `ShellState.wallpapers` (click calls `ShellState.setWallpaper`), and 3 action chips: Overview (`expo`), Spread (`scale`), Shot (`wf-screenshot area`).

---

## 10. `NotificationToasts.qml`

Stacked toast cards (`w: 344`, `t: Theme.barHeight + 12`, `r: 14`, `spacing: 10`) over `NotifService.toasts`. Exposes `readonly property alias hitRegionItem: toastCol` for `OverlayHost`'s input mask.
- Click anywhere on a toast card calls `NotifService.removeToast(id)` (leaves it in `history`).
- Displays `36x36` icon badge (`appIcon` or `notifications`), `appName`, `time`, `summary` (max 2 lines), `body` (max 3 lines).

---

## 11. `OsdOverlay.qml`

Centered bottom pill (`256x54`, `bottomMargin: 92`, `radius: Theme.radiusPill`), visible when `ShellState.osdVisible`. Displays `ShellState.osdIcon`, animated `8px` progress bar (`100ms OutCubic`), and `"Mute"` or `Math.round(osdValue * 100) + "%"`.
