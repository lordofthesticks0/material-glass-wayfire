import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import "../services"

Item {
    id: root

    property var targetScreen: null
    property bool useScreencopy: false
    property real blurStrength: Math.max(0.0, Math.min(1.0, GlassConfig.blurRadius / 20.0))
    property int blurMax: 24
    property real saturationBoost: 0.16

    readonly property var effectiveScreen: targetScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    readonly property real screenW: effectiveScreen ? effectiveScreen.width : 1536
    readonly property real screenH: effectiveScreen ? effectiveScreen.height : 864

    readonly property alias sharpSource: sharpSrc
    readonly property alias blurredSource: blurSrc
    readonly property bool ready: (useScreencopy && scView.hasContent) || (wpImg.status === Image.Ready)

    signal captured()

    width: 0
    height: 0
    visible: true

    function refreshWallpaperTextures() {
        if (wpImg.status !== Image.Ready) return;
        sharpSrc.scheduleUpdate();
        blurRefreshTimer.restart();
    }

    function capture() {
        if (!useScreencopy || !effectiveScreen) {
            refreshWallpaperTextures();
            root.captured();
            return;
        }
        // Enable live capture briefly to latch the new DMABUF frame into sharp & blurred FBOs, then freeze
        sharpSrc.live = true;
        blurSrc.live = true;
        startCaptureTimer.restart();
        captureFreezeTimer.restart();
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

    Connections {
        target: ShellState
        function onCurrentWallpaperChanged() {
            wpRefreshDelay.restart();
        }
    }

    Connections {
        target: GlassConfig
        function onBlurRadiusChanged() {
            blurRefreshTimer.restart();
        }
    }

    Timer {
        id: wpRefreshDelay
        interval: 80
        onTriggered: root.refreshWallpaperTextures()
    }

    Timer {
        id: blurRefreshTimer
        interval: 24
        onTriggered: blurSrc.scheduleUpdate()
    }

    Timer {
        id: captureFreezeTimer
        interval: 95
        onTriggered: {
            sharpSrc.scheduleUpdate();
            blurSrc.scheduleUpdate();
            sharpSrc.live = false;
            blurSrc.live = false;
            root.captured();
        }
    }

    // Offscreen full-screen backdrop container (hidden from painting via sharpSrc.hideSource)
    Item {
        id: rawBackdrop
        width: Math.max(64, root.screenW)
        height: Math.max(64, root.screenH)

        Image {
            id: wpImg
            anchors.fill: parent
            source: ShellState.currentWallpaper !== "" ? ("file://" + ShellState.currentWallpaper) : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            smooth: true
            onStatusChanged: {
                if (status === Image.Ready) {
                    root.refreshWallpaperTextures();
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
        textureSize: Qt.size(Math.max(64, Math.round(root.screenW)), Math.max(64, Math.round(root.screenH)))
    }

    MultiEffect {
        id: blurFx
        width: Math.max(64, Math.round(root.screenW))
        height: Math.max(64, Math.round(root.screenH))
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
        textureSize: Qt.size(Math.max(64, Math.round(root.screenW)), Math.max(64, Math.round(root.screenH)))
    }
}
