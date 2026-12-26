import QtQuick
import Quickshell
import Quickshell.Wayland
import "../services"

// GPU-accelerated per-monitor wallpaper layer with smooth dual-slot crossfade.
// Permanently mapped (visible: true) to comply with the Qt 6.11.3 Wayland layer-surface workaround.
PanelWindow {
    id: win

    property var targetScreen: null

    screen: targetScreen
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "material-glass-wallpaper"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: Theme.m3SurfaceContainerLowest
    visible: true
    mask: Region {}

    readonly property string desiredWallpaper: ShellState.currentWallpaper
    property string _displayedPath: ""
    property string _queuedPath: ""
    property int _activeSlot: 0      // 0 -> bgA, 1 -> bgB
    property int _loadingSlot: -1
    property bool _transitioning: false
    property bool _swaybgCleaned: false

    function _slotItem(idx) {
        return idx === 0 ? bgA : bgB;
    }

    function _startCrossfade(incomingSlot) {
        const prevSlot = _activeSlot;
        const incoming = _slotItem(incomingSlot);
        const outgoing = _slotItem(prevSlot);

        if (_displayedPath === "") {
            // First paint: show immediately without fade
            incoming.z = 1;
            incoming.opacity = 1.0;
            outgoing.z = 0;
            outgoing.opacity = 0.0;
            _activeSlot = incomingSlot;
            _loadingSlot = -1;
            _displayedPath = incoming.source.toString().replace(/^file:\/\//, "");
            _transitioning = false;
            if (!_swaybgCleaned) {
                _swaybgCleaned = true;
                swaybgCleanupTimer.restart();
            }
            return;
        }

        incoming.z = 2;
        outgoing.z = 1;
        incoming.opacity = 0.0;
        _transitioning = true;
        fadeAnim.target = incoming;
        fadeAnim.from = 0.0;
        fadeAnim.to = 1.0;
        fadeAnim.restart();
    }

    function _applyWallpaper(path) {
        if (!path || path === "") return;
        if (path === _displayedPath && !_transitioning && _loadingSlot === -1) return;
        if (_transitioning) {
            _queuedPath = path;
            return;
        }
        const nextSlot = _activeSlot === 0 ? 1 : 0;
        const nextImg = _slotItem(nextSlot);
        const targetUrl = "file://" + path;
        _loadingSlot = nextSlot;
        _queuedPath = "";
        if (nextImg.source.toString() === targetUrl && nextImg.status === Image.Ready) {
            _startCrossfade(nextSlot);
        } else {
            nextImg.source = targetUrl;
        }
    }

    onDesiredWallpaperChanged: _applyWallpaper(desiredWallpaper)
    Component.onCompleted: {
        if (desiredWallpaper !== "") _applyWallpaper(desiredWallpaper);
    }

    Timer {
        id: swaybgCleanupTimer
        interval: 300
        repeat: false
        onTriggered: Quickshell.execDetached(["pkill", "-x", "swaybg"])
    }

    NumberAnimation {
        id: fadeAnim
        property: "opacity"
        duration: 650
        easing.type: Easing.InOutCubic
        onFinished: {
            const newActive = win._loadingSlot;
            const oldActive = win._activeSlot;
            if (newActive !== -1) {
                const incoming = win._slotItem(newActive);
                const outgoing = win._slotItem(oldActive);
                incoming.z = 1;
                incoming.opacity = 1.0;
                outgoing.z = 0;
                outgoing.opacity = 0.0;
                win._activeSlot = newActive;
                win._displayedPath = incoming.source.toString().replace(/^file:\/\//, "");
            }
            win._loadingSlot = -1;
            win._transitioning = false;
            if (win._queuedPath !== "" && win._queuedPath !== win._displayedPath) {
                const q = win._queuedPath;
                win._queuedPath = "";
                Qt.callLater(() => win._applyWallpaper(q));
            }
        }
    }

    Image {
        id: bgA
        anchors.fill: parent
        z: 1
        opacity: 0.0
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        smooth: true
        mipmap: true
        onStatusChanged: {
            if (status === Image.Ready && win._loadingSlot === 0) {
                win._startCrossfade(0);
            }
        }
    }

    Image {
        id: bgB
        anchors.fill: parent
        z: 0
        opacity: 0.0
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        smooth: true
        mipmap: true
        onStatusChanged: {
            if (status === Image.Ready && win._loadingSlot === 1) {
                win._startCrossfade(1);
            }
        }
    }
}
