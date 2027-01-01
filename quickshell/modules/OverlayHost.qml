import QtQuick
import Quickshell
import Quickshell.Wayland
import "../services"
import "../components"

PanelWindow {
    id: host

    required property ShellScreen targetScreen
    screen: targetScreen

    // Always mapped so Wayland never destroys/recreates the surface (avoids Qt 6.11.3
    // QWaylandWindow::calculateScreenFromSurfaceEvents crash and keeps ScreencopyView warm!)
    visible: true
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    readonly property bool hasModalPopover: ShellState.activePopover !== ""
    readonly property bool hasToasts: NotifService.toasts.length > 0
    readonly property bool hasOsd: ShellState.osdVisible

    // Active popover / non-modal overlay animation & capture state
    property string revealedPopover: ""
    property bool toastsRevealed: false
    property bool osdRevealed: false
    property bool _recapturing: false
    property double _lastOsdHideMs: 0

    readonly property bool hasVisibleOverlay: revealedPopover !== "" || toastsRevealed || osdRevealed

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "material-glass-popover"
    WlrLayershell.keyboardFocus: (ShellState.activePopover === "spotlight" || ShellState.activePopover === "clipboard" || ShellState.activePopover === "power" || ShellState.activePopover === "screenshare" || ShellState.activePopover === "displays")
        ? WlrKeyboardFocus.Exclusive
        : (hasModalPopover ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None)
    readonly property string glassSurfaceNamespace: "material-glass-popover"

    // Pass all clicks through to apps unless a popover or revealed notification toast is open
    mask: Region {
        x: host.hasModalPopover ? 0 : ((!host.hasModalPopover && host.hasToasts && host.toastsRevealed) ? (host.width - 358) : 0)
        y: host.hasModalPopover ? 0 : ((!host.hasModalPopover && host.hasToasts && host.toastsRevealed) ? (Theme.barHeight + 12) : 0)
        width: host.hasModalPopover ? host.width : ((!host.hasModalPopover && host.hasToasts && host.toastsRevealed) ? 358 : 0)
        height: host.hasModalPopover ? host.height : ((!host.hasModalPopover && host.hasToasts && host.toastsRevealed) ? Math.max(0, toastsView.hitRegionItem.height) : 0)
    }

    LiquidGlassBackdrop {
        id: overlayBackdrop
        targetScreen: host.targetScreen
        useScreencopy: true
        surfaceNamespace: "material-glass-popover"
        suspended: GlassBridge.connected
        onCaptured: {
            recaptureFallback.stop();
            host._recapturing = false;
            if (ShellState.activePopover !== "") {
                host.revealedPopover = ShellState.activePopover;
            }
            if (NotifService.toasts.length > 0) {
                host.toastsRevealed = true;
            }
            if (ShellState.osdVisible) {
                host.osdRevealed = true;
            }
        }
    }

    function scheduleLiveRecapture(delayMs) {
        if (!host.hasVisibleOverlay || GlassBridge.connected) return;
        themeRecaptureTimer.interval = delayMs;
        themeRecaptureTimer.restart();
    }

    Connections {
        target: Theme
        function onEffectiveModeChanged() {
            // Fallback timer if wf-theme is skipped; extended once systemThemeApplied fires
            if (host.hasVisibleOverlay) {
                host.scheduleLiveRecapture(750);
            }
        }
        function onSystemThemeApplied(mode) {
            // Give GTK/Qt/Electron apps ~550ms after gsettings/portal signal to finish repainting
            if (host.hasVisibleOverlay) {
                host.scheduleLiveRecapture(550);
            }
        }
    }

    Connections {
        target: ShellState

        function onCurrentWallpaperChanged() {
            // WallpaperLayer crossfades over 650ms; recapture cleanly right as it settles
            host.scheduleLiveRecapture(700);
        }

        function onActivePopoverChanged() {
            const p = ShellState.activePopover;
            themeRecaptureTimer.stop();
            recaptureFallback.stop();
            host._recapturing = false;
            if (p !== "") {
                if (GlassBridge.connected || p === "island") {
                    // Live compositor glass (and solid Dynamic Island) needs zero ScreencopyView capture delay.
                    // Flip revealedPopover on Qt.callLater so lazy-loaded PopoverLoaders mount with
                    // revealed=false first and play their signature bouncy spring reveal immediately.
                    host.revealedPopover = "";
                    Qt.callLater(() => {
                        if (ShellState.activePopover === p) {
                            host.revealedPopover = p;
                        }
                    });
                } else {
                    const hadOverlay = (host.revealedPopover !== "" || host.toastsRevealed || host.osdRevealed);
                    host.revealedPopover = "";
                    host.toastsRevealed = false;
                    host.osdRevealed = false;
                    // Capture immediately from idle (~42ms latch); defer 1 frame only if clearing a prior overlay
                    overlayBackdrop.capture(hadOverlay ? 16 : 0);
                    revealFallback.restart();
                }
            } else {
                if (NotifService.toasts.length === 0 && !ShellState.osdVisible) {
                    revealFallback.stop();
                }
                host.revealedPopover = "";
            }
        }

        function onOsdVisibleChanged() {
            if (!ShellState.osdVisible) {
                if (host.osdRevealed) host._lastOsdHideMs = Date.now();
                host.osdRevealed = false;
            } else if (!host.osdRevealed) {
                if (GlassBridge.connected || host.hasModalPopover || host.toastsRevealed) {
                    host.osdRevealed = true;
                } else {
                    const recentlyHid = (Date.now() - host._lastOsdHideMs) < 120;
                    overlayBackdrop.capture(recentlyHid ? 16 : 0);
                    revealFallback.restart();
                }
            }
        }
    }

    Timer {
        id: themeRecaptureTimer
        interval: 700
        repeat: false
        onTriggered: {
            if (!host.hasVisibleOverlay || GlassBridge.connected) return;
            // Briefly hide overlay content for ~2 frames (zero focus loss or Loader unload)
            // so ScreencopyView grabs the clean new wallpaper/theme without self-capture.
            host._recapturing = true;
            overlayBackdrop.capture(32);
            recaptureFallback.restart();
        }
    }

    Timer {
        id: recaptureFallback
        interval: 160
        repeat: false
        onTriggered: host._recapturing = false
    }

    Connections {
        target: NotifService
        function onToastsChanged() {
            if (NotifService.toasts.length === 0) {
                host.toastsRevealed = false;
            } else if (!host.toastsRevealed) {
                if (GlassBridge.connected || host.hasModalPopover || host.osdRevealed) {
                    host.toastsRevealed = true;
                } else {
                    overlayBackdrop.capture(0);
                    revealFallback.restart();
                }
            }
        }
    }

    Timer {
        id: revealFallback
        interval: 115
        onTriggered: {
            if (ShellState.activePopover !== "") {
                host.revealedPopover = ShellState.activePopover;
            }
            if (NotifService.toasts.length > 0) {
                host.toastsRevealed = true;
            }
            if (ShellState.osdVisible) {
                host.osdRevealed = true;
            }
        }
    }

    // Full-screen click-outside-to-close catcher (only active when a modal popover is open)
    MouseArea {
        id: fullCatcher
        anchors.fill: parent
        visible: host.hasModalPopover
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: ShellState.closePopovers()
    }

    // Lazy popover loader: keeps OverlayHost PanelWindow permanently mapped (Qt 6.11.3 crash workaround)
    // while unloading closed popovers after their 320ms close animation to eliminate idle RAM & binding churn.
    component PopoverLoader: Loader {
        id: pLoader
        required property string popoverName
        readonly property bool isTarget: ShellState.activePopover === popoverName
        readonly property bool isRevealed: host.revealedPopover === popoverName
        property bool keepAlive: false
        property int _morphRetries: 0

        anchors.fill: parent
        active: isTarget || isRevealed || keepAlive
        focus: isTarget

        onIsRevealedChanged: {
            if (isRevealed) {
                unloadTimer.stop();
                _morphRetries = 0;
                keepAlive = true;
            } else if (keepAlive) {
                unloadTimer.interval = pLoader.popoverName === "island" ? 500 : 320;
                unloadTimer.restart();
            }
        }

        onIsTargetChanged: {
            if (isTarget) {
                unloadTimer.stop();
                _morphRetries = 0;
            } else if (!isRevealed && keepAlive) {
                unloadTimer.interval = pLoader.popoverName === "island" ? 500 : 320;
                unloadTimer.restart();
            }
        }

        Timer {
            id: unloadTimer
            interval: pLoader.popoverName === "island" ? 500 : 320
            onTriggered: {
                // Never cut off DynamicIslandExpanded mid-collapse; wait until its spring settles
                if (pLoader.popoverName === "island" && IslandService.morphActive && !pLoader.isTarget && !pLoader.isRevealed) {
                    pLoader._morphRetries += 1;
                    if (pLoader._morphRetries < 8) {
                        unloadTimer.interval = 80;
                        unloadTimer.restart();
                        return;
                    }
                }
                pLoader._morphRetries = 0;
                pLoader.keepAlive = false;
            }
        }
    }

    // Overlay content wrapper: drops opacity to 0 for ~42ms during theme/wallpaper recapture
    // without unloading PopoverLoaders or losing keyboard focus / scroll position.
    Item {
        id: overlayContent
        anchors.fill: parent
        opacity: host._recapturing ? 0.0 : 1.0

    // Lazy-loaded Popovers
    PopoverLoader {
        popoverName: "island"
        sourceComponent: Component {
            DynamicIslandExpanded {
                anchors.fill: parent
                revealed: host.revealedPopover === "island"
            }
        }
    }

    PopoverLoader {
        popoverName: "system"
        sourceComponent: Component {
            SystemMenuPopover {
                anchors.fill: parent
                backdrop: overlayBackdrop
                revealed: host.revealedPopover === "system"
            }
        }
    }

    PopoverLoader {
        popoverName: "weather"
        sourceComponent: Component {
            WeatherPopover {
                anchors.fill: parent
                backdrop: overlayBackdrop
                revealed: host.revealedPopover === "weather"
            }
        }
    }

    PopoverLoader {
        popoverName: "control"
        sourceComponent: Component {
            ControlCenter {
                anchors.fill: parent
                backdrop: overlayBackdrop
                revealed: host.revealedPopover === "control"
            }
        }
    }

    PopoverLoader {
        popoverName: "calendar"
        sourceComponent: Component {
            CalendarNotifPopover {
                anchors.fill: parent
                backdrop: overlayBackdrop
                revealed: host.revealedPopover === "calendar"
            }
        }
    }

    PopoverLoader {
        popoverName: "notifications"
        sourceComponent: Component {
            NotificationsPopover {
                anchors.fill: parent
                backdrop: overlayBackdrop
                revealed: host.revealedPopover === "notifications"
            }
        }
    }

    PopoverLoader {
        popoverName: "spotlight"
        sourceComponent: Component {
            SpotlightOverlay {
                anchors.fill: parent
                backdrop: overlayBackdrop
                revealed: host.revealedPopover === "spotlight"
            }
        }
    }

    PopoverLoader {
        popoverName: "clipboard"
        sourceComponent: Component {
            ClipboardPopover {
                anchors.fill: parent
                backdrop: overlayBackdrop
                revealed: host.revealedPopover === "clipboard"
            }
        }
    }

    PopoverLoader {
        popoverName: "dockmenu"
        sourceComponent: Component {
            DockContextMenu {
                anchors.fill: parent
                backdrop: overlayBackdrop
                revealed: host.revealedPopover === "dockmenu"
            }
        }
    }

    PopoverLoader {
        popoverName: "settings"
        sourceComponent: Component {
            SettingsPopover {
                anchors.fill: parent
                backdrop: overlayBackdrop
                revealed: host.revealedPopover === "settings"
            }
        }
    }

    PopoverLoader {
        popoverName: "power"
        sourceComponent: Component {
            PowerCountdownOverlay {
                anchors.fill: parent
                backdrop: overlayBackdrop
                revealed: host.revealedPopover === "power"
            }
        }
    }

    PopoverLoader {
        popoverName: "screenshare"
        sourceComponent: Component {
            ScreenSharePicker {
                anchors.fill: parent
                backdrop: overlayBackdrop
                revealed: host.revealedPopover === "screenshare"
            }
        }
    }

    PopoverLoader {
        popoverName: "displays"
        sourceComponent: Component {
            DisplayModeOverlay {
                anchors.fill: parent
                backdrop: overlayBackdrop
                revealed: host.revealedPopover === "displays"
            }
        }
    }

    // Non-modal overlays (toasts + OSD)
    NotificationToasts {
        id: toastsView
        anchors.fill: parent
        backdrop: overlayBackdrop
        revealed: host.toastsRevealed
    }

    OsdOverlay {
        anchors.fill: parent
        backdrop: overlayBackdrop
        revealed: host.osdRevealed
    }
    }
}
