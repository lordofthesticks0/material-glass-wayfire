pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Connected displays from `wf-displays status`
    property var displays: []
    // "single" | "extend" | "mirror" | "builtin-only" | "external-only"
    property string activeMode: "single"
    // "right" | "left" | "above" | "below"
    property string extendSide: "right"
    property string primaryOutput: ""
    property int externalCount: 0
    property bool busy: false
    property string errorMessage: ""
    property bool loaded: false

    readonly property bool hasExternal: externalCount > 0
    readonly property int displayCount: displays.length
    readonly property int _screenCount: Quickshell.screens.length

    readonly property string effectiveMode: hasExternal ? activeMode : "builtin-only"

    readonly property string modeLabel: {
        if (!hasExternal) return "Built-in Only";
        if (activeMode === "extend") return "Extend";
        if (activeMode === "mirror") return "Mirror";
        if (activeMode === "external-only") return "External Only";
        return "Built-in Only";
    }

    readonly property string shortModeLabel: {
        if (!hasExternal) return "Displays";
        if (activeMode === "extend") return "Extend · " + displayCount;
        if (activeMode === "mirror") return "Mirror · " + displayCount;
        if (activeMode === "external-only") return "External";
        return "Built-in";
    }

    readonly property string modeIcon: {
        if (!hasExternal) return "monitor";
        if (activeMode === "mirror") return "cast_connected";
        if (activeMode === "external-only") return "desktop_windows";
        if (activeMode === "builtin-only") return "laptop_mac";
        return "devices";
    }

    readonly property string _binPath: ShellState.homeDir + "/.local/bin/wf-displays"

    function _applyPayload(rawText, isAction) {
        const s = (rawText || "").trim();
        if (s === "") return;
        try {
            const data = JSON.parse(s);
            if (!data || typeof data !== "object") return;
            if (data.ok === false) {
                root.errorMessage = String(data.error || "Display change failed");
                errorClearTimer.restart();
                return;
            }
            root.errorMessage = "";
            if (Array.isArray(data.displays)) root.displays = data.displays;
            if (typeof data.mode === "string") root.activeMode = data.mode;
            if (typeof data.extendSide === "string") root.extendSide = data.extendSide;
            if (typeof data.primaryOutput === "string") root.primaryOutput = data.primaryOutput;
            if (typeof data.externalCount === "number") root.externalCount = data.externalCount;
            root.loaded = true;
            if (isAction) {
                postApplyRefresh.restart();
            }
        } catch (e) {}
    }

    function refresh() {
        if (statusProc.running) return;
        statusProc.command = [root._binPath, "status"];
        statusProc.running = true;
    }

    function applyMode(mode, side) {
        if (!mode || root.busy) return;
        if ((mode === "mirror" || mode === "external-only") && !root.hasExternal) {
            root.errorMessage = "Connect an external display first";
            errorClearTimer.restart();
            return;
        }
        const cmd = [root._binPath, "apply", mode];
        if (side && side !== "") {
            cmd.push("--side", side);
        }
        root.busy = true;
        root.errorMessage = "";
        applyProc.command = cmd;
        applyProc.running = true;
    }

    function setExtendSide(side) {
        if (!side || root.busy) return;
        root.extendSide = side;
        if (root.hasExternal) {
            applyMode("extend", side);
        }
    }

    function setScale(outputName, scaleVal) {
        if (!outputName || root.busy) return;
        root.busy = true;
        root.errorMessage = "";
        applyProc.command = [root._binPath, "set-scale", String(outputName), String(scaleVal)];
        applyProc.running = true;
    }

    function setPositions(posMap) {
        if (!posMap || root.busy) return;
        const payload = JSON.stringify(posMap);
        if (!payload || payload === "{}") return;
        root.busy = true;
        root.errorMessage = "";
        applyProc.command = [root._binPath, "set-positions", payload];
        applyProc.running = true;
    }

    Component.onCompleted: refresh()

    // Re-query automatically on monitor hotplug / unplug
    on_ScreenCountChanged: hotplugDebounce.restart()

    Connections {
        target: ShellState
        function onActivePopoverChanged() {
            if (ShellState.activePopover === "displays" || ShellState.activePopover === "control") {
                root.refresh();
            }
        }
    }

    Timer {
        id: hotplugDebounce
        interval: 220
        repeat: false
        onTriggered: root.refresh()
    }

    Timer {
        id: postApplyRefresh
        interval: 320
        repeat: false
        onTriggered: root.refresh()
    }

    Timer {
        id: errorClearTimer
        interval: 3200
        repeat: false
        onTriggered: root.errorMessage = ""
    }

    Process {
        id: statusProc
        stdout: StdioCollector {
            onStreamFinished: root._applyPayload(text, false)
        }
    }

    Process {
        id: applyProc
        onExited: root.busy = false
        stdout: StdioCollector {
            onStreamFinished: root._applyPayload(text, true)
        }
    }
}
