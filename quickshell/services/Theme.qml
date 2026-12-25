pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    // Typography — Adwaita Sans (GNOME) + SF-inspired proportions + JetBrainsMono NF
    readonly property string fontSans: "Adwaita Sans"
    readonly property string fontMono: "JetBrainsMono Nerd Font"
    readonly property string fontIcon: "Material Symbols Rounded"

    // Adaptive accent extracted from current wallpaper, blended with Adwaita/macOS blue for taste
    property color fallbackAccent: "#62a0ea"
    property color rawWallpaperAccent: fallbackAccent

    ColorQuantizer {
        id: quantizer
        source: ShellState.currentWallpaper !== "" ? ("file://" + ShellState.currentWallpaper) : ""
        depth: 3
        rescaleSize: 64
        onColorsChanged: {
            if (!colors || colors.length === 0) {
                root.rawWallpaperAccent = root.fallbackAccent;
                return;
            }
            // Pick most vibrant readable color from wallpaper
            let best = root.fallbackAccent;
            let bestScore = -1;
            for (let i = 0; i < colors.length; i++) {
                const c = colors[i];
                const sat = c.hslSaturation;
                const lit = c.hslLightness;
                if (lit < 0.22 || lit > 0.85) continue;
                const score = sat * 1.4 - Math.abs(lit - 0.58);
                if (score > bestScore) {
                    bestScore = score;
                    best = c;
                }
            }
            // Ensure high contrast on dark glass
            const clampedL = Math.max(0.56, Math.min(0.74, best.hslLightness));
            const clampedS = Math.max(0.45, Math.min(0.85, best.hslSaturation));
            root.rawWallpaperAccent = Qt.hsla(best.hslHue, clampedS, clampedL, 1.0);
        }
    }

    readonly property color accent: rawWallpaperAccent
    readonly property color accentSoft: Qt.rgba(accent.r, accent.g, accent.b, 0.22)
    readonly property color accentStrong: Qt.rgba(accent.r, accent.g, accent.b, 0.42)
    readonly property color accentBorder: Qt.rgba(accent.r, accent.g, accent.b, 0.55)

    // macOS Sequoia + GNOME Adwaita Dark Glass Palette
    readonly property color barBg: Qt.rgba(0.06, 0.07, 0.10, 0.72)
    readonly property color dockBg: Qt.rgba(0.07, 0.08, 0.12, 0.68)
    readonly property color glassBg: Qt.rgba(0.06, 0.07, 0.10, 0.84)
    readonly property color glassWidgetBg: Qt.rgba(0.06, 0.07, 0.10, 0.68)
    readonly property color glassElevated: Qt.rgba(0.07, 0.08, 0.12, 0.92)
    readonly property color glassTile: Qt.rgba(0.05, 0.06, 0.10, 0.10)
    readonly property color glassTileHover: Qt.rgba(1.0, 1.0, 1.0, 0.13)
    readonly property color glassTilePressed: Qt.rgba(1.0, 1.0, 1.0, 0.19)
    readonly property color glassBorder: Qt.rgba(1.0, 1.0, 1.0, 0.15)
    readonly property color glassBorderStrong: Qt.rgba(1.0, 1.0, 1.0, 0.24)
    readonly property color specularTop: Qt.rgba(1.0, 1.0, 1.0, 0.22)
    readonly property color shadowColor: Qt.rgba(0.0, 0.0, 0.0, 0.50)

    // Text hierarchy
    readonly property color textPrimary: "#f5f7fc"
    readonly property color textSecondary: "#ccd4e6"
    readonly property color textMuted: "#98a3bc"

    // Semantic GNOME / macOS accents
    readonly property color green: "#57e389"
    readonly property color amber: "#f8d35c"
    readonly property color orange: "#ff9b54"
    readonly property color red: "#ff646f"
    readonly property color purple: "#c678dd"
    readonly property color cyan: "#78aeed"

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
