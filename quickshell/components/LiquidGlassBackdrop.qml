import QtQuick
import QtQuick.Window
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import "../services"

Item {
    id: root

    property var targetScreen: null
    property bool useScreencopy: false
    // Wayland layer-shell namespace of the owning PanelWindow (consumed by GlassCard -> GlassBridge)
    property string surfaceNamespace: ""
    // When suspended (e.g. Wayfire mg-glass compositor plugin is active), bypasses ScreencopyView
    // and offscreen MultiEffect FBO work while keeping instant fallback readiness if disconnected.
    property bool suspended: false
    // Optional top-strip logical crop height (e.g. 128 for TopBar) at full 1:1 native DPR (0 = full screen)
    property real cropHeight: 0
    readonly property int _cfgRev: GlassConfig.revision
    readonly property real _darkBlurRadius: (_cfgRev >= 0) ? GlassConfig.valForMode("dark", "blurRadius", GlassConfig.blurRadius) : 10
    readonly property real _lightBlurRadius: (_cfgRev >= 0) ? GlassConfig.valForMode("light", "blurRadius", GlassConfig.blurRadius) : 10
    readonly property real _effectiveBlurRadius: _darkBlurRadius + (_lightBlurRadius - _darkBlurRadius) * Theme.lightProgress
    property real blurStrength: Math.max(0.0, Math.min(1.0, _effectiveBlurRadius / 18.0))
    property int blurMax: 32
    property real saturationBoost: 0.0

    readonly property var effectiveScreen: targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    readonly property real screenW: effectiveScreen ? effectiveScreen.width : 1536
    readonly property real screenH: effectiveScreen ? effectiveScreen.height : 864
    readonly property real captureH: (cropHeight > 0 && !useScreencopy) ? Math.min(screenH, Math.max(64, cropHeight)) : screenH
    readonly property real screenDpr: Math.max(1.0, Screen.devicePixelRatio || 1.0)
    readonly property int textureW: Math.max(64, Math.round(screenW * screenDpr))
    readonly property int textureH: Math.max(64, Math.round(captureH * screenDpr))

    readonly property alias sharpSource: sharpSrc
    readonly property alias blurredSource: blurSrc
    readonly property bool ready: (useScreencopy && scView.hasContent) || (wpImgA.status === Image.Ready) || (wpImgB.status === Image.Ready)
    property bool _capturing: false

    // Dual-slot wallpaper crossfade state (static wallpaper backdrops only)
    property string _displayedWp: ""
    property string _queuedWp: ""
    property int _activeWpSlot: 0
    property int _loadingWpSlot: -1
    property bool _wpTransitioning: false

    signal captured()

    width: 0
    height: 0
    visible: true

    onTextureWChanged: if (!suspended) textureResizeRefresh.restart()
    onTextureHChanged: if (!suspended) textureResizeRefresh.restart()
    onSuspendedChanged: {
        if (suspended) {
            _capturing = false;
            sharpSrc.live = false;
            blurSrc.live = false;
            startCaptureTimer.stop();
            fastLatchTimer.stop();
            captureFreezeTimer.stop();
            blurFreezeTimer.stop();
            postFadeFreezeTimer.stop();
        } else {
            if (ShellState.currentWallpaper !== "") {
                _applyWallpaper(ShellState.currentWallpaper);
            }
            if (useScreencopy) {
                capture(0);
            } else {
                refreshWallpaperTextures();
            }
        }
    }
    onBlurStrengthChanged: {
        if (!suspended && root.ready) {
            blurSrc.live = true;
            blurFreezeTimer.restart();
        }
    }

    function _wpSlotItem(idx) {
        return idx === 0 ? wpImgA : wpImgB;
    }

    function _beginWpCrossfade(incomingSlot, path) {
        const outgoingSlot = _activeWpSlot;
        const incoming = _wpSlotItem(incomingSlot);
        const outgoing = _wpSlotItem(outgoingSlot);

        if (_displayedWp === "" || (useScreencopy && scView.hasContent)) {
            incoming.z = 1;
            incoming.opacity = 1.0;
            outgoing.z = 0;
            outgoing.opacity = 0.0;
            _activeWpSlot = incomingSlot;
            _loadingWpSlot = -1;
            _displayedWp = path;
            _wpTransitioning = false;
            if (!useScreencopy || !scView.hasContent) {
                refreshWallpaperTextures();
            }
            return;
        }

        incoming.z = 2;
        outgoing.z = 1;
        incoming.opacity = 0.0;
        _wpTransitioning = true;
        sharpSrc.live = true;
        blurSrc.live = true;
        wpFadeAnim.target = incoming;
        wpFadeAnim.from = 0.0;
        wpFadeAnim.to = 1.0;
        wpFadeAnim.restart();
    }

    function _applyWallpaper(path) {
        if (!path || path === "") return;
        if (path === _displayedWp && !_wpTransitioning) {
            if (_loadingWpSlot !== -1) {
                _loadingWpSlot = -1;
                const active = _wpSlotItem(_activeWpSlot);
                active.z = 1;
                active.opacity = 1.0;
                refreshWallpaperTextures();
            }
            return;
        }
        if (_wpTransitioning) {
            _queuedWp = path;
            return;
        }
        const nextSlot = _activeWpSlot === 0 ? 1 : 0;
        const nextImg = _wpSlotItem(nextSlot);
        const targetUrl = "file://" + path;
        _loadingWpSlot = nextSlot;
        _queuedWp = "";
        if (nextImg.source.toString() === targetUrl && nextImg.status === Image.Ready) {
            _beginWpCrossfade(nextSlot, path);
        } else {
            nextImg.source = targetUrl;
        }
    }

    Component.onCompleted: {
        if (ShellState.currentWallpaper !== "") {
            _applyWallpaper(ShellState.currentWallpaper);
        }
    }

    function refreshWallpaperTextures() {
        if (suspended) return;
        if (wpImgA.status !== Image.Ready && wpImgB.status !== Image.Ready) return;
        // Briefly keep sharpSrc + blurSrc live for ~2-3 frames so Qt6's scene graph always
        // paints rawBackdrop -> sharpSrc -> blurFx -> blurSrc in sequence before freezing.
        sharpSrc.live = true;
        blurSrc.live = true;
        sharpSrc.scheduleUpdate();
        blurRefreshTimer.restart();
        if (!_wpTransitioning && !_capturing) {
            postFadeFreezeTimer.restart();
        }
    }

    function _finishCapture() {
        if (!_capturing) return;
        _capturing = false;
        captureFreezeTimer.stop();
        fastLatchTimer.stop();
        sharpSrc.scheduleUpdate();
        blurSrc.scheduleUpdate();
        sharpSrc.live = false;
        blurSrc.live = false;
        root.captured();
    }

    function capture(deferMs) {
        if (suspended) {
            root.captured();
            return;
        }
        if (!useScreencopy || !effectiveScreen) {
            refreshWallpaperTextures();
            root.captured();
            return;
        }
        // Enable live capture briefly to latch the new DMABUF frame into sharp & blurred FBOs, then freeze
        _capturing = true;
        sharpSrc.live = true;
        blurSrc.live = true;
        const delay = (deferMs !== undefined && deferMs > 0) ? deferMs : 0;
        if (delay > 0) {
            startCaptureTimer.interval = delay;
            startCaptureTimer.restart();
        } else {
            startCaptureTimer.stop();
            scView.captureFrame();
        }
        // Fast latch (~42ms = 2-3 frames for DMABUF commit + MultiEffect) with 95ms hard fallback
        fastLatchTimer.interval = delay + 42;
        fastLatchTimer.restart();
        captureFreezeTimer.interval = delay + 95;
        captureFreezeTimer.restart();
    }

    NumberAnimation {
        id: wpFadeAnim
        property: "opacity"
        duration: 650
        easing.type: Easing.InOutCubic
        onFinished: {
            const newActive = root._loadingWpSlot;
            const oldActive = root._activeWpSlot;
            if (newActive !== -1) {
                const incoming = root._wpSlotItem(newActive);
                const outgoing = root._wpSlotItem(oldActive);
                incoming.z = 1;
                incoming.opacity = 1.0;
                outgoing.z = 0;
                outgoing.opacity = 0.0;
                root._activeWpSlot = newActive;
                root._displayedWp = incoming.source.toString().replace(/^file:\/\//, "");
            }
            root._loadingWpSlot = -1;
            root._wpTransitioning = false;
            root.refreshWallpaperTextures();
            if (root._queuedWp !== "" && root._queuedWp !== root._displayedWp) {
                const q = root._queuedWp;
                root._queuedWp = "";
                Qt.callLater(() => root._applyWallpaper(q));
            }
        }
    }

    Timer {
        id: startCaptureTimer
        interval: 16
        onTriggered: {
            if (root.useScreencopy && root.effectiveScreen) {
                scView.captureFrame();
            }
        }
    }

    Timer {
        id: fastLatchTimer
        interval: 42
        onTriggered: {
            if (root._capturing && scView.hasContent) {
                root._finishCapture();
            }
        }
    }

    Connections {
        target: ShellState
        function onCurrentWallpaperChanged() {
            if (root.suspended) return;
            root._applyWallpaper(ShellState.currentWallpaper);
            if (!root.useScreencopy || !scView.hasContent) {
                wpRefreshDelay.restart();
            }
        }
    }

    Connections {
        target: Theme
        function onEffectiveModeChanged() {
            if (root.suspended) return;
            if (!root.useScreencopy || !scView.hasContent) {
                wpRefreshDelay.restart();
            } else if (root.ready) {
                blurSrc.live = true;
                blurFreezeTimer.restart();
            }
        }
    }

    Connections {
        target: GlassConfig
        function onRevisionChanged() {
            if (root.suspended) return;
            if (root.ready) {
                blurSrc.live = true;
                blurFreezeTimer.restart();
            }
        }
    }

    Timer {
        id: wpRefreshDelay
        interval: 80
        onTriggered: root.refreshWallpaperTextures()
    }

    Timer {
        id: postFadeFreezeTimer
        interval: 60
        onTriggered: {
            if (!root._wpTransitioning && !root._capturing) {
                sharpSrc.live = false;
                if (!blurFreezeTimer.running) {
                    blurSrc.live = false;
                }
            }
        }
    }

    Timer {
        id: blurFreezeTimer
        interval: 80
        onTriggered: {
            if (!root._wpTransitioning && !root._capturing && !postFadeFreezeTimer.running) {
                blurSrc.live = false;
            }
        }
    }

    Timer {
        id: textureResizeRefresh
        interval: 60
        onTriggered: {
            if (root.useScreencopy && scView.hasContent) {
                root.capture();
            } else {
                root.refreshWallpaperTextures();
            }
        }
    }

    Timer {
        id: blurRefreshTimer
        interval: 24
        onTriggered: blurSrc.scheduleUpdate()
    }

    Timer {
        id: captureFreezeTimer
        interval: 95
        onTriggered: root._finishCapture()
    }

    // Offscreen backdrop container (hidden from painting via sharpSrc.hideSource)
    Item {
        id: rawBackdrop
        width: Math.max(64, root.screenW)
        height: Math.max(64, root.captureH)
        clip: root.captureH < root.screenH

        Image {
            id: wpImgA
            x: 0
            y: 0
            z: 1
            opacity: 0.0
            width: Math.max(64, root.screenW)
            height: Math.max(64, root.screenH)
            visible: !root.useScreencopy || !scView.hasContent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            smooth: true
            mipmap: true
            onStatusChanged: {
                if (status === Image.Ready && root._loadingWpSlot === 0) {
                    const p = source.toString().replace(/^file:\/\//, "");
                    root._beginWpCrossfade(0, p);
                }
            }
        }

        Image {
            id: wpImgB
            x: 0
            y: 0
            z: 0
            opacity: 0.0
            width: Math.max(64, root.screenW)
            height: Math.max(64, root.screenH)
            visible: !root.useScreencopy || !scView.hasContent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            smooth: true
            mipmap: true
            onStatusChanged: {
                if (status === Image.Ready && root._loadingWpSlot === 1) {
                    const p = source.toString().replace(/^file:\/\//, "");
                    root._beginWpCrossfade(1, p);
                }
            }
        }

        ScreencopyView {
            id: scView
            anchors.fill: parent
            visible: root.useScreencopy && hasContent
            captureSource: root.useScreencopy ? root.effectiveScreen : null
            live: false
            paintCursor: false
            onHasContentChanged: {
                if (hasContent && root.useScreencopy) {
                    sharpSrc.scheduleUpdate();
                    blurRefreshTimer.restart();
                }
            }
        }
    }

    ShaderEffectSource {
        id: sharpSrc
        sourceItem: rawBackdrop
        hideSource: true
        live: false
        smooth: true
        mipmap: true
        textureSize: Qt.size(root.textureW, root.textureH)
    }

    MultiEffect {
        id: blurFx
        width: Math.max(64, Math.round(root.screenW))
        height: Math.max(64, Math.round(root.captureH))
        source: sharpSrc
        blurEnabled: root.blurStrength > 0.01
        blur: root.blurStrength
        blurMax: root.blurMax
        blurMultiplier: 1.0
        saturation: root.saturationBoost
        brightness: 0.0
        autoPaddingEnabled: false
    }

    ShaderEffectSource {
        id: blurSrc
        sourceItem: blurFx
        hideSource: true
        live: false
        smooth: true
        textureSize: Qt.size(root.textureW, root.textureH)
    }
}
