# Wayfire Liquid Glass Shell

macOS + GNOME hybrid desktop environment built on **Wayfire** and **Quickshell (Qt 6)**, featuring real optical **Liquid Glass** shaders (Snell's-law refraction, RGB chromatic dispersion, LCH Fresnel rim, and dual-sided LCH specular glare) ported from [liquid-glass-canvas](https://github.com/lordofthesticks0/liquid-glass-canvas).

## Structure

```text
wayfire-shell/
├── config/
│   ├── wayfire.ini              # Wayfire compositor config (-> ~/.config/wayfire.ini)
│   └── hyprlock.conf            # Lock screen config (-> ~/.config/hypr/hyprlock.conf)
├── quickshell/                  # Quickshell config (-> ~/.config/quickshell/wayfire-shell)
│   ├── shell.qml
│   ├── components/              # GlassCard, LiquidGlassBackdrop, MaterialIcon, PillSlider, CircularGauge
│   ├── modules/                 # TopBar, Dock, DockContextMenu, OverlayHost, Popovers, DesktopWidgets
│   ├── services/                # Theme, ShellState, WayfireService, SystemService, NotifService
│   └── shaders/                 # liquid_glass.frag + compiled liquid_glass.frag.qsb
├── bin/                         # Helper CLIs (-> ~/.local/bin/wf-*)
│   ├── wf-ipc                   # Wayfire UNIX socket IPC client
│   ├── wf-wallpaper             # Wallpaper switcher & persistence (swaybg)
│   ├── wf-screenshot            # Area/full screenshot helper (slurp + grim + wl-copy)
│   └── wf-touchpad-gestures     # 3-finger touchpad swipe-down daemon (libinput -> scale-all)
├── session/                     # GDM Wayland session launcher & desktop entry
│   ├── wayfire-macos-session
│   └── wayfire-macos.desktop
├── scripts/
│   └── build-shaders.sh         # Recompiles liquid_glass.frag via qsb-qt6
└── install.sh                   # Symlinks everything into ~/.config and ~/.local/bin
```

## Setup

```bash
./install.sh
```

After editing `quickshell/shaders/liquid_glass.frag`, rebuild the Qt 6 shader bundle:

```bash
./scripts/build-shaders.sh
```

### Touchpad 3-Finger Swipe Down (All Windows)

`wf-touchpad-gestures` reads touchpad swipe events via `libinput debug-events`. Grant access once and re-login:

```bash
sudo usermod -aG input "$USER"
```

### Runtime State (Not Tracked in Git)

User runtime state is stored separately under `~/.local/state/wayfire-shell/`:
- `pinned-apps.json` — Dock pinned apps & ordering
- `settings.json` — Auto-hide dock & Liquid Glass shader toggles
- `wallpaper` — Active wallpaper path
- `notes.txt` — Desktop scratchpad widget contents
