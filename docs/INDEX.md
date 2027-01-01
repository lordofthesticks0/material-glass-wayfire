# Material Glass — Documentation Index

Complete architectural and API reference for **Material Glass** (Wayfire + Quickshell Qt 6 + custom C++ Wayfire SSD plugin + Liquid Glass GLSL shader). Designed so AI agents can understand, navigate, debug, and plan changes without reading source files.

> **For AI Agents:** See [../AGENTS.md](../AGENTS.md) for lightweight repo guidelines (starting with docs, keeping affected docs updated, and build/Wayland gotchas).

---

## 1. Architecture & IPC Flow

```mermaid
flowchart LR
    GDM["GDM / material-glass.desktop"] --> Session["material-glass-session"]
    Session --> Wayfire["Wayfire Compositor"]
    Wayfire --> Decor["libmaterial-glass-decor.so (C++ SSD)"]
    Wayfire --> Autostart["Wayfire Autostart"]
    Autostart --> WP["wf-wallpaper (swaybg)"]
    Autostart --> Gestures["wf-touchpad-gestures"]
    Autostart --> QS["Quickshell (shell.qml)"]
    Gestures --> IPC["wf-ipc (UNIX socket)"]
    QS <--> IPC
    IPC <--> Wayfire
    JSON["liquid-glass.json / shell.json"] -->|"FileView hot-reload"| QS
    State["~/.local/state/material-glass/"] <--> QS
    State <--> WP
    QS --> Shader["liquid_glass.frag.qsb"]
```

---

## 2. Complete Repository File Map

Every tracked file (plus key ignored/generated artifacts) and the doc covering it:

| File | Doc | Role |
|---|---|---|
| `AGENTS.md` | (self) | AI agent guidelines: docs-first tips, doc sync suggestions, build/Wayland gotchas & commits |
| `README.md` | (self) | High-level overview & quick setup |
| `video/` (`index.html`, `compositions/*`, `STORYLINES.md`, `SPEC.md`, `CAPTURE.md`, `REVIEW.md`) | (self) | Built HyperFrames show-reel project ("One Day in Glass", 192 s @ 60 fps): 7 act compositions, Dynamic Island clock seams, WebGL `liquid_glass.frag` end card, capture guide & review notes |
| `.gitignore` | [architecture-and-lifecycle.md](architecture-and-lifecycle.md#6-gitignore) | Ignored backups, `__pycache__/`, `decor/.deps/`, `*.so`, `message-board/` |
| `install.sh` | [architecture-and-lifecycle.md](architecture-and-lifecycle.md#4-installation-script-installsh) | Builds shader/decor, symlinks configs/scripts |
| `scripts/build-shaders.sh` | [architecture-and-lifecycle.md](architecture-and-lifecycle.md#scriptsbuild-shaderssh) | Compiles `liquid_glass.frag` via `qsb-qt6` |
| `scripts/build-decor.sh` | [architecture-and-lifecycle.md](architecture-and-lifecycle.md#scriptsbuild-decorsh) | Builds & installs `libmaterial-glass-decor.so` |
| `scripts/build-glass.sh` | [wayfire-glass-plugin.md](wayfire-glass-plugin.md#1-build--installation) | Builds & installs `libmg-glass.so` |
| `scripts/build-overview.sh` | [wayfire-overview-plugin.md](wayfire-overview-plugin.md#1-build--installation) | Builds & installs `libmg-overview.so` |
| `scripts/build-animate.sh` | [wayfire-animate-plugin.md](wayfire-animate-plugin.md#1-build--installation) | Builds & installs `libmg-animate.so` |
| `scripts/build-switcher.sh` | [wayfire-switcher-plugin.md](wayfire-switcher-plugin.md#1-build--installation) | Builds & installs `libmg-switcher.so` |
| `scripts/build-qs-shim.sh` | [architecture-and-lifecycle.md](architecture-and-lifecycle.md#scriptsbuild-qs-shimsh) | Builds & installs `libqs-wloutput-fix.so` |
| `shim/qs-wloutput-fix.c` | [architecture-and-lifecycle.md](architecture-and-lifecycle.md#scriptsbuild-qs-shimsh) | `LD_PRELOAD` `wl_proxy_get_listener` shim fixing Qt 6.11.3 + Quickshell `OutputTransformQuery` reload SIGSEGV |
| `session/material-glass.desktop` | [architecture-and-lifecycle.md](architecture-and-lifecycle.md#sessionmaterial-glassdesktop) | GDM Wayland session entry |
| `session/material-glass-session` | [architecture-and-lifecycle.md](architecture-and-lifecycle.md#sessionmaterial-glass-session) | Env vars, D-Bus, keyring, `exec wayfire` |
| `config/wayfire.ini` | [config-and-state.md](config-and-state.md#3-configwayfireini) | Wayfire plugins, rules, autostart, keybinds |
| `config/hyprlock.conf` | [config-and-state.md](config-and-state.md#4-confighyprlockconf) | Lock screen layout & blurred screenshot bg |
| `config/liquid-glass.json.example` | [config-and-state.md](config-and-state.md#1-configliquid-glassjson) | Template/fallback for gitignored local `config/liquid-glass.json` (Dark & Light Liquid Glass shader params) |
| `config/material-glass-session.target` | [architecture-and-lifecycle.md](architecture-and-lifecycle.md#systemd-user-target--portal-config) | User target bound to `graphical-session.target` so `xdg-desktop-portal` activates |
| `config/wayfire-portals.conf` | [architecture-and-lifecycle.md](architecture-and-lifecycle.md#systemd-user-target--portal-config) | `xdg-desktop-portal` backend config (`gtk` default/Settings, `wlr` Screenshot/ScreenCast) |
| `config/xdg-desktop-portal-wlr.conf` | [architecture-and-lifecycle.md](architecture-and-lifecycle.md#systemd-user-target--portal-config) | `xdg-desktop-portal-wlr` screencast chooser config (`dmenu` -> `wf-screencast-picker`) |
| `config/shell.json.example` | [config-and-state.md](config-and-state.md#2-configshelljson) | Template/fallback for gitignored local `config/shell.json` (clock, media, workspace, theme mode & auto-schedule) |
| `bin/wf-ipc` | [cli-tools.md](cli-tools.md#1-binwf-ipc) | Wayfire UNIX socket IPC client |
| `bin/wf-wallpaper` | [cli-tools.md](cli-tools.md#2-binwf-wallpaper) | Wallpaper persistence & smooth `swaybg` swap |
| `bin/wf-screenshot` | [cli-tools.md](cli-tools.md#3-binwf-screenshot) | Area/full screenshot (`slurp` + `grim` + `wl-copy`) |
| `bin/wf-touchpad-gestures` | [cli-tools.md](cli-tools.md#4-binwf-touchpad-gestures) | PTY `libinput` 3-finger swipe-up daemon |
| `bin/wf-theme` | [cli-tools.md](cli-tools.md#5-binwf-theme) | Material 3 dynamic color scheme generator & system applier (`matugen`) |
| `bin/wf-screencast-picker` | [cli-tools.md](cli-tools.md#6-binwf-screencast-picker) | PipeWire / `xdg-desktop-portal-wlr` chooser bridge with `grim` previews & Quickshell IPC |
| `bin/wf-displays` | [cli-tools.md](cli-tools.md#7-binwf-displays) | Multi-monitor Wayfire display manager (`status`, `apply` Extend/Mirror/Built-in/External, `set-scale`) |
| `decor/decoration.cpp` | [wayfire-decor-plugin.md](wayfire-decor-plugin.md#decordecorationcpp-plugin-entry--lifecycle) | Plugin entry, exports, tx/view hooks |
| `decor/deco-subsurface.hpp` | [wayfire-decor-plugin.md](wayfire-decor-plugin.md#decordeco-subsurfacehpp--decordeco-subsurfacecpp-scene-node--decorator) | `glass_decorator_t` header |
| `decor/deco-subsurface.cpp` | [wayfire-decor-plugin.md](wayfire-decor-plugin.md#decordeco-subsurfacehpp--decordeco-subsurfacecpp-scene-node--decorator) | Scene node, damage, textures, input |
| `decor/deco-layout.hpp` | [wayfire-decor-plugin.md](wayfire-decor-plugin.md#decordeco-layouthpp--decordeco-layoutcpp-layout--hit-testing) | Layout & area types header |
| `decor/deco-layout.cpp` | [wayfire-decor-plugin.md](wayfire-decor-plugin.md#decordeco-layouthpp--decordeco-layoutcpp-layout--hit-testing) | Hit-testing, double-click, buttons, resize edges |
| `decor/deco-button.hpp` | [wayfire-decor-plugin.md](wayfire-decor-plugin.md#decordeco-buttonhpp--decordeco-buttoncpp-animated-window-buttons) | `button_t` header |
| `decor/deco-button.cpp` | [wayfire-decor-plugin.md](wayfire-decor-plugin.md#decordeco-buttonhpp--decordeco-buttoncpp-animated-window-buttons) | Animated hover/press window buttons |
| `decor/deco-theme.hpp` | [wayfire-decor-plugin.md](wayfire-decor-plugin.md#decordeco-themehpp--decordeco-themecpp-cairo--pango-rendering) | Theme renderer header & option wrappers |
| `decor/deco-theme.cpp` | [wayfire-decor-plugin.md](wayfire-decor-plugin.md#decordeco-themehpp--decordeco-themecpp-cairo--pango-rendering) | Cairo titlebar, borders, Pango text, 2x buttons |
| `glass/glass.cpp` | [wayfire-glass-plugin.md](wayfire-glass-plugin.md) | Live compositor Liquid Glass plugin (`mg-glass`), UNIX socket server, layer matcher & two-way damage propagation |
| `glass/protocol.hpp` | [wayfire-glass-plugin.md](wayfire-glass-plugin.md) | Shared `card_params_t` descriptor & optical margin helpers |
| `glass/shader.hpp`, `glass/shader.cpp` | [wayfire-glass-plugin.md](wayfire-glass-plugin.md) | Shared GLES 3.00 ES `liquid_glass` shader, cropped Dual-Kawase blur pool & `liquid-glass.json` profile loader (used by `mg-glass`, `mg-switcher`, `mg-overview`) |
| `overview/overview.cpp` | [wayfire-overview-plugin.md](wayfire-overview-plugin.md) | Custom Wayfire workspace overview plugin (`mg-overview`) |
| `overview/spring.hpp` | [wayfire-overview-plugin.md](wayfire-overview-plugin.md) | Analytical damped spring physics for overview animations |
| `overview/shader.hpp`, `overview/shader.cpp` | [wayfire-overview-plugin.md](wayfire-overview-plugin.md) | GLES SDF rounded-window, glass panel & backdrop blur shaders |
| `overview/layout.hpp`, `overview/layout.cpp` | [wayfire-overview-plugin.md](wayfire-overview-plugin.md) | Top workspace strip & per-workspace window spread layout |
| `overview/theme.hpp`, `overview/theme.cpp` | [wayfire-overview-plugin.md](wayfire-overview-plugin.md) | Material 3 `theme.json` reader & Cairo/Pango pills/close icons |
| `animate/animate.cpp` | [wayfire-animate-plugin.md](wayfire-animate-plugin.md) | Custom Wayfire spring animation plugin (`mg-animate`: open/close/minimize, Show Desktop sweep, maximize/snap morph) |
| `animate/spring.hpp` | [wayfire-animate-plugin.md](wayfire-animate-plugin.md) | Analytical damped spring physics & presets for `mg-animate` |
| `switcher/switcher.cpp` | [wayfire-switcher-plugin.md](wayfire-switcher-plugin.md) | Custom Wayfire Material Glass Alt+Tab overlay plugin (`mg-switcher`) |
| `switcher/spring.hpp` | [wayfire-switcher-plugin.md](wayfire-switcher-plugin.md) | Analytical damped spring physics & rapid-Tab presets for `mg-switcher` |
| `switcher/shader.hpp`, `switcher/shader.cpp` | [wayfire-switcher-plugin.md](wayfire-switcher-plugin.md) | GLES frosted floating panel blur, SDF rounded window cards & selection highlight shaders |
| `switcher/theme.hpp`, `switcher/theme.cpp` | [wayfire-switcher-plugin.md](wayfire-switcher-plugin.md) | Material 3 `theme.json` reader & Cairo/Pango title pills/captions for `mg-switcher` |
| `quickshell/shell.qml` | [architecture-and-lifecycle.md](architecture-and-lifecycle.md#3-quickshell-root-quickshellshellqml) | `ShellRoot`, per-monitor mounting, `IpcHandler` |
| `quickshell/shaders/liquid_glass.frag` | [liquid-glass-pipeline.md](liquid-glass-pipeline.md) | GLSL 440 Liquid Glass fragment shader |
| `quickshell/shaders/liquid_glass.frag.qsb` | [liquid-glass-pipeline.md](liquid-glass-pipeline.md) | Compiled Qt 6 shader bundle (tracked) |
| `quickshell/services/qmldir` | [quickshell-services.md](quickshell-services.md#qmldir-registration) | Singleton registration |
| `quickshell/services/Theme.qml` | [quickshell-services.md](quickshell-services.md#1-theme-quickshellservicesthemeqml) | Material 3 dynamic colors (`wf-theme`/`matugen`), typography, radii |
| `quickshell/services/ShellState.qml` | [quickshell-services.md](quickshell-services.md#2-shellstate-quickshellservicesshellstateqml) | UI state, popovers, OSD, pinned apps, wobbly |
| `quickshell/services/GlassConfig.qml` | [quickshell-services.md](quickshell-services.md#3-glassconfig-quickshellservicesglassconfigqml) | Live `liquid-glass.json` store (`bilalgursen/liquid-glass` optics & motion) |
| `quickshell/services/GlassBridge.qml` | [wayfire-glass-plugin.md](wayfire-glass-plugin.md#5-socket-protocol--diagnostics) | Persistent UNIX socket client to `$XDG_RUNTIME_DIR/mg-glass.sock`, card registry & fallback flag |
| `quickshell/services/GlassPhysics.qml` | [quickshell-services.md](quickshell-services.md#3b-glassphysics-quickshellservicesglassphysicsqml) | Analytical damped spring oscillator & rubber-band gel pull presets |
| `quickshell/services/ShellConfig.qml` | [quickshell-services.md](quickshell-services.md#4-shellconfig-quickshellservicesshellconfigqml) | Live `shell.json` store |
| `quickshell/services/WayfireService.qml` | [quickshell-services.md](quickshell-services.md#5-wayfireservice-quickshellserviceswayfireserviceqml) | `wf-ipc` bridge & dynamic workspaces |
| `quickshell/services/SystemService.qml` | [quickshell-services.md](quickshell-services.md#6-systemservice-quickshellservicessystemserviceqml) | Audio, brightness, battery, Wi-Fi, BT, MPRIS, telemetry, weather, Antigravity quota |
| `quickshell/services/NotifService.qml` | [quickshell-services.md](quickshell-services.md#7-notifservice-quickshellservicesnotifserviceqml) | D-Bus `NotificationServer`, history & toasts |
| `quickshell/services/AntigravityService.qml` | [quickshell-services.md](quickshell-services.md#8-antigravityservice-quickshellservicesantigravityserviceqml) | Zero-polling Antigravity state-bridge watcher, agent ranking, activity formatting & transition signals |
| `quickshell/services/IslandService.qml` | [quickshell-services.md](quickshell-services.md#9-islandservice-quickshellservicesislandserviceqml) | Dynamic Island compact/expanded coordination, clash-safe peek banner priority queue & 48-bar CAVA spectrum |
| `quickshell/services/LockState.qml` | [architecture-and-lifecycle.md](architecture-and-lifecycle.md#3-quickshell-root-quickshellshellqml) | Native session lock state, PAM authentication & lock-scoped Antigravity completion persistence |
| `quickshell/services/DisplayService.qml` | [quickshell-services.md](quickshell-services.md#10-displayservice-quickshellservicesdisplayserviceqml) | Live multi-monitor state (`wf-displays`), projection modes, extend placement & per-display scaling |
| `quickshell/components/qmldir` | [quickshell-components.md](quickshell-components.md#qmldir-registration) | Component registration |
| `quickshell/components/GlassCard.qml` | [quickshell-components.md](quickshell-components.md#1-glasscard-quickshellcomponentsglasscardqml) | Shader + shadow + fallback glass container |
| `quickshell/components/LiquidGlassBackdrop.qml` | [quickshell-components.md](quickshell-components.md#2-liquidglassbackdrop-quickshellcomponentsliquidglassbackdropqml) | Wallpaper / `ScreencopyView` + `MultiEffect` blur |
| `quickshell/components/MaterialIcon.qml` | [quickshell-components.md](quickshell-components.md#3-materialicon-quickshellcomponentsmaterialiconqml) | `Material Symbols Rounded` glyph wrapper |
| `quickshell/components/PillSlider.qml` | [quickshell-components.md](quickshell-components.md#4-pillslider-quickshellcomponentspillsliderqml) | Capsule drag/wheel slider |
| `quickshell/components/CircularGauge.qml` | [quickshell-components.md](quickshell-components.md#5-circulargauge-quickshellcomponentscirculargaugeqml) | Animated GPU `QtQuick.Shapes` ring gauge |
| `quickshell/components/FedoraLogo.qml` | [quickshell-components.md](quickshell-components.md#6-fedoralogo-quickshellcomponentsfedoralogoqml) | Adaptive Material 3 vector Fedora logomark (`QtQuick.Shapes`) |
| `quickshell/components/AntigravityLogo.qml` | [quickshell-components.md](quickshell-components.md#6b-antigravitylogo-quickshellcomponentsantigravitylogoqml) | Adaptive Material 3 vector Antigravity symbol (`QtQuick.Shapes`) |
| `quickshell/components/MarqueeText.qml` | [quickshell-components.md](quickshell-components.md#7-marqueetext-quickshellcomponentsmarqueetextqml) | Single-line marquee text with `maxChars` threshold & `MultiEffect` edge fades |
| `quickshell/components/SpringDriver.qml` | [quickshell-components.md](quickshell-components.md#8-springdriver-quickshellcomponentsspringdriverqml) | Zero-idle-CPU analytical spring driver for bouncy pills, tiles, icons & sliders |
| `quickshell/components/IslandOrb.qml` | [quickshell-components.md](quickshell-components.md#9-dynamic-island-components) | Static system-themed Antigravity symbol indicator for agent states |
| `quickshell/components/IslandFauxVisualizer.qml` | [quickshell-components.md](quickshell-components.md#9-dynamic-island-components) | Compact 4-bar tap-to-pause faux audio visualizer (`20x20`) |
| `quickshell/components/IslandProgressBar.qml` | [quickshell-components.md](quickshell-components.md#9-dynamic-island-components) | Spring-eased M3 progress bar with step glint & indeterminate mode |
| `quickshell/components/IslandCircularProgress.qml` | [quickshell-components.md](quickshell-components.md#9-dynamic-island-components) | Compact `18x18` circular M3 progress ring & morphing breathing working dot |
| `quickshell/components/IslandAudioProgress.qml` | [quickshell-components.md](quickshell-components.md#9-dynamic-island-components) | Expanded 48-bar real CAVA visualizer + interactive scrubbable progress bar |
| `quickshell/components/MediaArtImage.qml` | [quickshell-components.md](quickshell-components.md#10-mediaartimage-quickshellcomponentsmediaartimageqml) | Resilient album art image with `Image.Ready` fallback icon & transient error retry |
| `quickshell/components/CircularAudioVisualizer.qml` | [quickshell-components.md](quickshell-components.md) | 48-bar circular Material 3 CAVA audio visualizer wrapping album art with progress ring & bass halo |
| `quickshell/modules/WallpaperLayer.qml` | [quickshell-modules.md](quickshell-modules.md#15-wallpaperlayerqml) | Bottom-most `WlrLayer.Background` dual-slot crossfading wallpaper window |
| `quickshell/modules/TopBar.qml` | [quickshell-modules.md](quickshell-modules.md#1-topbarqml) | Transparent `34px` top bar with unified left/right Liquid Glass pills & center Dynamic Island |
| `quickshell/modules/DynamicIslandBar.qml` | [quickshell-modules.md](quickshell-modules.md#18-dynamicislandbarqml--dynamicislandexpandedqml) | Compact Apple-style Dynamic Island pill (clock, media, Antigravity agents & peek banners) |
| `quickshell/modules/DynamicIslandExpanded.qml` | [quickshell-modules.md](quickshell-modules.md#18-dynamicislandbarqml--dynamicislandexpandedqml) | Morphing expanded Dynamic Island overlay (Media visualizer/controls + Antigravity Mission Control) |
| `quickshell/modules/Dock.qml` | [quickshell-modules.md](quickshell-modules.md#2-dockqml) | Floating auto-hide Liquid Glass dock |
| `quickshell/modules/OverlayHost.qml` | [quickshell-modules.md](quickshell-modules.md#3-overlayhostqml) | Always-mapped overlay host + shared `ScreencopyView` |
| `quickshell/modules/SystemMenuPopover.qml` | [quickshell-modules.md](quickshell-modules.md#4-systemmenupopoverqml) | About card & shell actions |
| `quickshell/modules/ControlCenter.qml` | [quickshell-modules.md](quickshell-modules.md#5-controlcenterqml) | Account card (hover log out), quick toggles, sliders, mini media player, power row |
| `quickshell/modules/CalendarNotifPopover.qml` | [quickshell-modules.md](quickshell-modules.md#6-calendarnotifpopoverqml) | Interactive monthly calendar popover |
| `quickshell/modules/NotificationsPopover.qml` | [quickshell-modules.md](quickshell-modules.md#14-notificationspopoverqml) | Standalone Notification Center & DND popover (below desktop bell button) |
| `quickshell/modules/SpotlightOverlay.qml` | [quickshell-modules.md](quickshell-modules.md#7-spotlightoverlayqml) | Fuzzy app launcher + inline calculator |
| `quickshell/modules/ClipboardPopover.qml` | [quickshell-modules.md](quickshell-modules.md#16-clipboardpopoverqml) | Searchable `cliphist` clipboard history popup with image previews |
| `quickshell/modules/PowerCountdownOverlay.qml` | [quickshell-modules.md](quickshell-modules.md#17-powercountdownoverlayqml) | 5-second Shutdown / Restart countdown confirmation overlay |
| `quickshell/modules/ScreenSharePicker.qml` | [quickshell-modules.md](quickshell-modules.md#19-screensharepickerqml) | Themed Liquid Glass PipeWire screen-share picker overlay with live display thumbnails |
| `quickshell/modules/DisplayModeOverlay.qml` | [quickshell-modules.md](quickshell-modules.md#20-displaymodeoverlayqml) | `Super+P` Liquid Glass Display Mode switcher (Built-in Only, Mirror, Extend, External Only, placement & per-display scale) |
| `quickshell/modules/DockContextMenu.qml` | [quickshell-modules.md](quickshell-modules.md#8-dockcontextmenuqml) | Pinned/unpinned/dock settings context menu |
| `quickshell/modules/DesktopWidgets.qml` | [quickshell-modules.md](quickshell-modules.md#9-desktopwidgetsqml) | Bottom-layer centered hero day & date card, bell & gear icon buttons, compact telemetry/quota rings, media |
| `quickshell/modules/NotificationToasts.qml` | [quickshell-modules.md](quickshell-modules.md#10-notificationtoastsqml) | Stacked notification toast cards |
| `quickshell/modules/OsdOverlay.qml` | [quickshell-modules.md](quickshell-modules.md#11-osdoverlayqml) | Volume, brightness, keyboard backlight & microphone HUD pill |
| `quickshell/modules/WeatherPopover.qml` | [quickshell-modules.md](quickshell-modules.md#12-weatherpopoverqml) | Detailed weather, sun times & 3-day forecast popover |
| `quickshell/modules/SettingsPopover.qml` | [quickshell-modules.md](quickshell-modules.md#13-settingspopoverqml) | Live GUI editor for `shell.json`, `liquid-glass.json`, `wayfire.ini`, `hyprlock.conf` & wallpapers |
| `quickshell/modules/LockScreen.qml` | [architecture-and-lifecycle.md](architecture-and-lifecycle.md#3-quickshell-root-quickshellshellqml) | Native Wayland `WlSessionLock` Material Glass lock screen with circular M3 music visualizer & persistent lock-scoped Antigravity status |

**Generated / Ignored Artifacts (not in git):**
- `decor/.deps/` — auto-fetched Fedora dev RPM headers (`wayfire-devel`, `wf-config-devel`, `wlroots0.19-devel`, `glm-devel`)
- `decor/build/`, `decor/*.so` — local build outputs
- `~/.local/share/wayfire/plugins/libmaterial-glass-decor.so` — installed Wayfire SSD plugin
- `~/.local/share/wayfire/plugins/libmg-glass.so` — installed Wayfire live Liquid Glass plugin
- `~/.local/share/wayfire/plugins/libmg-overview.so` — installed Wayfire workspace overview plugin
- `~/.local/share/wayfire/plugins/libmg-animate.so` — installed Wayfire spring animation plugin
- `~/.local/share/wayfire/plugins/libmg-switcher.so` — installed Wayfire Alt+Tab overlay plugin
- `~/.local/share/material-glass/libqs-wloutput-fix.so` — installed Quickshell `wl_output` reload-crash fix shim
- `bin/__pycache__/` — Python bytecode cache

---

## 3. "Where to Look" Task Routing

| Task | Read First |
|---|---|
| Tune Liquid Glass refraction, blur, glare, tint, dark edge, shadow | [config-and-state.md](config-and-state.md#1-configliquid-glassjson), [liquid-glass-pipeline.md](liquid-glass-pipeline.md) |
| Add/rename a shader uniform | [liquid-glass-pipeline.md](liquid-glass-pipeline.md#5-synchronization-checklist-adding--renaming-a-uniform) |
| Change top bar clock format, media animation, or workspace min/max | [config-and-state.md](config-and-state.md#2-configshelljson) |
| Add/modify a keybind or Wayfire plugin setting | [config-and-state.md](config-and-state.md#3-configwayfireini) |
| Add a Quickshell IPC method (`qs -c material-glass ipc call shell ...`) | [architecture-and-lifecycle.md](architecture-and-lifecycle.md#quickshell-ipchandler-target-shell) |
| Debug Wayfire socket / dynamic workspaces / `wf-ipc` | [cli-tools.md](cli-tools.md#1-binwf-ipc), [quickshell-services.md](quickshell-services.md#5-wayfireservice-quickshellserviceswayfireserviceqml) |
| Debug 3-finger swipe up overview gesture | [cli-tools.md](cli-tools.md#4-binwf-touchpad-gestures), [wayfire-overview-plugin.md](wayfire-overview-plugin.md) |
| Change default pinned apps or persisted shell preferences | [quickshell-services.md](quickshell-services.md#2-shellstate-quickshellservicesshellstateqml), [config-and-state.md](config-and-state.md#5-runtime-state-localstatematerial-glass) |
| Change wallpaper loading, `swaybg` swap, or Material 3 dynamic theming (album art / wallpaper) | [cli-tools.md](cli-tools.md#2-binwf-wallpaper), [cli-tools.md](cli-tools.md#5-binwf-theme), [quickshell-services.md](quickshell-services.md#1-theme-quickshellservicesthemeqml) |
| Debug misaligned refraction UV on dock/widgets/popovers | [quickshell-components.md](quickshell-components.md#1-glasscard-quickshellcomponentsglasscardqml) |
| Debug popover reveal timing, focus, or Qt 6.11.3 Wayland crash | [quickshell-modules.md](quickshell-modules.md#3-overlayhostqml) |
| Change audio, brightness, battery, Wi-Fi, BT, MPRIS, telemetry, weather, or Antigravity quota | [quickshell-services.md](quickshell-services.md#6-systemservice-quickshellservicessystemserviceqml) |
| Change notification limits, DND override, or toast timeouts | [quickshell-services.md](quickshell-services.md#7-notifservice-quickshellservicesnotifserviceqml) |
| Modify window titlebar height, rounded corners, buttons, or borders | [wayfire-decor-plugin.md](wayfire-decor-plugin.md) |
| Tune window open/close, minimize, Show Desktop (`Super+D`), maximize, or snap animations | [wayfire-animate-plugin.md](wayfire-animate-plugin.md) |
| Tune Alt+Tab overlay delay, selection physics, or card layout | [wayfire-switcher-plugin.md](wayfire-switcher-plugin.md) |
| Change lock screen appearance | [config-and-state.md](config-and-state.md#4-confighyprlockconf) |
| Change screenshot tool behavior | [cli-tools.md](cli-tools.md#3-binwf-screenshot) |
| Set up a fresh machine / check symlinks & packages | [architecture-and-lifecycle.md](architecture-and-lifecycle.md) |
| Add a new reusable UI widget | [quickshell-components.md](quickshell-components.md) |
| Add a new popover overlay | [quickshell-modules.md](quickshell-modules.md#3-overlayhostqml), [quickshell-services.md](quickshell-services.md#2-shellstate-quickshellservicesshellstateqml) |

---

## 4. Symlink & Runtime State Quick Reference

**Symlinks created by `./install.sh`:**
- `config/wayfire.ini` -> `~/.config/wayfire.ini`
- `config/hyprlock.conf` -> `~/.config/hypr/hyprlock.conf`
- `config/liquid-glass.json` (gitignored; seeded from `config/liquid-glass.json.example`) -> `~/.config/material-glass/liquid-glass.json` (plus `.json.example` fallback link)
- `config/shell.json` (gitignored; seeded from `config/shell.json.example`) -> `~/.config/material-glass/shell.json` (plus `.json.example` fallback link)
- `config/material-glass-session.target` -> `~/.config/systemd/user/material-glass-session.target`
- `config/wayfire-portals.conf` -> `~/.config/xdg-desktop-portal/wayfire-portals.conf`
- `config/xdg-desktop-portal-wlr.conf` -> `~/.config/xdg-desktop-portal-wlr/config`
- `quickshell/` -> `~/.config/quickshell/material-glass`
- `bin/wf-{ipc,screenshot,wallpaper,touchpad-gestures,theme,screencast-picker,displays}` -> `~/.local/bin/wf-*`

**Manual system installs:**
- `session/material-glass-session` -> `/usr/local/bin/material-glass-session` (`0755`)
- `session/material-glass.desktop` -> `/usr/share/wayland-sessions/material-glass.desktop` (`0644`)

**Runtime state (`~/.local/state/material-glass/`):**
- `pinned-apps.json`, `settings.json`, `displays.json`, `wallpaper`, `wallpaper-dark`, `wallpaper-light`, `theme.json` (details in [config-and-state.md §5](config-and-state.md#5-runtime-state-localstatematerial-glass)).

---

## 5. Cross-File Coupling Matrix

| When you change… | You must also update… |
|---|---|
| `quickshell/shaders/liquid_glass.frag` uniforms | Rebuild `.qsb` (`./scripts/build-shaders.sh`), `GlassCard.qml`, `GlassConfig.qml`, `config/liquid-glass.json` |
| `config/liquid-glass.json` keys | `GlassConfig.qml`, `GlassCard.qml`, `liquid_glass.frag` (if shader-facing) |
| `config/shell.json` keys | `ShellConfig.qml`, consuming module (`TopBar.qml` / `WayfireService.qml` / `Theme.qml`) |
| `IpcHandler` methods in `quickshell/shell.qml` | `config/wayfire.ini` `[command]` bindings |
| `config/wayfire.ini` `[decoration]` options | `decor/deco-theme.hpp` / `decor/deco-layout.hpp` / `decor/decoration.cpp` |
| Any file in `decor/` | Rebuild via `./scripts/build-decor.sh` |
| Any file in `glass/` | Rebuild via `./scripts/build-glass.sh` (plus `build-switcher.sh` & `build-overview.sh` when `glass/shader.*` or `glass/protocol.hpp` change) |
| Any file in `overview/` | Rebuild via `./scripts/build-overview.sh` |
| Any file in `animate/` | Rebuild via `./scripts/build-animate.sh` |
| Any file in `switcher/` | Rebuild via `./scripts/build-switcher.sh` |
| `shim/qs-wloutput-fix.c` | Rebuild via `./scripts/build-qs-shim.sh` |
| New script in `bin/` or file in `config/` | `install.sh` symlink loop/calls |
| New file in `quickshell/services/` or `quickshell/components/` | Respective `qmldir` |
| New popover module in `quickshell/modules/` | `OverlayHost.qml`, `ShellState.activePopover` docs, `shell.qml` IPC if keybound |
| `~/.local/state/material-glass/*` schema | `ShellState.qml` (and `bin/wf-wallpaper` for `wallpaper`) |
| Any source/config/script/shader | Affected `docs/*.md` + `docs/INDEX.md` (see [../AGENTS.md](../AGENTS.md)) |
