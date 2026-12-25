pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Mutually exclusive popover state: "", "system", "calendar", "control", "spotlight", "dockmenu"
    property string activePopover: ""
    property var dockMenuData: null
    property real dockMenuAnchorX: 0
    property bool widgetsVisible: true
    property bool dnd: false
    property bool caffeine: false
    property bool wobblyEnabled: true

    // Liquid Glass & Dock preferences (persisted in settings.json)
    property bool liquidGlassEnabled: true
    property bool dockAutoHide: true

    // Persistent Dock pinned applications (persisted in pinned-apps.json)
    property var pinnedApps: defaultPinnedApps()

    // Wallpapers
    property string currentWallpaper: ""
    property var wallpapers: []

    // OSD HUD
    property bool osdVisible: false
    property string osdIcon: "volume_up"
    property string osdLabel: "Volume"
    property real osdValue: 0.5
    property bool osdMuted: false

    // Persistent scratchpad note
    property string noteText: ""

    readonly property string homeDir: Quickshell.env("HOME") || "/home/lordofthesticks"
    readonly property string stateDir: homeDir + "/.local/state/material-glass"
    readonly property string notePath: stateDir + "/notes.txt"
    readonly property string pinnedPath: stateDir + "/pinned-apps.json"
    readonly property string settingsPath: stateDir + "/settings.json"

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

    function openDockMenu(data, anchorX) {
        dockMenuData = data;
        dockMenuAnchorX = anchorX;
        activePopover = "dockmenu";
    }

    function closePopovers() {
        activePopover = "";
    }

    function showOsd(icon, label, value, muted) {
        osdIcon = icon;
        osdLabel = label;
        osdValue = Math.max(0, Math.min(1, value));
        osdMuted = !!muted;
        osdVisible = true;
        osdHideTimer.restart();
    }

    function setWallpaper(path) {
        if (!path || path === "") return;
        currentWallpaper = path;
        wpSetter.command = [homeDir + "/.local/bin/wf-wallpaper", path];
        wpSetter.running = true;
    }

    function refreshWallpapers() {
        wpScanner.running = true;
    }

    function saveNote(text) {
        noteText = text;
        noteSaver.command = ["python3", "-c",
            "import os, sys; p=sys.argv[1]; os.makedirs(os.path.dirname(p), exist_ok=True); open(p,'w').write(sys.argv[2])",
            notePath, text];
        noteSaver.running = true;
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

    Timer {
        id: osdHideTimer
        interval: 1700
        onTriggered: root.osdVisible = false
    }

    Process {
        id: pinnedLoader
        command: ["python3", "-c",
            "import os, sys; p=sys.argv[1]\n" +
            "if os.path.isfile(p): print(open(p).read(), end='')",
            root.pinnedPath]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (raw.length > 0) {
                    try {
                        const arr = JSON.parse(raw);
                        if (Array.isArray(arr)) root.pinnedApps = arr;
                    } catch (e) {}
                }
            }
        }
    }

    Process {
        id: settingsLoader
        command: ["python3", "-c",
            "import os, sys; p=sys.argv[1]\n" +
            "if os.path.isfile(p): print(open(p).read(), end='')",
            root.settingsPath]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (raw.length > 0) {
                    try {
                        const obj = JSON.parse(raw);
                        if (typeof obj.liquidGlassEnabled === "boolean") root.liquidGlassEnabled = obj.liquidGlassEnabled;
                        if (typeof obj.dockAutoHide === "boolean") root.dockAutoHide = obj.dockAutoHide;
                    } catch (e) {}
                }
            }
        }
    }

    Process {
        id: pinnedSaver
    }

    Process {
        id: settingsSaver
    }

    Process {
        id: wpCurrentProc
        command: [root.homeDir + "/.local/bin/wf-wallpaper", "current"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim();
                if (p.length > 0) root.currentWallpaper = p;
            }
        }
    }

    Process {
        id: wpScanner
        command: ["python3", "-c",
            "import os, glob, json\n" +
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
        running: true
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
        id: noteLoader
        command: ["python3", "-c",
            "import os, sys; p=sys.argv[1]\n" +
            "if os.path.isfile(p): print(open(p).read(), end='')\n" +
            "else: print('• Super + Space → Spotlight\\n• Super + A → Mission Control\\n• Super + W → Toggle Widgets\\n• 3-finger swipe → Switch Spaces\\n• 3-finger swipe down → All Windows', end='')",
            root.notePath]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.noteText = text
        }
    }

    Process {
        id: noteSaver
    }

    Process {
        id: wobblyToggleProc
    }
}
