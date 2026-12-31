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
    readonly property string exampleConfigPath: homeDir + "/.config/material-glass/shell.json.example"
    readonly property string repoExampleConfigPath: Qt.resolvedUrl("../../config/shell.json.example").toString().replace(/^file:\/\//, "")

    property int revision: 0

    // Top bar clock settings
    property bool clockShowDate: false
    property string clockDateFormat: "ddd MMM d"
    property bool clockShowSeconds: true
    property bool clockUse12Hour: false
    property string clockTimeFormat: ""
    property real clockLetterSpacing: 0.0
    property int clockFontSize: 14
    property string clockFontFamily: ""

    // Top bar media pill settings
    property bool mediaAnimate: true

    // Music widget MPRIS player filter (empty array = allow all players; order sets priority)
    property var mediaAllowedPlayers: ["Aeri"]

    // Dynamic Island settings
    property string islandCompactActivity: "antigravity"   // "antigravity" | "media"
    property int islandPeekHoldMs: 3500
    property bool islandPeekMedia: true
    property bool islandPeekAgentSteps: true
    property bool islandPeekAgentDone: true
    property bool islandPeekAgentQuestion: true
    property int islandExpandedWidth: 420

    // Dynamic workspace settings
    property bool workspacesDynamic: true
    property int workspacesMinCount: 2
    property int workspacesMaxCount: 9

    // Material 3 dynamic theme settings
    property string themeMode: "dark"
    property bool themeAutoSchedule: false
    property string themeLightStart: "07:00"
    property string themeDarkStart: "19:00"
    property bool themeDynamicFromAudio: true
    property string themeSchemeType: "scheme-tonal-spot"
    property bool themeApplySystem: true

    // Idle auto-lock settings (Wayland ext-idle-notify-v1 -> Material Glass LockScreen)
    property bool idleAutoLockEnabled: true
    property int idleLockTimeout: 300
    property int idleLockGraceSec: 2
    property bool idleRespectInhibitors: true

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

    function _playerList(v, fallback) {
        let items = null;
        if (Array.isArray(v)) {
            items = v;
        } else if (typeof v === "string") {
            items = v.split(",");
        } else {
            return fallback;
        }
        const out = [];
        const seen = {};
        for (let i = 0; i < items.length; i++) {
            const s = String(items[i] === undefined || items[i] === null ? "" : items[i]).trim();
            if (s.length === 0) continue;
            const low = s.toLowerCase();
            if (low === "*" || low === "all") return [];
            if (!seen[low]) {
                seen[low] = true;
                out.push(s);
            }
        }
        return out;
    }

    function _timeStr(v, fallback) {
        if (typeof v !== "string") return fallback;
        const m = v.trim().match(/^([01]?\d|2[0-3]):([0-5]\d)$/);
        if (!m) return fallback;
        return ("0" + m[1]).slice(-2) + ":" + m[2];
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
            const mediaCfg = (parsed.media && typeof parsed.media === "object") ? parsed.media : {};
            const island = (topBar.island && typeof topBar.island === "object")
                ? topBar.island
                : ((parsed.island && typeof parsed.island === "object") ? parsed.island : {});
            const ws = (parsed.workspaces && typeof parsed.workspaces === "object") ? parsed.workspaces : {};
            const theme = (parsed.theme && typeof parsed.theme === "object") ? parsed.theme : {};
            const autoSched = (theme.autoSchedule && typeof theme.autoSchedule === "object") ? theme.autoSchedule : {};
            const idle = (parsed.idle && typeof parsed.idle === "object") ? parsed.idle : {};

            clockShowDate = _bool(clock.showDate, clockShowDate);
            clockDateFormat = _str(clock.dateFormat, clockDateFormat);
            clockShowSeconds = _bool(clock.showSeconds, clockShowSeconds);
            clockUse12Hour = _bool(clock.use12Hour, clockUse12Hour);
            clockTimeFormat = _str(clock.timeFormat, clockTimeFormat);
            clockLetterSpacing = _num(clock.letterSpacing, clockLetterSpacing);
            clockFontSize = Math.max(8, Math.round(_num(clock.fontSize, clockFontSize)));
            clockFontFamily = _str(clock.fontFamily, clockFontFamily);

            mediaAnimate = _bool(media.animate, mediaAnimate);
            const rawAllowedPlayers = mediaCfg.allowedPlayers !== undefined ? mediaCfg.allowedPlayers : media.allowedPlayers;
            mediaAllowedPlayers = _playerList(rawAllowedPlayers, mediaAllowedPlayers);

            const rawCompactAct = _str(island.compactActivity, islandCompactActivity);
            if (rawCompactAct === "antigravity" || rawCompactAct === "media") islandCompactActivity = rawCompactAct;
            islandPeekHoldMs = Math.max(1500, Math.min(10000, Math.round(_num(island.peekHoldMs, islandPeekHoldMs))));
            islandPeekMedia = _bool(island.peekMedia, islandPeekMedia);
            islandPeekAgentSteps = _bool(island.peekAgentSteps, islandPeekAgentSteps);
            islandPeekAgentDone = _bool(island.peekAgentDone, islandPeekAgentDone);
            islandPeekAgentQuestion = _bool(island.peekAgentQuestion, islandPeekAgentQuestion);
            islandExpandedWidth = Math.max(340, Math.min(560, Math.round(_num(island.expandedWidth, islandExpandedWidth))));

            workspacesDynamic = _bool(ws.dynamic, workspacesDynamic);
            workspacesMinCount = Math.max(1, Math.min(12, Math.round(_num(ws.minCount, workspacesMinCount))));
            workspacesMaxCount = Math.max(workspacesMinCount, Math.min(12, Math.round(_num(ws.maxCount, workspacesMaxCount))));

            const validSchemes = [
                "scheme-content", "scheme-expressive", "scheme-fidelity",
                "scheme-fruit-salad", "scheme-monochrome", "scheme-neutral",
                "scheme-rainbow", "scheme-tonal-spot", "scheme-vibrant", "scheme-smart"
            ];
            const rawMode = _str(theme.mode, themeMode);
            if (rawMode === "dark" || rawMode === "light") themeMode = rawMode;
            themeAutoSchedule = _bool(autoSched.enabled, themeAutoSchedule);
            themeLightStart = _timeStr(autoSched.lightStart, themeLightStart);
            themeDarkStart = _timeStr(autoSched.darkStart, themeDarkStart);
            themeDynamicFromAudio = _bool(theme.dynamicFromAudio, themeDynamicFromAudio);
            const rawScheme = _str(theme.schemeType, themeSchemeType);
            if (validSchemes.indexOf(rawScheme) !== -1) themeSchemeType = rawScheme;
            themeApplySystem = _bool(theme.applySystem, themeApplySystem);

            idleAutoLockEnabled = _bool(idle.autoLockEnabled, idleAutoLockEnabled);
            idleLockTimeout = Math.max(30, Math.min(3600, Math.round(_num(idle.lockTimeout, idleLockTimeout))));
            idleLockGraceSec = Math.max(0, Math.min(15, Math.round(_num(idle.lockGraceSec, idleLockGraceSec))));
            idleRespectInhibitors = _bool(idle.respectInhibitors, idleRespectInhibitors);

            revision += 1;
        } catch (e) {
            console.warn("ShellConfig: failed to parse", configPath, e);
        }
    }

    property bool _suppressReload: false

    function setSetting(key, value) {
        if (root[key] === undefined) return;
        if (key === "clockFontSize") value = Math.max(8, Math.round(value));
        else if (key === "workspacesMinCount") {
            value = Math.max(1, Math.min(12, Math.round(value)));
            if (workspacesMaxCount < value) workspacesMaxCount = value;
        } else if (key === "workspacesMaxCount") {
            value = Math.max(workspacesMinCount, Math.min(12, Math.round(value)));
        } else if (key === "themeMode") {
            if (value !== "dark" && value !== "light") return;
        } else if (key === "themeLightStart") {
            value = _timeStr(value, themeLightStart);
        } else if (key === "themeDarkStart") {
            value = _timeStr(value, themeDarkStart);
        } else if (key === "islandCompactActivity") {
            if (value !== "antigravity" && value !== "media") return;
        } else if (key === "islandPeekHoldMs") {
            value = Math.max(1500, Math.min(10000, Math.round(value)));
        } else if (key === "islandExpandedWidth") {
            value = Math.max(340, Math.min(560, Math.round(value)));
        } else if (key === "mediaAllowedPlayers") {
            value = _playerList(value, mediaAllowedPlayers);
        } else if (key === "idleLockTimeout") {
            value = Math.max(30, Math.min(3600, Math.round(value)));
        } else if (key === "idleLockGraceSec") {
            value = Math.max(0, Math.min(15, Math.round(value)));
        }
        root[key] = value;
        revision += 1;
        saveTimer.restart();
    }

    function saveConfig() {
        saveTimer.stop();
        const payload = JSON.stringify({
            _info: "Material Glass shell configuration (hot-reloads live on save).",
            topBar: {
                clock: {
                    showDate: clockShowDate,
                    dateFormat: clockDateFormat,
                    showSeconds: clockShowSeconds,
                    use12Hour: clockUse12Hour,
                    timeFormat: clockTimeFormat,
                    letterSpacing: Math.round(clockLetterSpacing * 100) / 100,
                    fontSize: clockFontSize,
                    fontFamily: clockFontFamily
                },
                media: {
                    animate: mediaAnimate
                },
                island: {
                    compactActivity: islandCompactActivity,
                    peekHoldMs: islandPeekHoldMs,
                    peekMedia: islandPeekMedia,
                    peekAgentSteps: islandPeekAgentSteps,
                    peekAgentDone: islandPeekAgentDone,
                    peekAgentQuestion: islandPeekAgentQuestion,
                    expandedWidth: islandExpandedWidth
                }
            },
            media: {
                allowedPlayers: mediaAllowedPlayers
            },
            workspaces: {
                dynamic: workspacesDynamic,
                minCount: workspacesMinCount,
                maxCount: workspacesMaxCount
            },
            theme: {
                mode: themeMode,
                autoSchedule: {
                    enabled: themeAutoSchedule,
                    lightStart: themeLightStart,
                    darkStart: themeDarkStart
                },
                dynamicFromAudio: themeDynamicFromAudio,
                schemeType: themeSchemeType,
                applySystem: themeApplySystem
            },
            idle: {
                autoLockEnabled: idleAutoLockEnabled,
                lockTimeout: idleLockTimeout,
                lockGraceSec: idleLockGraceSec,
                respectInhibitors: idleRespectInhibitors
            }
        }, null, 2) + "\n";
        _suppressReload = true;
        suppressResetTimer.restart();
        configSaver.command = ["python3", "-c",
            "import os, sys\n" +
            "p = os.path.realpath(sys.argv[1])\n" +
            "os.makedirs(os.path.dirname(p), exist_ok=True)\n" +
            "tmp = p + '.tmp'\n" +
            "with open(tmp, 'w', encoding='utf-8') as f: f.write(sys.argv[2])\n" +
            "os.replace(tmp, p)",
            configPath, payload];
        configSaver.running = true;
    }

    Timer {
        id: saveTimer
        interval: 220
        onTriggered: root.saveConfig()
    }

    Timer {
        id: suppressResetTimer
        interval: 400
        onTriggered: root._suppressReload = false
    }

    Process {
        id: configSaver
    }

    FileView {
        id: configFile
        path: root.configPath
        watchChanges: true
        preload: true
        onLoaded: {
            const raw = text();
            if (raw && raw.trim().length > 0) root.applyConfigText(raw);
            else exampleConfigFile.reload();
        }
        onLoadFailed: exampleConfigFile.reload()
        onFileChanged: {
            if (!root._suppressReload) reloadTimer.restart();
        }
    }

    FileView {
        id: exampleConfigFile
        path: root.exampleConfigPath
        preload: false
        onLoaded: {
            const raw = text();
            if (raw && raw.trim().length > 0) root.applyConfigText(raw);
            else repoExampleConfigFile.reload();
        }
        onLoadFailed: repoExampleConfigFile.reload()
    }

    FileView {
        id: repoExampleConfigFile
        path: root.repoExampleConfigPath
        preload: false
        onLoaded: root.applyConfigText(text())
    }

    Timer {
        id: reloadTimer
        interval: 60
        onTriggered: configFile.reload()
    }
}
