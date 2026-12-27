# AGENTS.md — Guidelines for `material-glass`

This repo keeps architecture, API, shader, config, and plugin docs in [`docs/`](docs/INDEX.md). The notes below are guidelines to help you work cleanly here.

## Navigating & Updating Docs

- **Start with [`docs/INDEX.md`](docs/INDEX.md):** It has a task-routing table and file map that usually point straight to the right doc file, saving you from scanning the whole codebase. Open source files directly whenever you need exact details, verification, or edits.
- **Keep docs in sync:** When you change behavior, APIs, config keys, shaders, keybinds, or file layout, consider updating the corresponding `docs/*.md` file (plus [`docs/INDEX.md`](docs/INDEX.md) or [`README.md`](README.md) if files or top-level features changed) in the same pass, matching the style of the surrounding doc.

## Build Commands & Gotchas

- **Shaders:** After changing `quickshell/shaders/liquid_glass.frag`, run `./scripts/build-shaders.sh` to regenerate `quickshell/shaders/liquid_glass.frag.qsb`.
- **Wayfire decor plugin:** After changing `decor/`, run `./scripts/build-decor.sh` to rebuild and install `~/.local/share/wayfire/plugins/libmaterial-glass-decor.so`.
- **Wayfire live Liquid Glass plugin:** After changing `glass/`, run `./scripts/build-glass.sh` to rebuild and install `~/.local/share/wayfire/plugins/libmg-glass.so` (and rebuild `material-glass-decor` / `mg-switcher` / `mg-overview` if `glass/shader.{hpp,cpp}` or `glass/protocol.hpp` changed).
- **Wayfire overview plugin:** After changing `overview/`, run `./scripts/build-overview.sh` to rebuild and install `~/.local/share/wayfire/plugins/libmg-overview.so`.
- **Wayfire animation plugin:** After changing `animate/`, run `./scripts/build-animate.sh` to rebuild and install `~/.local/share/wayfire/plugins/libmg-animate.so`.
- **Wayfire Alt+Tab switcher plugin:** After changing `switcher/`, run `./scripts/build-switcher.sh` to rebuild and install `~/.local/share/wayfire/plugins/libmg-switcher.so`.
- **Quickshell `wl_output` reload-crash shim:** After changing `shim/qs-wloutput-fix.c`, run `./scripts/build-qs-shim.sh` to rebuild and install `~/.local/share/material-glass/libqs-wloutput-fix.so` (preloaded on `qs` in `config/wayfire.ini` to prevent Qt 6.11.3 `QWaylandScreen::fromWlOutput` from mis-casting `WlrScreencopyContext::OutputTransformQuery` on reload).
- **Qt 6.11.3 Wayland workaround:** Prefer keeping `visible: true` permanently on `OverlayHost.qml` and `DesktopWidgets.qml`—toggling layer surface visibility can crash Wayland, so gate interaction with `mask: Region { ... }` and child visibility instead.
- **Refraction UV alignment:** A `GlassCard` inside a non-fullscreen or offset `PanelWindow` (e.g., `Dock.qml`, `DesktopWidgets.qml`) needs accurate `windowOffsetX` and `windowOffsetY` so refraction lines up.
- **Live config symlinks:** `./install.sh` symlinks configs and `bin/` scripts into `$HOME`. Notably, `config/wayfire.ini` is symlinked to `~/.config/wayfire.ini`, so runtime actions (`ShellState.toggleWobbly()`, `wf-ipc vwidth`) can modify the tracked file in place.

## Git Commits

- Feel free to commit cleanly at logical milestones or after finishing a task (no need to ask permission first).
