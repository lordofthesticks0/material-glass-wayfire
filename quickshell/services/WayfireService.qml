pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string ipcBin: (Quickshell.env("HOME") || "/home/lordofthesticks") + "/.local/bin/wf-ipc"

    property bool connected: false
    property int currentX: 0
    property int currentY: 0
    property int gridWidth: 4
    property int gridHeight: 1
    property var workspaces: [
        { x: 0, y: 0, index: 1, active: true, count: 0 },
        { x: 1, y: 0, index: 2, active: false, count: 0 },
        { x: 2, y: 0, index: 3, active: false, count: 0 },
        { x: 3, y: 0, index: 4, active: false, count: 0 }
    ]
    property var focusedView: null
    property string focusedAppName: "Desktop"
    property string focusedTitle: ""
    property var views: []

    function prettyAppName(appId, title) {
        if (!appId || appId === "") return title && title !== "" ? title : "Desktop";
        const map = {
            "kitty": "Kitty",
            "foot": "Foot",
            "org.gnome.Ptyxis": "Terminal",
            "org.gnome.Nautilus": "Files",
            "helium": "Helium",
            "google-chrome": "Chrome",
            "firefox": "Firefox",
            "dev.zed.Zed": "Zed",
            "antigravity": "Antigravity",
            "vesktop": "Vesktop",
            "discord": "Discord",
            "steam": "Steam",
            "org.gnome.Settings": "Settings",
            "org.gnome.Calendar": "Calendar",
            "org.gnome.Calculator": "Calculator",
            "com.obsproject.Studio": "OBS Studio",
            "wcm": "Wayfire Settings"
        };
        if (map[appId]) return map[appId];
        const entry = DesktopEntries.heuristicLookup(appId);
        if (entry && entry.name) return entry.name;
        const parts = appId.split(".");
        const raw = parts[parts.length - 1];
        return raw.charAt(0).toUpperCase() + raw.slice(1);
    }

    function applyState(rawLine) {
        if (!rawLine || rawLine.trim() === "") return;
        try {
            const st = JSON.parse(rawLine);
            connected = !!st.connected;
            if (typeof st.x === "number") currentX = st.x;
            if (typeof st.y === "number") currentY = st.y;
            if (typeof st.width === "number") gridWidth = st.width;
            if (typeof st.height === "number") gridHeight = st.height;
            if (Array.isArray(st.workspaces) && st.workspaces.length > 0) {
                workspaces = st.workspaces;
            }
            if (Array.isArray(st.views)) {
                views = st.views;
            }
            focusedView = st.focused || null;
            if (focusedView) {
                focusedAppName = prettyAppName(focusedView.app_id, focusedView.title);
                focusedTitle = focusedView.title || "";
            } else {
                focusedAppName = "Desktop";
                focusedTitle = "";
            }
        } catch (e) {}
    }

    function switchWorkspace(x, y) {
        const tx = Math.max(0, Math.min(gridWidth - 1, x));
        const ty = Math.max(0, Math.min(gridHeight - 1, y || 0));
        Quickshell.execDetached([ipcBin, "ws", String(tx), String(ty)]);
    }

    function stepWorkspace(delta) {
        switchWorkspace(currentX + delta, currentY);
    }

    function toggleExpo() {
        ShellState.closePopovers();
        Quickshell.execDetached([ipcBin, "expo"]);
    }

    function toggleScale() {
        ShellState.closePopovers();
        Quickshell.execDetached([ipcBin, "scale"]);
    }

    function toggleScaleAll() {
        ShellState.closePopovers();
        Quickshell.execDetached([ipcBin, "scale-all"]);
    }

    function focusView(id) {
        Quickshell.execDetached([ipcBin, "focus", String(id)]);
    }

    function closeView(id) {
        Quickshell.execDetached([ipcBin, "close", String(id)]);
    }

    Process {
        id: watchProc
        command: [root.ipcBin, "watch"]
        running: true
        stdout: SplitParser {
            onRead: data => root.applyState(data)
        }
        onExited: reconnectTimer.restart()
    }

    Timer {
        id: reconnectTimer
        interval: 2500
        onTriggered: watchProc.running = true
    }
}
