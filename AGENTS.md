# AGENTS.md — AI Agent Instructions for `material-glass`

This repository maintains **exhaustive, source-verified documentation** in [`docs/`](docs/INDEX.md) so AI agents rarely need to read source code to understand architecture, APIs, schemas, shaders, keybinds, or invariants.

---

## 1. Docs-First Workflow (Always Do This First)

1. **Start at [`docs/INDEX.md`](docs/INDEX.md).** Use its "Where to Look" task-routing table and file map to find the exact 1–2 doc files relevant to your task.
2. **Do NOT scan or read source files for exploration, Q&A, debugging triage, or planning.** Read the corresponding `docs/*.md` file(s) instead.
3. **Only open a source file when you are ready to make a targeted edit to it** (or when verifying a specific line you are actively changing, or if a doc explicitly notes ambiguity/staleness).

---

## 2. Mandatory Documentation Rule: Document Everything

**Every change you make to this repository must keep documentation 100% complete and current in the same turn/task before responding.**

Whenever you add, modify, rename, move, or delete **any** code, QML file, GLSL shader, C++ file, config key, Wayfire keybind, IPC endpoint, CLI script, build script, session file, or runtime state file, you **MUST** update:
1. Every affected doc file under `docs/` (see the ownership map in §4).
2. [`docs/INDEX.md`](docs/INDEX.md) if any file, coupling, task route, or symlink changed.
3. [`README.md`](README.md) if top-level structure, setup steps, or user-facing features changed.

Do **not** skip doc updates for "small" edits (a renamed property, a changed default value, a new keybind, a tweaked threshold, or a new config key). A future AI agent must still never need to read the source file to know the exact current truth.

---

## 3. Documentation Completeness Standard

When documenting new or modified items, record exact, verified facts (no hand-waving or guesses):

- **QML services (`quickshell/services/*.qml`):** singleton registration in `qmldir`, every `property`/`readonly property` (name, type, default/formula, persistence), every `signal`, every `function` (exact signature, behavior, edge cases), every `Process`/`Timer` (interval & trigger)/`FileView` (path & debounce), and exact JS object schemas.
- **QML components (`quickshell/components/*.qml`):** `qmldir` entry, complete property API (required vs optional, types, defaults), signals, visual/shader/Canvas structure, fallback behavior, and coordinate/UV invariants.
- **QML modules (`quickshell/modules/*.qml`):** summary table row (`PanelWindow` vs hosted, `WlrLayer`, `namespace`, anchors, `exclusionMode`, `keyboardFocus`, input `mask`, glass surface preset, trigger), internal state/timers, layout sections & dimensions, mouse/keyboard interactions, animations, service calls, and workarounds/invariants.
- **GLSL shaders (`quickshell/shaders/*`):** exact `std140` UBO declaration order (name, GLSL type, QML binding, units/range, purpose), sampler bindings, math pipeline stages, debug `step` modes, and uniform synchronization checklist.
- **C++ Wayfire decoration plugin (`decor/*`):** exported `extern "C"` symbols, Wayfire config options read, every class/struct/enum/method/constant, signal/transaction hooks, margin rules, rendering/supersampling details, input handling, and ABI/build notes.
- **CLI tools (`bin/*`):** language, dependencies, symlink path, subcommands/flags/args, wire protocol or parser regex/thresholds, stdout/stderr formats, exit codes, offline/error fallbacks, and callers.
- **Configs & runtime state (`config/*`, `~/.local/state/material-glass/*`):** every section/key, type, file value vs code default, constraints/units, hot-reload path, readers, writers, and persistence timing.
- **Build, install & session (`install.sh`, `scripts/*`, `session/*`, `shell.qml`):** lifecycle flow, exported env vars, symlink mappings, `IpcHandler` methods, build flags/auto-fetch logic, and complete external dependency list.

---

## 4. Source-to-Documentation Ownership Map

| Source Path Pattern | Doc File(s) to Update |
|---|---|
| `session/*`, `install.sh`, `scripts/*`, `.gitignore`, `quickshell/shell.qml` | [`docs/architecture-and-lifecycle.md`](docs/architecture-and-lifecycle.md) |
| `config/*`, `~/.local/state/material-glass/*` | [`docs/config-and-state.md`](docs/config-and-state.md) |
| `bin/*` | [`docs/cli-tools.md`](docs/cli-tools.md) |
| `quickshell/services/*` | [`docs/quickshell-services.md`](docs/quickshell-services.md) |
| `quickshell/components/*` | [`docs/quickshell-components.md`](docs/quickshell-components.md) |
| `quickshell/shaders/*` (+ uniform changes in `GlassCard.qml`/`GlassConfig.qml`/`liquid-glass.json`) | [`docs/liquid-glass-pipeline.md`](docs/liquid-glass-pipeline.md) |
| `quickshell/modules/*` | [`docs/quickshell-modules.md`](docs/quickshell-modules.md) |
| `decor/*` | [`docs/wayfire-decor-plugin.md`](docs/wayfire-decor-plugin.md) |
| Any file added/moved/removed or cross-file coupling changed | [`docs/INDEX.md`](docs/INDEX.md) (and [`README.md`](README.md) if top-level) |

---

## 5. Critical Repo Invariants & Build Commands

- **After editing `quickshell/shaders/liquid_glass.frag`:** run `./scripts/build-shaders.sh` to regenerate the tracked `quickshell/shaders/liquid_glass.frag.qsb`.
- **After editing any file in `decor/`:** run `./scripts/build-decor.sh` to atomically rebuild and install `~/.local/share/wayfire/plugins/libmaterial-glass-decor.so`.
- **Never commit:** `decor/.deps/`, `decor/build/`, `decor/*.so`, `bin/__pycache__/`, `*.bak*`.
- **Qt 6.11.3 Wayland crash workaround:** Keep `visible: true` permanently on both `OverlayHost.qml` and `DesktopWidgets.qml` (never unmap/destroy those layer surfaces; gate interaction via `mask: Region { ... }` and child visibility).
- **Refraction UV alignment:** Any `GlassCard` inside a non-fullscreen or offset `PanelWindow` (e.g., `Dock.qml`, `DesktopWidgets.qml`) must pass accurate `windowOffsetX` and `windowOffsetY`.
- **Wayfire config mutation hazard:** `config/wayfire.ini` is symlinked to `~/.config/wayfire.ini`; runtime calls (`ShellState.toggleWobbly()`, `wf-ipc vwidth`) mutate the tracked repo file in place.
- **Symlink convention:** All user configs and `bin/` tools are installed via `./install.sh` (`link_item` backs up non-symlinks as `*.bak.YYYYMMDDHHMMSS`).

---

## 6. Git Commits (Commit Often — Always Allowed)

- **Commit often.** After completing a task, feature, bug fix, refactor, or logical milestone (along with its doc updates), commit your changes right away so work is preserved in clean, reviewable checkpoints.
- **Committing is explicitly always allowed.** AI agents do **not** need to ask for permission before staging and committing changes in this repository.
- Respect the never-commit list in §5 (`decor/.deps/`, `decor/build/`, `decor/*.so`, `bin/__pycache__/`, `*.bak*`).

---

## 7. Pre-Completion Checklist

Before finishing any task:
- [ ] Every changed symbol, property, default, config key, uniform, IPC method, keybind, or invariant is updated in its owning `docs/*.md` file(s).
- [ ] If files were added/renamed/deleted, `docs/INDEX.md` (and `README.md` if top-level) is updated.
- [ ] If `liquid_glass.frag` changed, `./scripts/build-shaders.sh` was run.
- [ ] If `decor/*` changed, `./scripts/build-decor.sh` was run.
- [ ] No stale claims or broken relative links remain in `AGENTS.md`, `README.md`, or `docs/*.md`.
- [ ] Changes (and their doc updates) are committed cleanly.
