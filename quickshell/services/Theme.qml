pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Typography — Adwaita Sans (GNOME) + SF-inspired proportions + JetBrainsMono NF
    readonly property string fontSans: "Adwaita Sans"
    readonly property string fontMono: "JetBrainsMono Nerd Font"
    readonly property string fontIcon: "Material Symbols Rounded"

    // Material 3 dynamic theme engine (`~/.local/bin/wf-theme` -> matugen / materialyoucolor)
    readonly property string themeBin: ShellState.homeDir + "/.local/bin/wf-theme"
    readonly property string statePath: ShellState.stateDir + "/theme.json"

    // Emitted after wf-theme finishes syncing GTK/GNOME/Qt/Wayfire so live Screencopy backdrops
    // (OverlayHost, Dock) can recapture after open apps finish repainting.
    signal systemThemeApplied(string mode)

    // Appearance mode & time-of-day auto-scheduling
    property string _manualOverrideMode: ""
    property string _overrideBaselineScheduled: ""

    function _parseMinutes(hhmm, fallbackMin) {
        if (typeof hhmm !== "string") return fallbackMin;
        const m = hhmm.trim().match(/^([01]?\d|2[0-3]):([0-5]\d)$/);
        if (!m) return fallbackMin;
        return parseInt(m[1], 10) * 60 + parseInt(m[2], 10);
    }

    readonly property string scheduledMode: {
        const d = new Date(SystemService.nowMinuteMs);
        const cur = d.getHours() * 60 + d.getMinutes();
        const ls = _parseMinutes(ShellConfig.themeLightStart, 7 * 60);
        const ds = _parseMinutes(ShellConfig.themeDarkStart, 19 * 60);
        if (ls === ds) return ShellConfig.themeMode === "light" ? "light" : "dark";
        if (ls < ds) {
            return (cur >= ls && cur < ds) ? "light" : "dark";
        }
        return (cur >= ls || cur < ds) ? "light" : "dark";
    }

    readonly property string effectiveMode: ShellConfig.themeAutoSchedule
        ? (_manualOverrideMode !== "" ? _manualOverrideMode : scheduledMode)
        : (ShellConfig.themeMode === "light" ? "light" : "dark")
    readonly property bool isLight: effectiveMode === "light"
    readonly property bool isDark: !isLight

    // Continuous 0 (dark) <-> 1 (light) factor for smooth shader/glass transitions
    property real lightProgress: isLight ? 1.0 : 0.0
    Behavior on lightProgress { NumberAnimation { duration: 450; easing.type: Easing.InOutCubic } }

    function setMode(mode) {
        const m = (mode === "light") ? "light" : "dark";
        if (ShellConfig.themeAutoSchedule) {
            _overrideBaselineScheduled = scheduledMode;
            _manualOverrideMode = m;
        } else {
            _manualOverrideMode = "";
            ShellConfig.setSetting("themeMode", m);
        }
    }

    function toggleMode() {
        setMode(isLight ? "dark" : "light");
    }

    onScheduledModeChanged: {
        if (_manualOverrideMode !== "" && scheduledMode !== _overrideBaselineScheduled) {
            _manualOverrideMode = "";
        }
    }

    onEffectiveModeChanged: {
        ShellState.activeThemeMode = effectiveMode;
        // Apply cached (or default) palette for the target mode immediately at t=0ms
        // so every surface transitions in lockstep without waiting on the wf-theme subprocess.
        _applyColorMap(_cachedPalettes[effectiveMode] || _defaultPalette(effectiveMode));
        scheduleThemeSync(true);
    }

    Connections {
        target: ShellConfig
        function onThemeAutoScheduleChanged() {
            root._manualOverrideMode = "";
        }
        function onThemeModeChanged() {
            root._manualOverrideMode = "";
        }
    }

    property string schemeSource: "fallback"   // "fallback" | "wallpaper" | "album"
    property string themeBackend: ""           // "matugen" | "materialyoucolor" | ""
    property string gnomeAccent: "blue"

    // Material 3 tonal palette (m3-prefixed to avoid QML on<Signal> handler collisions)
    property color fallbackAccent: "#9ccbfb"
    property color m3SourceColor: "#0d2e48"
    property color m3Primary: "#9ccbfb"
    property color m3OnPrimary: "#003354"
    property color m3PrimaryContainer: "#114a73"
    property color m3OnPrimaryContainer: "#cfe5ff"
    property color m3Secondary: "#b9c8da"
    property color m3OnSecondary: "#243240"
    property color m3SecondaryContainer: "#3a4857"
    property color m3OnSecondaryContainer: "#d5e4f7"
    property color m3Tertiary: "#d4bee6"
    property color m3OnTertiary: "#392a49"
    property color m3TertiaryContainer: "#504061"
    property color m3OnTertiaryContainer: "#efdbff"
    property color m3Surface: "#101418"
    property color m3SurfaceDim: "#101418"
    property color m3SurfaceBright: "#36393e"
    property color m3SurfaceContainerLowest: "#0b0e12"
    property color m3SurfaceContainerLow: "#181c20"
    property color m3SurfaceContainer: "#1c2024"
    property color m3SurfaceContainerHigh: "#272a2f"
    property color m3SurfaceContainerHighest: "#323539"
    property color m3OnSurface: "#e0e2e8"
    property color m3OnSurfaceVariant: "#c2c7cf"
    property color m3Outline: "#8c9199"
    property color m3OutlineVariant: "#42474e"
    property color m3Error: "#ffb4ab"
    property color m3OnError: "#690005"
    property color m3ErrorContainer: "#93000a"

    // Smooth Material 3 palette transitions on track/wallpaper/mode changes
    Behavior on m3Primary { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3OnPrimary { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3PrimaryContainer { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3OnPrimaryContainer { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3Secondary { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3OnSecondary { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3SecondaryContainer { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3OnSecondaryContainer { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3Tertiary { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3OnTertiary { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3TertiaryContainer { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3OnTertiaryContainer { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3Surface { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3SurfaceDim { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3SurfaceBright { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3SurfaceContainerLowest { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3SurfaceContainerLow { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3SurfaceContainer { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3SurfaceContainerHigh { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3SurfaceContainerHighest { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3OnSurface { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3OnSurfaceVariant { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3Outline { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3OutlineVariant { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3Error { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3OnError { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on m3ErrorContainer { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }

    // Active source resolution: playing album art takes priority, otherwise active-mode wallpaper
    readonly property bool useAlbumTheme: ShellConfig.themeDynamicFromAudio
        && SystemService.mediaPlaying
        && SystemService.mediaArtUrl !== ""
    readonly property string desiredSource: useAlbumTheme
        ? "album"
        : (ShellState.currentWallpaper !== "" ? "wallpaper" : "fallback")
    readonly property string desiredTarget: useAlbumTheme
        ? SystemService.mediaArtUrl
        : ShellState.currentWallpaper
    readonly property string desiredKey: desiredSource
        + "|" + desiredTarget
        + "|" + ShellConfig.themeSchemeType
        + "|" + effectiveMode
        + "|" + (ShellConfig.themeApplySystem ? "1" : "0")

    property string _appliedKey: ""
    property string _runningKey: ""
    property string _runningSource: ""
    property bool _queuedSync: false
    property var _cachedPalettes: ({})

    function _defaultPalette(mode) {
        if (mode === "light") {
            return {
                source_color: "#31628d",
                primary: "#31628d",
                on_primary: "#ffffff",
                primary_container: "#cfe5ff",
                on_primary_container: "#001d34",
                secondary: "#526070",
                on_secondary: "#ffffff",
                secondary_container: "#d5e4f7",
                on_secondary_container: "#0f1d2a",
                tertiary: "#695779",
                on_tertiary: "#ffffff",
                tertiary_container: "#f0dbff",
                on_tertiary_container: "#231533",
                surface: "#f7f9ff",
                surface_dim: "#d8dae0",
                surface_bright: "#f7f9ff",
                surface_container_lowest: "#ffffff",
                surface_container_low: "#f1f4f9",
                surface_container: "#ebeef3",
                surface_container_high: "#e6e8ee",
                surface_container_highest: "#e0e2e8",
                on_surface: "#181c20",
                on_surface_variant: "#42474e",
                outline: "#72777f",
                outline_variant: "#c2c7cf",
                error: "#ba1a1a",
                on_error: "#ffffff",
                error_container: "#ffdad6"
            };
        }
        return {
            source_color: "#0d2e48",
            primary: "#9ccbfb",
            on_primary: "#003354",
            primary_container: "#114a73",
            on_primary_container: "#cfe5ff",
            secondary: "#b9c8da",
            on_secondary: "#243240",
            secondary_container: "#3a4857",
            on_secondary_container: "#d5e4f7",
            tertiary: "#d4bee6",
            on_tertiary: "#392a49",
            tertiary_container: "#504061",
            on_tertiary_container: "#efdbff",
            surface: "#101418",
            surface_dim: "#101418",
            surface_bright: "#36393e",
            surface_container_lowest: "#0b0e12",
            surface_container_low: "#181c20",
            surface_container: "#1c2024",
            surface_container_high: "#272a2f",
            surface_container_highest: "#323539",
            on_surface: "#e0e2e8",
            on_surface_variant: "#c2c7cf",
            outline: "#8c9199",
            outline_variant: "#42474e",
            error: "#ffb4ab",
            on_error: "#690005",
            error_container: "#93000a"
        };
    }

    function _applyColorMap(c) {
        if (!c || typeof c !== "object") return;
        if (c.source_color) root.m3SourceColor = c.source_color;
        if (c.primary) root.m3Primary = c.primary;
        if (c.on_primary) root.m3OnPrimary = c.on_primary;
        if (c.primary_container) root.m3PrimaryContainer = c.primary_container;
        if (c.on_primary_container) root.m3OnPrimaryContainer = c.on_primary_container;
        if (c.secondary) root.m3Secondary = c.secondary;
        if (c.on_secondary) root.m3OnSecondary = c.on_secondary;
        if (c.secondary_container) root.m3SecondaryContainer = c.secondary_container;
        if (c.on_secondary_container) root.m3OnSecondaryContainer = c.on_secondary_container;
        if (c.tertiary) root.m3Tertiary = c.tertiary;
        if (c.on_tertiary) root.m3OnTertiary = c.on_tertiary;
        if (c.tertiary_container) root.m3TertiaryContainer = c.tertiary_container;
        if (c.on_tertiary_container) root.m3OnTertiaryContainer = c.on_tertiary_container;
        if (c.surface) root.m3Surface = c.surface;
        if (c.surface_dim) root.m3SurfaceDim = c.surface_dim;
        if (c.surface_bright) root.m3SurfaceBright = c.surface_bright;
        if (c.surface_container_lowest) root.m3SurfaceContainerLowest = c.surface_container_lowest;
        if (c.surface_container_low) root.m3SurfaceContainerLow = c.surface_container_low;
        if (c.surface_container) root.m3SurfaceContainer = c.surface_container;
        if (c.surface_container_high) root.m3SurfaceContainerHigh = c.surface_container_high;
        if (c.surface_container_highest) root.m3SurfaceContainerHighest = c.surface_container_highest;
        if (c.on_surface) root.m3OnSurface = c.on_surface;
        if (c.on_surface_variant) root.m3OnSurfaceVariant = c.on_surface_variant;
        if (c.outline) root.m3Outline = c.outline;
        if (c.outline_variant) root.m3OutlineVariant = c.outline_variant;
        if (c.error) root.m3Error = c.error;
        if (c.on_error) root.m3OnError = c.on_error;
        if (c.error_container) root.m3ErrorContainer = c.error_container;
    }

    function _applyPaletteJson(raw) {
        if (!raw || raw.trim().length === 0) return false;
        try {
            const d = JSON.parse(raw.trim());
            if (!d || !d.ok || !d.colors) return false;
            const nextCache = Object.assign({}, root._cachedPalettes);
            if (d.palettes && typeof d.palettes === "object") {
                if (d.palettes.dark) nextCache.dark = d.palettes.dark;
                if (d.palettes.light) nextCache.light = d.palettes.light;
            }
            if (d.mode === "dark" || d.mode === "light") {
                nextCache[d.mode] = d.colors;
            }
            root._cachedPalettes = nextCache;
            // Only paint into live M3 properties if this result still matches the active mode
            if (!d.mode || d.mode === root.effectiveMode) {
                root._applyColorMap(d.colors);
            }
            if (d.source) root.schemeSource = d.source;
            if (d.backend) root.themeBackend = d.backend;
            if (d.gnomeAccent) root.gnomeAccent = d.gnomeAccent;
            return true;
        } catch (e) {
            return false;
        }
    }

    function scheduleThemeSync(immediate) {
        if (desiredTarget === "") return;
        if (desiredKey === _appliedKey && !themeProc.running) return;
        // Slightly longer delay when falling back from album -> wallpaper to avoid flashing during track skips
        const isFallbackToWallpaper = !immediate && (schemeSource === "album" && desiredSource === "wallpaper");
        themeDebounceTimer.interval = immediate ? 25 : (isFallbackToWallpaper ? 450 : 120);
        themeDebounceTimer.restart();
    }

    function _runThemeSync(forceSource, forceTarget) {
        const src = forceSource || desiredSource;
        const target = forceTarget || desiredTarget;
        if (!target || src === "fallback") return;
        const mode = root.effectiveMode;
        const key = src + "|" + target + "|" + ShellConfig.themeSchemeType + "|" + mode + "|" + (ShellConfig.themeApplySystem ? "1" : "0");
        if (key === _appliedKey) return;
        if (themeProc.running) {
            _queuedSync = true;
            return;
        }
        const cmd = [
            root.themeBin, "apply", target,
            "--source", src,
            "--type", ShellConfig.themeSchemeType,
            "--mode", mode
        ];
        if (!ShellConfig.themeApplySystem) cmd.push("--no-system");
        _runningKey = key;
        _runningSource = src;
        _queuedSync = false;
        themeProc.command = cmd;
        themeProc.running = true;
    }

    onDesiredKeyChanged: scheduleThemeSync()
    Component.onCompleted: {
        ShellState.activeThemeMode = root.effectiveMode;
        Qt.callLater(scheduleThemeSync);
    }

    // Fast startup hydration from last persisted Material 3 palette
    FileView {
        id: stateFile
        path: root.statePath
        preload: true
        onLoaded: {
            if (root._appliedKey === "") {
                try {
                    const raw = text();
                    const d = JSON.parse(raw.trim());
                    if (d && d.ok) {
                        const nextCache = Object.assign({}, root._cachedPalettes);
                        if (d.palettes && typeof d.palettes === "object") {
                            if (d.palettes.dark) nextCache.dark = d.palettes.dark;
                            if (d.palettes.light) nextCache.light = d.palettes.light;
                        }
                        if ((d.mode === "dark" || d.mode === "light") && d.colors) {
                            nextCache[d.mode] = d.colors;
                        }
                        root._cachedPalettes = nextCache;
                        if (d.mode === root.effectiveMode) {
                            root._applyPaletteJson(raw);
                        } else if (nextCache[root.effectiveMode]) {
                            root._applyColorMap(nextCache[root.effectiveMode]);
                        }
                    }
                } catch (e) {}
            }
        }
    }

    Timer {
        id: themeDebounceTimer
        interval: 120
        repeat: false
        onTriggered: root._runThemeSync("", "")
    }

    Process {
        id: themeProc
        stdout: StdioCollector {
            onStreamFinished: {
                const ok = root._applyPaletteJson(text);
                if (ok) {
                    root._appliedKey = root._runningKey;
                    root.systemThemeApplied(root.effectiveMode);
                } else if (root._runningSource === "album" && ShellState.currentWallpaper !== "") {
                    // Remote album art failed to fetch/parse — gracefully fall back to wallpaper palette
                    Qt.callLater(() => root._runThemeSync("wallpaper", ShellState.currentWallpaper));
                }
            }
        }
        onExited: {
            if (root._queuedSync || (root.desiredTarget !== "" && root.desiredKey !== root._appliedKey)) {
                root._queuedSync = false;
                root.scheduleThemeSync();
            }
        }
    }

    // Primary accent tokens (mapped directly to Material 3 primary / onPrimary)
    readonly property color accent: m3Primary
    readonly property color accentFg: m3OnPrimary
    readonly property color accentSoft: Qt.rgba(accent.r, accent.g, accent.b, isLight ? 0.20 : 0.22)
    readonly property color accentStrong: Qt.rgba(accent.r, accent.g, accent.b, isLight ? 0.32 : 0.42)
    readonly property color accentBorder: Qt.rgba(accent.r, accent.g, accent.b, isLight ? 0.50 : 0.55)

    // Material 3 Tinted Glass Palette (adapts seamlessly across dark & light modes)
    readonly property color barBg: Qt.rgba(m3SurfaceContainerLowest.r, m3SurfaceContainerLowest.g, m3SurfaceContainerLowest.b, isLight ? 0.78 : 0.76)
    readonly property color dockBg: Qt.rgba(m3SurfaceContainerLow.r, m3SurfaceContainerLow.g, m3SurfaceContainerLow.b, isLight ? 0.76 : 0.72)
    readonly property color glassBg: Qt.rgba(m3Surface.r, m3Surface.g, m3Surface.b, isLight ? 0.84 : 0.84)
    readonly property color glassWidgetBg: Qt.rgba(m3Surface.r, m3Surface.g, m3Surface.b, isLight ? 0.72 : 0.70)
    readonly property color glassElevated: Qt.rgba(m3SurfaceContainerLow.r, m3SurfaceContainerLow.g, m3SurfaceContainerLow.b, isLight ? 0.90 : 0.92)
    readonly property color glassTile: isLight
        ? Qt.rgba(m3SurfaceContainerLowest.r, m3SurfaceContainerLowest.g, m3SurfaceContainerLowest.b, 0.72)
        : Qt.rgba(m3SurfaceContainerHigh.r, m3SurfaceContainerHigh.g, m3SurfaceContainerHigh.b, 0.30)
    readonly property color glassTileHover: Qt.rgba(m3Primary.r, m3Primary.g, m3Primary.b, isLight ? 0.14 : 0.16)
    readonly property color glassTilePressed: Qt.rgba(m3Primary.r, m3Primary.g, m3Primary.b, isLight ? 0.22 : 0.24)
    readonly property color glassBorder: Qt.rgba(m3Outline.r, m3Outline.g, m3Outline.b, isLight ? 0.28 : 0.26)
    readonly property color glassBorderStrong: Qt.rgba(m3Outline.r, m3Outline.g, m3Outline.b, isLight ? 0.45 : 0.44)
    readonly property color specularTop: isLight
        ? Qt.rgba(1.0, 1.0, 1.0, 0.72)
        : Qt.rgba(m3OnSurface.r, m3OnSurface.g, m3OnSurface.b, 0.22)
    readonly property color shadowColor: Qt.rgba(0.0, 0.0, 0.0, isLight ? 0.20 : 0.50)

    // Mode-adaptive chrome tokens (tracks, inputs, switches, indicators, scrims, danger)
    readonly property color statusFg: isLight ? "#ffffff" : "#0e1118"
    readonly property color trackBg: isLight
        ? Qt.rgba(m3OnSurface.r, m3OnSurface.g, m3OnSurface.b, 0.12)
        : Qt.rgba(0.03, 0.04, 0.07, 0.22)
    readonly property color trackBorder: isLight
        ? Qt.rgba(m3OnSurface.r, m3OnSurface.g, m3OnSurface.b, 0.16)
        : Qt.rgba(1.0, 1.0, 1.0, 0.14)
    readonly property color inputBg: isLight
        ? Qt.rgba(m3SurfaceContainerLowest.r, m3SurfaceContainerLowest.g, m3SurfaceContainerLowest.b, 0.72)
        : Qt.rgba(0.04, 0.05, 0.09, 0.42)
    readonly property color switchTrackOff: isLight
        ? Qt.rgba(m3OnSurface.r, m3OnSurface.g, m3OnSurface.b, 0.20)
        : Qt.rgba(1.0, 1.0, 1.0, 0.14)
    readonly property color switchKnobOff: isLight ? "#ffffff" : "#f0f4ff"
    readonly property color indicatorStrong: Qt.rgba(m3OnSurface.r, m3OnSurface.g, m3OnSurface.b, isLight ? 0.62 : 0.74)
    readonly property color indicatorMuted: Qt.rgba(m3OnSurface.r, m3OnSurface.g, m3OnSurface.b, isLight ? 0.26 : 0.24)
    readonly property color scrimBg: isLight
        ? Qt.rgba(m3Surface.r, m3Surface.g, m3Surface.b, 0.24)
        : Qt.rgba(0.03, 0.04, 0.07, 0.30)

    // Text hierarchy (Material 3 onSurface / onSurfaceVariant / outline)
    readonly property color textPrimary: m3OnSurface
    readonly property color textSecondary: m3OnSurfaceVariant
    readonly property color textMuted: isLight
        ? Qt.rgba(m3OnSurface.r, m3OnSurface.g, m3OnSurface.b, 0.56)
        : m3Outline

    // Harmonized Material 3 secondary/tertiary + mode-tuned semantic status accents
    property color green: isLight ? "#1b8a4b" : "#57e389"
    property color amber: isLight ? "#b87d00" : "#f8d35c"
    property color orange: isLight ? "#c85a17" : "#ff9b54"
    property color red: isLight ? "#c92a38" : "#ff646f"
    Behavior on green { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on amber { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on orange { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on red { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }

    readonly property color dangerSoft: Qt.rgba(red.r, red.g, red.b, isLight ? 0.16 : 0.22)
    readonly property color dangerHover: Qt.rgba(red.r, red.g, red.b, isLight ? 0.26 : 0.32)
    readonly property color dangerBorder: Qt.rgba(red.r, red.g, red.b, 0.55)

    readonly property color purple: m3Tertiary
    readonly property color cyan: m3Secondary

    // macOS traffic lights (subtle accents)
    readonly property color trafficRed: "#ff5f57"
    readonly property color trafficYellow: "#febc2e"
    readonly property color trafficGreen: "#28c840"

    // Geometry & Radii
    readonly property int barHeight: 34
    readonly property int radiusXs: 8
    readonly property int radiusSm: 12
    readonly property int radiusMd: 16
    readonly property int radiusLg: 22
    readonly property int radiusPill: 999

    // Animation timings
    readonly property int animFast: 140
    readonly property int animNormal: 220
    readonly property int animSlow: 320
}
