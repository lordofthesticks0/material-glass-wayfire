pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Live-reloading shell UI configuration.
// Watches ~/.config/material-glass/shell.json and updates the shell immediately on save.
Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") || "/home/lordofthesticks"
    readonly property string configPath: homeDir + "/.config/material-glass/shell.json"

    property int revision: 0

    // Top bar clock settings
    property bool clockShowDate: false
    property string clockDateFormat: "ddd MMM d"
    property bool clockShowSeconds: true
    property bool clockUse12Hour: false
    property string clockTimeFormat: ""
    property real clockLetterSpacing: 1.5
    property int clockFontSize: 13
    property string clockFontFamily: ""

    // Top bar media pill settings
    property bool mediaAnimate: true

    // Dynamic workspace settings
    property bool workspacesDynamic: true
    property int workspacesMinCount: 2
    property int workspacesMaxCount: 9

    // Material 3 dynamic theme settings
    property bool themeDynamicFromAudio: true
    property string themeSchemeType: "scheme-tonal-spot"
    property bool themeApplySystem: true

    readonly property string effectiveTimeFormat: {
        if (clockTimeFormat && clockTimeFormat.trim().length > 0) {
            return clockTimeFormat;
        }
        if (clockUse12Hour) {
            return clockShowSeconds ? "h:mm:ss AP" : "h:mm AP";
        }
        return clockShowSeconds ? "HH:mm:ss" : "HH:mm";
    }

    function _num(v, fallback) {
        return (typeof v === "number" && isFinite(v)) ? v : fallback;
    }

    function _bool(v, fallback) {
        return (typeof v === "boolean") ? v : fallback;
    }

    function _str(v, fallback) {
        return (typeof v === "string") ? v : fallback;
    }

    function _stripJsonComments(raw) {
        return raw
            .replace(/\/\*[\s\S]*?\*\//g, "")
            .replace(/(^|[^:\\])\/\/.*$/gm, "$1");
    }

    function applyConfigText(raw) {
        if (!raw || raw.trim().length === 0) return;
        try {
            const parsed = JSON.parse(_stripJsonComments(raw));
            if (!parsed || typeof parsed !== "object") return;

            const topBar = (parsed.topBar && typeof parsed.topBar === "object") ? parsed.topBar : parsed;
            const clock = (topBar.clock && typeof topBar.clock === "object") ? topBar.clock : topBar;
            const media = (topBar.media && typeof topBar.media === "object") ? topBar.media : {};
            const ws = (parsed.workspaces && typeof parsed.workspaces === "object") ? parsed.workspaces : {};
            const theme = (parsed.theme && typeof parsed.theme === "object") ? parsed.theme : {};

            clockShowDate = _bool(clock.showDate, clockShowDate);
            clockDateFormat = _str(clock.dateFormat, clockDateFormat);
            clockShowSeconds = _bool(clock.showSeconds, clockShowSeconds);
            clockUse12Hour = _bool(clock.use12Hour, clockUse12Hour);
            clockTimeFormat = _str(clock.timeFormat, clockTimeFormat);
            clockLetterSpacing = _num(clock.letterSpacing, clockLetterSpacing);
            clockFontSize = Math.max(8, Math.round(_num(clock.fontSize, clockFontSize)));
            clockFontFamily = _str(clock.fontFamily, clockFontFamily);

            mediaAnimate = _bool(media.animate, mediaAnimate);

            workspacesDynamic = _bool(ws.dynamic, workspacesDynamic);
            workspacesMinCount = Math.max(1, Math.min(12, Math.round(_num(ws.minCount, workspacesMinCount))));
            workspacesMaxCount = Math.max(workspacesMinCount, Math.min(12, Math.round(_num(ws.maxCount, workspacesMaxCount))));

            const validSchemes = [
                "scheme-content", "scheme-expressive", "scheme-fidelity",
                "scheme-fruit-salad", "scheme-monochrome", "scheme-neutral",
                "scheme-rainbow", "scheme-tonal-spot", "scheme-vibrant", "scheme-smart"
            ];
            themeDynamicFromAudio = _bool(theme.dynamicFromAudio, themeDynamicFromAudio);
            const rawScheme = _str(theme.schemeType, themeSchemeType);
            if (validSchemes.indexOf(rawScheme) !== -1) themeSchemeType = rawScheme;
            themeApplySystem = _bool(theme.applySystem, themeApplySystem);

            revision += 1;
        } catch (e) {
            console.warn("ShellConfig: failed to parse", configPath, e);
        }
    }

    FileView {
        id: configFile
        path: root.configPath
        watchChanges: true
        preload: true
        onLoaded: root.applyConfigText(text())
        onFileChanged: reloadTimer.restart()
    }

    Timer {
        id: reloadTimer
        interval: 60
        onTriggered: configFile.reload()
    }
}
