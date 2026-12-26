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
    property int gridWidth: 2
    property int gridHeight: 1
    property var workspaces: [
        { x: 0, y: 0, index: 1, active: true, count: 0 },
        { x: 1, y: 0, index: 2, active: false, count: 0 }
    ]
    property var focusedView: null
    property string focusedAppName: "Desktop"
    property string focusedTitle: ""
    property var views: []

    property int _pendingVwidth: -1
    property string _lastWsSignature: ""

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
            const wsSig = currentX + "|" + gridWidth + "|" + gridHeight + "|" +
                workspaces.map(w => (w.count || 0)).join(",");
            if (wsSig !== _lastWsSignature) {
                _lastWsSignature = wsSig;
                reconcileDynamicWorkspaces();
            }
        } catch (e) {}
    }

    // GNOME-style dynamic horizontal workspaces:
    // - Defaults to minCount (2) workspaces: [WS 0, WS 1].
    // - Sliding right into the last workspace adds a new empty workspace to the right
    //   so vswipe/vswitch can always keep sliding right smoothly (up to maxCount).
    // - Sliding left trims empty trailing workspaces to the right while keeping
    //   at least 1 workspace to the right of currentX and never closing an occupied workspace.
    function reconcileDynamicWorkspaces() {
        if (!connected || !ShellConfig.workspacesDynamic || gridHeight !== 1) return;

        const minW = Math.max(1, ShellConfig.workspacesMinCount);
        const maxW = Math.max(minW, ShellConfig.workspacesMaxCount);

        let highestOccupied = -1;
        for (let i = 0; i < workspaces.length; i++) {
            const w = workspaces[i];
            if ((w.count || 0) > 0 && w.x > highestOccupied) {
                highestOccupied = w.x;
            }
        }

        const desired = Math.max(minW, Math.min(maxW, Math.max(currentX + 2, highestOccupied + 1)));
        if (desired === gridWidth) {
            _pendingVwidth = -1;
            vwidthTimer.stop();
            return;
        }

        _pendingVwidth = desired;
        // Wait just past Wayfire's 240-260ms vswipe/vswitch slide animation before
        // resizing the workspace grid so transitions never stutter.
        vwidthTimer.interval = (desired > gridWidth) ? 270 : 320;
        vwidthTimer.restart();
    }

    function _sendCmd(line, fallbackArgs) {
        if (watchProc.running && connected) {
            watchProc.write(line + "\n");
        } else {
            Quickshell.execDetached([ipcBin].concat(fallbackArgs));
        }
    }

    function switchWorkspace(x, y) {
        const tx = Math.max(0, Math.min(gridWidth - 1, x));
        const ty = Math.max(0, Math.min(gridHeight - 1, y || 0));
        _sendCmd("ws " + tx + " " + ty, ["ws", String(tx), String(ty)]);
    }

    function stepWorkspace(delta) {
        switchWorkspace(currentX + delta, currentY);
    }

    function toggleExpo() {
        ShellState.closePopovers();
        _sendCmd("expo", ["expo"]);
    }

    function toggleOverview() {
        ShellState.closePopovers();
        _sendCmd("overview", ["overview"]);
    }

    function toggleScale() {
        ShellState.closePopovers();
        _sendCmd("scale", ["scale"]);
    }

    function toggleScaleAll() {
        ShellState.closePopovers();
        _sendCmd("scale-all", ["scale-all"]);
    }

    function focusView(id) {
        _sendCmd("focus " + id, ["focus", String(id)]);
    }

    function closeView(id) {
        _sendCmd("close " + id, ["close", String(id)]);
    }

    Connections {
        target: ShellConfig
        function onRevisionChanged() {
            root.reconcileDynamicWorkspaces();
        }
    }

    Timer {
        id: vwidthTimer
        interval: 320
        onTriggered: {
            if (root._pendingVwidth < 1 || root._pendingVwidth === root.gridWidth) return;
            if (watchProc.running && root.connected) {
                watchProc.write("vwidth " + root._pendingVwidth + "\n");
                return;
            }
            if (vwidthProc.running) {
                vwidthTimer.interval = 80;
                vwidthTimer.restart();
                return;
            }
            vwidthProc.command = [root.ipcBin, "vwidth", String(root._pendingVwidth)];
            vwidthProc.running = true;
        }
    }

    Process {
        id: vwidthProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (raw.length > 0) root.applyState(raw);
            }
        }
    }

    Process {
        id: watchProc
        stdinEnabled: true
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
