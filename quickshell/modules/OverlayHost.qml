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

    // Active popover animation/capture state
    property string revealedPopover: ""

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "material-glass-popover"
    WlrLayershell.keyboardFocus: ShellState.activePopover === "spotlight"
        ? WlrKeyboardFocus.Exclusive
        : (hasModalPopover ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None)

    // Pass all clicks through to apps unless a popover or notification toast is open
    mask: Region {
        x: host.hasModalPopover ? 0 : ((!host.hasModalPopover && host.hasToasts) ? (host.width - 358) : 0)
        y: host.hasModalPopover ? 0 : ((!host.hasModalPopover && host.hasToasts) ? (Theme.barHeight + 12) : 0)
        width: host.hasModalPopover ? host.width : ((!host.hasModalPopover && host.hasToasts) ? 358 : 0)
        height: host.hasModalPopover ? host.height : ((!host.hasModalPopover && host.hasToasts) ? Math.max(0, toastsView.hitRegionItem.height) : 0)
    }

    LiquidGlassBackdrop {
        id: overlayBackdrop
        targetScreen: host.targetScreen
        useScreencopy: true
        onCaptured: {
            if (ShellState.activePopover !== "") {
                host.revealedPopover = ShellState.activePopover;
            }
        }
    }

    Connections {
        target: ShellState

        function onActivePopoverChanged() {
            const p = ShellState.activePopover;
            if (p !== "") {
                host.revealedPopover = "";
                overlayBackdrop.capture();
                revealFallback.restart();
            } else {
                revealFallback.stop();
                host.revealedPopover = "";
            }
        }

        function onOsdVisibleChanged() {
            if (ShellState.osdVisible && !host.hasModalPopover) {
                overlayBackdrop.capture();
            }
        }
    }

    Connections {
        target: NotifService
        function onToastsChanged() {
            if (NotifService.toasts.length > 0 && !host.hasModalPopover) {
                overlayBackdrop.capture();
            }
        }
    }

    Timer {
        id: revealFallback
        interval: 105
        onTriggered: {
            if (ShellState.activePopover !== "") {
                host.revealedPopover = ShellState.activePopover;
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

    // Popovers
    SystemMenuPopover {
        anchors.fill: parent
        backdrop: overlayBackdrop
        revealed: host.revealedPopover === "system"
    }

    WeatherPopover {
        anchors.fill: parent
        backdrop: overlayBackdrop
        revealed: host.revealedPopover === "weather"
    }

    ControlCenter {
        anchors.fill: parent
        backdrop: overlayBackdrop
        revealed: host.revealedPopover === "control"
    }

    CalendarNotifPopover {
        anchors.fill: parent
        backdrop: overlayBackdrop
        revealed: host.revealedPopover === "calendar"
    }

    NotificationsPopover {
        anchors.fill: parent
        backdrop: overlayBackdrop
        revealed: host.revealedPopover === "notifications"
    }

    SpotlightOverlay {
        anchors.fill: parent
        backdrop: overlayBackdrop
        revealed: host.revealedPopover === "spotlight"
    }

    DockContextMenu {
        anchors.fill: parent
        backdrop: overlayBackdrop
        revealed: host.revealedPopover === "dockmenu"
    }

    SettingsPopover {
        anchors.fill: parent
        backdrop: overlayBackdrop
        revealed: host.revealedPopover === "settings"
    }

    // Non-modal overlays (toasts + OSD)
    NotificationToasts {
        id: toastsView
        anchors.fill: parent
        backdrop: overlayBackdrop
    }

    OsdOverlay {
        anchors.fill: parent
        backdrop: overlayBackdrop
    }
}
