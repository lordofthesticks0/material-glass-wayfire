> WARNING: Basically every other line is **FULLY AI GENERATED**. There is multiple my system specific tweaks and perhaps more insane custom workarounds that I did not bother to check. Please don't actually run the install script unless you know what you are doing, this is just meant as a fun little project.

# Material Glass

A **Wayfire + Quickshell (Qt 6)** desktop theme featuring adaptive **dark & light Material 3 modes** (with per-mode smooth crossfading wallpapers, scheduled time-of-day auto-switching, and live GTK/libadwaita/portal sync), real optical **Liquid Glass** shaders (Apple G2 continuous-curvature corners, Snell's-law refraction, RGB chromatic dispersion, LCH Fresnel rim, dual-sided LCH specular glare, and directional dark-edge rim) ported from [liquid-glass-studio](https://github.com/iyinchao/liquid-glass-studio), paired with a custom C++ Wayfire server-side window decoration plugin.

> **Documentation:** See [`docs/INDEX.md`](docs/INDEX.md) for the complete architecture, API, config, shader, CLI, and C++ plugin reference.
> **AI Agents:** See [`AGENTS.md`](AGENTS.md) for repo guidelines, build commands, and gotchas.

## Structure

```text
material-glass/
├── AGENTS.md                    # AI agent guidelines & repo gotchas
├── docs/                        # Exhaustive repository documentation (start at INDEX.md)
├── config/
│   ├── wayfire.ini              # Wayfire compositor config (-> ~/.config/wayfire.ini)
│   ├── hyprlock.conf            # Lock screen config (-> ~/.config/hypr/hyprlock.conf)
│   ├── liquid-glass.json.example # Template for live-reloading Liquid Glass shader params (copied/fallback -> liquid-glass.json)
│   ├── shell.json.example        # Template for clock, media, workspace & theme schedule config (copied/fallback -> shell.json)
│   ├── material-glass-session.target # User target bound to graphical-session.target for portals (-> ~/.config/systemd/user/)
│   └── wayfire-portals.conf     # xdg-desktop-portal backend config (-> ~/.config/xdg-desktop-portal/)
├── decor/                       # Custom C++17 Wayfire SSD plugin (-> ~/.local/share/wayfire/plugins/)
├── overview/                    # Custom C++17 Wayfire Overview plugin (`mg-overview`)
├── animate/                     # Custom C++17 Wayfire spring animation plugin (`mg-animate`)
├── switcher/                    # Custom C++17 Wayfire Material Glass Alt+Tab overlay plugin (`mg-switcher`)
├── quickshell/                  # Quickshell config (-> ~/.config/quickshell/material-glass)
│   ├── shell.qml
│   ├── components/              # GlassCard, LiquidGlassBackdrop, MaterialIcon, PillSlider, CircularGauge, FedoraLogo, MarqueeText
│   ├── modules/                 # WallpaperLayer, TopBar, Dock, OverlayHost, Popovers, DesktopWidgets, Toasts, OSD
│   ├── services/                # Theme, ShellState, GlassConfig, ShellConfig, WayfireService, SystemService, NotifService
│   └── shaders/                 # liquid_glass.frag + compiled liquid_glass.frag.qsb
├── bin/                         # Helper CLIs (-> ~/.local/bin/wf-*)
│   ├── wf-ipc                   # Wayfire UNIX socket IPC client
│   ├── wf-wallpaper             # Per-mode wallpaper persistence & smooth IPC/swaybg switcher
│   ├── wf-screenshot            # Area/full screenshot helper (slurp + grim + wl-copy)
│   ├── wf-touchpad-gestures     # 3-finger touchpad swipe-up daemon for Overview (libinput -> mg-overview/toggle)
│   └── wf-theme                 # Material 3 dynamic color scheme engine (matugen -> Quickshell, GTK, GNOME, Wayfire)
├── session/                     # GDM Wayland session launcher & desktop entry
│   ├── material-glass-session
│   └── material-glass.desktop
├── scripts/
│   ├── build-shaders.sh         # Recompiles liquid_glass.frag via qsb-qt6
│   ├── build-decor.sh           # Builds & installs libmaterial-glass-decor.so
│   ├── build-overview.sh        # Builds & installs libmg-overview.so
│   └── build-animate.sh         # Builds & installs libmg-animate.so
└── install.sh                   # Builds shader/decor & symlinks everything into ~/.config and ~/.local/bin
```

## Setup

```bash
./install.sh
```

### Rebuilding Components

After editing `quickshell/shaders/liquid_glass.frag`:

```bash
./scripts/build-shaders.sh
```

After editing C++ sources in `decor/`, `overview/`, or `animate/`:

```bash
./scripts/build-decor.sh
./scripts/build-overview.sh
./scripts/build-animate.sh
```

### Touchpad 3-Finger Swipe Up (Overview)

`wf-touchpad-gestures` reads touchpad swipe events via `libinput debug-events`. Grant access once and re-login:

```bash
sudo usermod -aG input "$USER"
```

### Runtime State (Not Tracked in Git)

User runtime state is stored separately under `~/.local/state/material-glass/`:
- `pinned-apps.json` — Dock pinned apps & ordering
- `settings.json` — Auto-hide dock & Liquid Glass shader toggles
- `wallpaper` — Active wallpaper path
- `theme.json` — Last applied Material 3 dynamic color palette (album art when playing, wallpaper otherwise)
