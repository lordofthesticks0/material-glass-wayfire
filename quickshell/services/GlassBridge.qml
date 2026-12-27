pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Persistent UNIX domain socket client to the Wayfire `mg-glass` plugin
// ($XDG_RUNTIME_DIR/mg-glass.sock). Batches dirty GlassCard descriptor updates
// per frame (zero process spawns) and exposes `connected` so GlassCard / modules
// automatically fall back to local Qt6 ShaderEffect + LiquidGlassBackdrop whenever
// `mg-glass` is unloaded or disconnected.
Singleton {
    id: root

    readonly property string socketPath: {
        const xdg = Quickshell.env("XDG_RUNTIME_DIR");
        return (xdg && xdg.length > 0) ? (xdg + "/mg-glass.sock") : "/tmp/mg-glass.sock";
    }

    property bool _helloReceived: false
    readonly property bool connected: glassSocket.connected && _helloReceived

    property int _nextId: 1
    // Map: key ("output\nnamespace") -> { output, ns, cards: { cardId: payload } }
    property var _surfaces: ({})
    // Map: key -> true for surfaces with pending updates to flush
    property var _dirtyKeys: ({})
    property bool _flushScheduled: false

    function nextCardId() {
        const id = _nextId;
        _nextId = id + 1;
        return id;
    }

    function _makeKey(outputName, ns) {
        return (outputName || "") + "\n" + (ns || "");
    }

    function _scheduleFlush() {
        if (_flushScheduled) return;
        _flushScheduled = true;
        Qt.callLater(_flushDirty);
    }

    function upsertCard(outputName, ns, cardId, payload) {
        if (!ns || ns.length === 0 || !cardId) return;
        const key = _makeKey(outputName, ns);
        let entry = _surfaces[key];
        if (!entry) {
            entry = { output: outputName || "", ns: ns, cards: {} };
            _surfaces[key] = entry;
        }
        entry.cards[cardId] = payload;
        _dirtyKeys[key] = true;
        if (connected) {
            _scheduleFlush();
        }
    }

    function removeCard(outputName, ns, cardId) {
        if (!ns || ns.length === 0 || !cardId) return;
        const key = _makeKey(outputName, ns);
        const entry = _surfaces[key];
        if (!entry || entry.cards[cardId] === undefined) return;
        delete entry.cards[cardId];
        _dirtyKeys[key] = true;
        if (connected) {
            _scheduleFlush();
        }
    }

    function _flushAll() {
        const keys = Object.keys(_surfaces);
        for (let i = 0; i < keys.length; ++i) {
            _dirtyKeys[keys[i]] = true;
        }
        _scheduleFlush();
    }

    function _flushDirty() {
        _flushScheduled = false;
        if (!connected) return;

        const keys = Object.keys(_dirtyKeys);
        if (keys.length === 0) return;
        _dirtyKeys = {};

        let wroteAny = false;
        for (let i = 0; i < keys.length; ++i) {
            const key = keys[i];
            const entry = _surfaces[key];
            if (!entry) continue;
            const ids = Object.keys(entry.cards);
            const list = [];
            for (let j = 0; j < ids.length; ++j) {
                const c = entry.cards[ids[j]];
                if (c) list.push(c);
            }
            const msg = JSON.stringify({
                type: "set_surface_cards",
                output: entry.output,
                namespace: entry.ns,
                cards: list
            }) + "\n";
            glassSocket.write(msg);
            wroteAny = true;
            if (list.length === 0) {
                delete _surfaces[key];
            }
        }
        if (wroteAny) {
            glassSocket.flush();
        }
    }

    Socket {
        id: glassSocket
        path: root.socketPath
        connected: true

        parser: SplitParser {
            onRead: data => {
                const line = data.trim();
                if (line.length === 0) return;
                try {
                    const obj = JSON.parse(line);
                    if (obj && obj.type === "hello") {
                        root._helloReceived = true;
                        root._flushAll();
                    }
                } catch (e) {
                    // Ignore malformed line
                }
            }
        }

        onConnectedChanged: {
            if (!connected) {
                root._helloReceived = false;
                reconnectTimer.start();
            } else {
                reconnectTimer.stop();
                reconnectTimer.interval = 1500;
            }
        }

        onError: err => {
            root._helloReceived = false;
            reconnectTimer.interval = Math.min(15000, Math.round(reconnectTimer.interval * 1.8));
            reconnectTimer.start();
        }
    }

    Component.onDestruction: {
        reconnectTimer.stop();
        _helloReceived = false;
        glassSocket.connected = false;
    }

    Timer {
        id: reconnectTimer
        interval: 1500
        repeat: true
        running: !glassSocket.connected
        onTriggered: {
            if (!glassSocket.connected) {
                glassSocket.connected = false;
                glassSocket.connected = true;
            }
        }
    }
}
