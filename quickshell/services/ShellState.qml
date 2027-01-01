pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Mutually exclusive popover state: "", "island", "system", "weather", "calendar", "notifications", "control", "spotlight", "clipboard", "dockmenu", "settings", "power", "screenshare", "displays"
    property string activePopover: ""
    property string powerAction: ""          // "" | "shutdown" | "reboot"
    property int powerCountdownSec: 5
    property double powerCountdownDeadlineMs: 0
    readonly property int powerCountdownTotalMs: 5000
    property string screenShareRequestId: ""
    property string screenShareReplyPath: ""
    property var screenShareItems: []
    property var dockMenuData: null
    property real dockMenuAnchorX: 0
    property real weatherAnchorX: 112
    property bool widgetsVisible: true
    property bool dnd: false
    property bool caffeine: false
    property bool wobblyEnabled: true

    // Liquid Glass & Dock preferences (persisted in settings.json)
    property bool liquidGlassEnabled: true
    property bool dockAutoHide: true

    // Persistent Dock pinned applications (persisted in pinned-apps.json)
    property var pinnedApps: defaultPinnedApps()

    // Wallpapers (per theme mode; activeThemeMode is synced by Theme.qml to avoid circular imports)
    property string activeThemeMode: "dark"
    property string darkWallpaper: ""
    property string lightWallpaper: ""
    property string currentWallpaper: ""
    property var wallpapers: []

    // OSD HUD
    property bool osdVisible: false
    property string osdIcon: "volume_up"
    property string osdLabel: "Volume"
    property real osdValue: 0.5
    property bool osdMuted: false
    property string osdText: ""
    property bool osdShowBar: true

    readonly property string homeDir: Quickshell.env("HOME") || "/home/lordofthesticks"
    readonly property string stateDir: homeDir + "/.local/state/material-glass"
    readonly property string pinnedPath: stateDir + "/pinned-apps.json"
    readonly property string settingsPath: stateDir + "/settings.json"
    readonly property string wallpaperStatePath: stateDir + "/wallpaper"
    readonly property string darkWallpaperStatePath: stateDir + "/wallpaper-dark"
    readonly property string lightWallpaperStatePath: stateDir + "/wallpaper-light"

    function defaultPinnedApps() {
        const h = Quickshell.env("HOME") || "/home/lordofthesticks";
        return [
            { id: "org.gnome.Nautilus", label: "Files", icon: "org.gnome.Nautilus", fallbackCmd: ["nautilus"] },
            { id: "helium", label: "Helium", icon: "helium", fallbackCmd: ["gtk-launch", "helium.desktop"] },
            { id: "kitty", label: "Kitty", icon: "kitty", fallbackCmd: ["kitty"] },
            { id: "dev.zed.Zed", label: "Zed", icon: h + "/.local/zed.app/share/icons/hicolor/512x512/apps/zed.png", fallbackCmd: ["gtk-launch", "dev.zed.Zed.desktop"] },
            { id: "antigravity", label: "Antigravity", icon: "antigravity", fallbackCmd: ["gtk-launch", "antigravity.desktop"] },
            { id: "vesktop", label: "Vesktop", icon: h + "/AppImages/.icons/vesktop", fallbackCmd: ["gtk-launch", "vesktop.desktop"] },
            { id: "yt_music", label: "YT Music", icon: h + "/AppImages/.icons/yt_music", fallbackCmd: ["gtk-launch", "yt_music.desktop"] },
            { id: "org.gnome.Settings", label: "Settings", icon: "org.gnome.Settings", fallbackCmd: ["gnome-control-center"] }
        ];
    }

    function _normId(s) {
        return (s || "").toLowerCase().trim();
    }

    function isPinned(appId) {
        const target = _normId(appId);
        if (target === "") return false;
        for (let i = 0; i < pinnedApps.length; i++) {
            const pid = _normId(pinnedApps[i].id);
            if (pid === target || target.indexOf(pid) !== -1 || pid.indexOf(target) !== -1) {
                return true;
            }
        }
        return false;
    }

    function pinApp(appId, label, icon, fallbackCmd) {
        if (!appId || appId === "" || isPinned(appId)) return;
        const next = pinnedApps.slice();
        next.push({
            id: appId,
            label: label && label !== "" ? label : appId,
            icon: icon || appId,
            fallbackCmd: (Array.isArray(fallbackCmd) && fallbackCmd.length > 0) ? fallbackCmd : [appId]
        });
        pinnedApps = next;
        savePinnedApps();
    }

    function unpinApp(appId) {
        const target = _normId(appId);
        if (target === "") return;
        const next = pinnedApps.filter(item => {
            const pid = _normId(item.id);
            return pid !== target && target.indexOf(pid) === -1 && pid.indexOf(target) === -1;
        });
        pinnedApps = next;
        savePinnedApps();
    }

    function movePinnedApp(index, delta) {
        const targetIdx = index + delta;
        if (index < 0 || index >= pinnedApps.length || targetIdx < 0 || targetIdx >= pinnedApps.length) return;
        const next = pinnedApps.slice();
        const tmp = next[index];
        next[index] = next[targetIdx];
        next[targetIdx] = tmp;
        pinnedApps = next;
        savePinnedApps();
    }

    function resetPinnedApps() {
        pinnedApps = defaultPinnedApps();
        savePinnedApps();
    }

    function savePinnedApps() {
        pinnedSaver.command = ["python3", "-c",
            "import os, sys; p=sys.argv[1]; os.makedirs(os.path.dirname(p), exist_ok=True); open(p,'w').write(sys.argv[2])",
            pinnedPath, JSON.stringify(pinnedApps, null, 2)];
        pinnedSaver.running = true;
    }

    function saveSettings() {
        const payload = JSON.stringify({
            liquidGlassEnabled: liquidGlassEnabled,
            dockAutoHide: dockAutoHide
        }, null, 2);
        settingsSaver.command = ["python3", "-c",
            "import os, sys; p=sys.argv[1]; os.makedirs(os.path.dirname(p), exist_ok=True); open(p,'w').write(sys.argv[2])",
            settingsPath, payload];
        settingsSaver.running = true;
    }

    function toggleDockAutoHide() {
        dockAutoHide = !dockAutoHide;
        saveSettings();
    }

    function toggleLiquidGlass() {
        liquidGlassEnabled = !liquidGlassEnabled;
        saveSettings();
    }

    function togglePopover(name) {
        activePopover = (activePopover === name) ? "" : name;
    }

    function openWeatherPopover(anchorX) {
        if (typeof anchorX === "number" && isFinite(anchorX) && anchorX > 0) {
            weatherAnchorX = anchorX;
        }
        togglePopover("weather");
    }

    function openDockMenu(data, anchorX) {
        dockMenuData = data;
        dockMenuAnchorX = anchorX;
        activePopover = "dockmenu";
    }

    function closePopovers() {
        if (powerAction !== "") {
            cancelPowerAction();
            return;
        }
        if (activePopover === "screenshare" || screenShareReplyPath !== "") {
            cancelScreenShare("");
            return;
        }
        activePopover = "";
    }

    function _writeScreenShareReply(replyPath, accepted, raw) {
        if (!replyPath || replyPath === "") return;
        Quickshell.execDetached([
            "python3", "-c",
            "import json, os, sys\n" +
            "p = sys.argv[1]\n" +
            "if not os.path.isdir(os.path.dirname(p)): sys.exit(0)\n" +
            "tmp = p + '.tmp'\n" +
            "with open(tmp, 'w', encoding='utf-8') as f:\n" +
            "    json.dump({'accepted': sys.argv[2] == '1', 'raw': sys.argv[3]}, f)\n" +
            "os.replace(tmp, p)",
            replyPath,
            accepted ? "1" : "0",
            raw || ""
        ]);
    }

    function openScreenSharePicker(payloadJson) {
        if (!payloadJson || payloadJson === "") return;
        let req = null;
        try {
            req = JSON.parse(payloadJson);
        } catch (e) {
            return;
        }
        if (!req || !Array.isArray(req.items) || req.items.length === 0) return;
        if (screenShareReplyPath !== "") {
            const oldReply = screenShareReplyPath;
            screenShareReplyPath = "";
            screenShareRequestId = "";
            _writeScreenShareReply(oldReply, false, "");
        }
        screenShareRequestId = String(req.requestId || "");
        screenShareReplyPath = String(req.replyPath || "");
        screenShareItems = req.items;
        activePopover = "screenshare";
    }

    function selectScreenShare(raw) {
        const replyPath = screenShareReplyPath;
        screenShareReplyPath = "";
        screenShareRequestId = "";
        if (activePopover === "screenshare") {
            activePopover = "";
        }
        _writeScreenShareReply(replyPath, true, raw || "");
    }

    function cancelScreenShare(expectedRequestId) {
        if (expectedRequestId && expectedRequestId !== "" && screenShareRequestId !== "" && expectedRequestId !== screenShareRequestId) {
            return;
        }
        const replyPath = screenShareReplyPath;
        screenShareReplyPath = "";
        screenShareRequestId = "";
        if (activePopover === "screenshare") {
            activePopover = "";
        }
        _writeScreenShareReply(replyPath, false, "");
    }

    function requestPowerAction(action) {
        if (action !== "shutdown" && action !== "reboot") return;
        powerAction = action;
        powerCountdownSec = 5;
        powerCountdownDeadlineMs = Date.now() + powerCountdownTotalMs;
        activePopover = "power";
        powerCountdownTimer.restart();
    }

    function cancelPowerAction() {
        powerCountdownTimer.stop();
        powerAction = "";
        powerCountdownDeadlineMs = 0;
        if (activePopover === "power") {
            activePopover = "";
        }
    }

    function executePowerActionNow() {
        const act = powerAction;
        if (act === "") return;
        powerCountdownTimer.stop();
        powerAction = "";
        powerCountdownDeadlineMs = 0;
        if (activePopover === "power") {
            activePopover = "";
        }
        Quickshell.execDetached(act === "reboot" ? ["systemctl", "reboot"] : ["systemctl", "poweroff"]);
    }

    function showOsd(icon, label, value, muted, textOverride, showBar) {
        osdIcon = icon;
        osdLabel = label;
        osdValue = Math.max(0, Math.min(1, value));
        osdMuted = !!muted;
        osdText = (typeof textOverride === "string") ? textOverride : "";
        osdShowBar = (showBar === undefined) ? true : !!showBar;
        osdVisible = true;
        osdHideTimer.restart();
    }

    function _syncCurrentWallpaper() {
        const next = (activeThemeMode === "light")
            ? (lightWallpaper !== "" ? lightWallpaper : darkWallpaper)
            : (darkWallpaper !== "" ? darkWallpaper : lightWallpaper);
        if (next !== currentWallpaper) {
            currentWallpaper = next;
        }
    }

    function syncActiveWallpaperState() {
        if (currentWallpaper === "") return;
        wpSetter.command = [homeDir + "/.local/bin/wf-wallpaper", "set", "--mode", activeThemeMode, "--state-only", currentWallpaper];
        wpSetter.running = true;
    }

    function setWallpaper(path, mode) {
        if (!path || path === "") return;
        const targetMode = (mode === "light" || mode === "dark") ? mode : activeThemeMode;
        if (targetMode === "light") {
            lightWallpaper = path;
        } else {
            darkWallpaper = path;
        }
        _syncCurrentWallpaper();
        wpSetter.command = [homeDir + "/.local/bin/wf-wallpaper", "set", "--mode", targetMode, "--state-only", path];
        wpSetter.running = true;
    }

    onActiveThemeModeChanged: {
        _syncCurrentWallpaper();
        wpActiveMirror.command = ["sh", "-c", "mkdir -p \"$1\" && printf '%s' \"$3\" > \"$1/wallpaper-$2\" && printf '%s' \"$3\" > \"$1/wallpaper\"", "_", stateDir, activeThemeMode, currentWallpaper];
        if (currentWallpaper !== "") wpActiveMirror.running = true;
    }
    onDarkWallpaperChanged: _syncCurrentWallpaper()
    onLightWallpaperChanged: _syncCurrentWallpaper()

    function refreshWallpapers() {
        wpScanner.running = true;
    }

    function toggleWobbly() {
        wobblyEnabled = !wobblyEnabled;
        wobblyToggleProc.command = ["python3", "-c",
            "import os, re; p=os.path.expanduser('~/.config/wayfire.ini'); s=open(p).read(); " +
            "enable=" + (wobblyEnabled ? "True" : "False") + "; " +
            "m=re.search(r'(plugins\\s*=.*?)(\\n\\n|\\n\\[)', s, re.S); " +
            "block=m.group(1); " +
            "has='wobbly' in block; " +
            "new_block=(block.rstrip() + ' \\\\\\n    wobbly') if (enable and not has) else (re.sub(r'\\s*\\\\?\\s*wobbly\\b', '', block) if not enable else block); " +
            "open(p,'w').write(s[:m.start(1)] + new_block + s[m.end(1):])"
        ];
        wobblyToggleProc.running = true;
    }

    onActivePopoverChanged: {
        if (activePopover !== "power" && powerAction !== "") {
            powerCountdownTimer.stop();
            powerAction = "";
            powerCountdownDeadlineMs = 0;
        }
        if (activePopover !== "screenshare" && screenShareReplyPath !== "") {
            const replyPath = screenShareReplyPath;
            screenShareReplyPath = "";
            screenShareRequestId = "";
            _writeScreenShareReply(replyPath, false, "");
        }
        if (activePopover === "settings" && wallpapers.length === 0) {
            refreshWallpapers();
        }
    }

    Timer {
        id: powerCountdownTimer
        interval: 100
        repeat: true
        onTriggered: {
            if (root.powerAction === "") {
                stop();
                return;
            }
            const remaining = root.powerCountdownDeadlineMs - Date.now();
            if (remaining <= 0) {
                root.executePowerActionNow();
                return;
            }
            root.powerCountdownSec = Math.max(1, Math.ceil(remaining / 1000));
        }
    }

    Timer {
        id: osdHideTimer
        interval: 1700
        onTriggered: root.osdVisible = false
    }

    // Native FileView startup hydration (zero startup python3/bash forks)
    FileView {
        id: pinnedFile
        path: root.pinnedPath
        preload: true
        onLoaded: {
            const raw = text().trim();
            if (raw.length > 0) {
                try {
                    const arr = JSON.parse(raw);
                    if (Array.isArray(arr)) root.pinnedApps = arr;
                } catch (e) {}
            }
        }
    }

    FileView {
        id: settingsFile
        path: root.settingsPath
        preload: true
        onLoaded: {
            const raw = text().trim();
            if (raw.length > 0) {
                try {
                    const obj = JSON.parse(raw);
                    if (typeof obj.liquidGlassEnabled === "boolean") root.liquidGlassEnabled = obj.liquidGlassEnabled;
                    if (typeof obj.dockAutoHide === "boolean") root.dockAutoHide = obj.dockAutoHide;
                } catch (e) {}
            }
        }
    }

    FileView {
        id: darkWpStateFile
        path: root.darkWallpaperStatePath
        preload: true
        onLoaded: {
            const p = text().trim();
            if (p.length > 0) {
                root.darkWallpaper = p;
            } else {
                legacyWpStateFile.reload();
            }
        }
        onLoadFailed: legacyWpStateFile.reload()
    }

    FileView {
        id: legacyWpStateFile
        path: root.wallpaperStatePath
        preload: false
        onLoaded: {
            const p = text().trim();
            if (p.length > 0) {
                root.darkWallpaper = p;
            } else {
                darkWpCurrentProc.running = true;
            }
        }
        onLoadFailed: darkWpCurrentProc.running = true
    }

    FileView {
        id: lightWpStateFile
        path: root.lightWallpaperStatePath
        preload: true
        onLoaded: {
            const p = text().trim();
            if (p.length > 0) {
                root.lightWallpaper = p;
            } else {
                lightWpCurrentProc.running = true;
            }
        }
        onLoadFailed: lightWpCurrentProc.running = true
    }

    Process {
        id: pinnedSaver
    }

    Process {
        id: settingsSaver
    }

    // Fallback only if per-mode wallpaper state files are absent or empty
    Process {
        id: darkWpCurrentProc
        command: [root.homeDir + "/.local/bin/wf-wallpaper", "current", "dark"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim();
                if (p.length > 0) root.darkWallpaper = p;
            }
        }
    }

    Process {
        id: lightWpCurrentProc
        command: [root.homeDir + "/.local/bin/wf-wallpaper", "current", "light"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim();
                if (p.length > 0) root.lightWallpaper = p;
            }
        }
    }

    // Lazy-scanned on first Settings open or explicit refreshWallpapers()
    Process {
        id: wpScanner
        command: ["python3", "-c",
            "import os, json\n" +
            "dirs = [os.path.expanduser('~/Pictures/Wallpapers'), os.path.expanduser('~/.local/share/backgrounds'), '/usr/share/backgrounds/gnome']\n" +
            "exts = ('.png', '.jpg', '.jpeg', '.webp')\n" +
            "out = []\n" +
            "for d in dirs:\n" +
            "  if not os.path.isdir(d): continue\n" +
            "  for f in sorted(os.listdir(d)):\n" +
            "    if f.lower().endswith(exts):\n" +
            "      full = os.path.join(d, f)\n" +
            "      if os.path.isfile(full) and full not in out: out.append(full)\n" +
            "print(json.dumps(out[:16]))"
        ]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(text.trim());
                    if (Array.isArray(arr)) root.wallpapers = arr;
                } catch (e) {}
            }
        }
    }

    Process {
        id: wpSetter
    }

    Process {
        id: wpActiveMirror
    }

    Process {
        id: wobblyToggleProc
    }
}
