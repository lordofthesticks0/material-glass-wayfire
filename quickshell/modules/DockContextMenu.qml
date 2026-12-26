import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../services"
import "../components"

Item {
    id: menuLayer

    required property var backdrop
    required property bool revealed

    visible: ShellState.activePopover === "dockmenu"

    function findDesktopEntry(appId) {
        if (!appId) return null;
        return DesktopEntries.byId(appId) || DesktopEntries.heuristicLookup(appId);
    }

    function iconToUrl(iconName) {
        if (!iconName || iconName === "") return "";
        if (iconName.startsWith("/")) return "file://" + iconName;
        if (iconName.startsWith("file://")) return iconName;
        return Quickshell.iconPath(iconName, false);
    }

    function resolveIconSource(appId, fallbackIcon) {
        if (fallbackIcon && fallbackIcon.startsWith("/")) return "file://" + fallbackIcon;
        const entry = findDesktopEntry(appId);
        if (entry && entry.icon) {
            const p = iconToUrl(entry.icon);
            if (p && p !== "") return p;
        }
        if (fallbackIcon) {
            const p2 = iconToUrl(fallbackIcon);
            if (p2 && p2 !== "") return p2;
        }
        return Quickshell.iconPath("application-x-executable", true);
    }

    function launchApp(appId, fallbackCmd) {
        const entry = findDesktopEntry(appId);
        if (entry) entry.execute();
        else if (Array.isArray(fallbackCmd) && fallbackCmd.length > 0) Quickshell.execDetached(fallbackCmd);
        else if (appId) Quickshell.execDetached(["gtk-launch", appId]);
    }

    function pinRunningToplevel(tl) {
        if (!tl || !tl.appId) return;
        const entry = findDesktopEntry(tl.appId);
        const label = (entry && entry.name) ? entry.name : WayfireService.prettyAppName(tl.appId, tl.title);
        const icon = (entry && entry.icon) ? entry.icon : tl.appId;
        const fallbackCmd = entry ? ["gtk-launch", entry.id || (tl.appId + ".desktop")] : [tl.appId];
        ShellState.pinApp(tl.appId, label, icon, fallbackCmd);
    }

    GlassCard {
        id: menuCard
        readonly property var md: ShellState.dockMenuData || { mode: "dock" }
        readonly property bool isPinnedMode: md.mode === "pinned"
        readonly property bool isUnpinnedMode: md.mode === "unpinned"
        readonly property var tls: isPinnedMode ? (md.toplevels || []) : (isUnpinnedMode && md.toplevel ? [md.toplevel] : [])
        readonly property bool hasRunning: tls.length > 0

        width: 242
        implicitHeight: menuCol.implicitHeight + 20
        x: Math.max(12, Math.min(parent.width - width - 12, Math.round(ShellState.dockMenuAnchorX - width * 0.5)))
        y: Math.max(Theme.barHeight + 12, parent.height - height - 76)
        radius: Theme.radiusMd
        elevated: true
        borderAlpha: 0.24
        backdrop: menuLayer.backdrop

        opacity: menuLayer.revealed ? 1.0 : 0.0
        scale: menuLayer.revealed ? 1.0 : 0.94
        transformOrigin: Item.Bottom

        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutBack } }

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: menuCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 4

            // Header
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 6
                Layout.rightMargin: 6
                Layout.bottomMargin: 4
                spacing: 8

                IconImage {
                    visible: menuCard.isPinnedMode || menuCard.isUnpinnedMode
                    width: 20
                    height: 20
                    source: (menuCard.isPinnedMode || menuCard.isUnpinnedMode)
                        ? menuLayer.resolveIconSource(menuCard.md.appId || "", menuCard.md.icon || "")
                        : ""
                }

                MaterialIcon {
                    visible: !menuCard.isPinnedMode && !menuCard.isUnpinnedMode
                    icon: "dock_to_bottom"
                    size: 18
                    color: Theme.accent
                }

                Text {
                    text: (menuCard.isPinnedMode || menuCard.isUnpinnedMode)
                        ? (menuCard.md.label || menuCard.md.appId || "Application")
                        : "Dock Settings"
                    font.family: Theme.fontSans
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.glassBorder
            }

            // Launch New Window
            Rectangle {
                visible: menuCard.isPinnedMode || menuCard.isUnpinnedMode
                Layout.fillWidth: true
                height: 30
                radius: Theme.radiusXs
                color: launchM.containsMouse ? Theme.accentSoft : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8
                    MaterialIcon { icon: "open_in_new"; size: 15; color: launchM.containsMouse ? Theme.accent : Theme.textSecondary }
                    Text { text: "New Window"; font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.Medium; color: Theme.textPrimary; Layout.fillWidth: true }
                }
                MouseArea {
                    id: launchM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        menuLayer.launchApp(menuCard.md.appId, menuCard.md.fallbackCmd);
                        ShellState.closePopovers();
                    }
                }
            }

            // Focus / Restore running window
            Rectangle {
                visible: menuCard.hasRunning
                Layout.fillWidth: true
                height: 30
                radius: Theme.radiusXs
                color: focusM.containsMouse ? Theme.accentSoft : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8
                    MaterialIcon { icon: "visibility"; size: 15; color: focusM.containsMouse ? Theme.accent : Theme.textSecondary }
                    Text { text: "Focus Window"; font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.Medium; color: Theme.textPrimary; Layout.fillWidth: true }
                }
                MouseArea {
                    id: focusM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const tl = menuCard.tls[0];
                        if (tl) {
                            if (tl.minimized) tl.minimized = false;
                            tl.activate();
                        }
                        ShellState.closePopovers();
                    }
                }
            }

            // Pin to Dock (unpinned running app)
            Rectangle {
                visible: menuCard.isUnpinnedMode
                Layout.fillWidth: true
                height: 30
                radius: Theme.radiusXs
                color: pinM.containsMouse ? Theme.accentSoft : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8
                    MaterialIcon { icon: "keep"; size: 15; color: Theme.accent }
                    Text { text: "Pin to Dock"; font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.DemiBold; color: Theme.textPrimary; Layout.fillWidth: true }
                }
                MouseArea {
                    id: pinM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        menuLayer.pinRunningToplevel(menuCard.md.toplevel);
                        ShellState.closePopovers();
                    }
                }
            }

            // Reorder Pinned App (Move Left / Right)
            RowLayout {
                visible: menuCard.isPinnedMode && ShellState.pinnedApps.length > 1
                Layout.fillWidth: true
                spacing: 4

                Rectangle {
                    readonly property bool canLeft: (menuCard.md.pinnedIndex || 0) > 0
                    Layout.fillWidth: true
                    height: 28
                    radius: Theme.radiusXs
                    opacity: canLeft ? 1.0 : 0.4
                    color: (canLeft && leftM.containsMouse) ? Theme.glassTileHover : Theme.glassTile
                    Row {
                        anchors.centerIn: parent
                        spacing: 4
                        MaterialIcon { icon: "arrow_back"; size: 14; color: Theme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                        Text { text: "Move Left"; font.family: Theme.fontSans; font.pixelSize: 11; color: Theme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                    }
                    MouseArea {
                        id: leftM; anchors.fill: parent; hoverEnabled: true
                        cursorShape: parent.canLeft ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (parent.canLeft) {
                                ShellState.movePinnedApp(menuCard.md.pinnedIndex, -1);
                                ShellState.closePopovers();
                            }
                        }
                    }
                }

                Rectangle {
                    readonly property bool canRight: (menuCard.md.pinnedIndex || 0) < (ShellState.pinnedApps.length - 1)
                    Layout.fillWidth: true
                    height: 28
                    radius: Theme.radiusXs
                    opacity: canRight ? 1.0 : 0.4
                    color: (canRight && rightM.containsMouse) ? Theme.glassTileHover : Theme.glassTile
                    Row {
                        anchors.centerIn: parent
                        spacing: 4
                        Text { text: "Move Right"; font.family: Theme.fontSans; font.pixelSize: 11; color: Theme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                        MaterialIcon { icon: "arrow_forward"; size: 14; color: Theme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                    }
                    MouseArea {
                        id: rightM; anchors.fill: parent; hoverEnabled: true
                        cursorShape: parent.canRight ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (parent.canRight) {
                                ShellState.movePinnedApp(menuCard.md.pinnedIndex, 1);
                                ShellState.closePopovers();
                            }
                        }
                    }
                }
            }

            // Unpin from Dock (pinned app)
            Rectangle {
                visible: menuCard.isPinnedMode
                Layout.fillWidth: true
                height: 30
                radius: Theme.radiusXs
                color: unpinM.containsMouse ? Theme.dangerSoft : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8
                    MaterialIcon { icon: "keep_off"; size: 15; color: unpinM.containsMouse ? Theme.red : Theme.textSecondary }
                    Text { text: "Unpin from Dock"; font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.Medium; color: unpinM.containsMouse ? Theme.red : Theme.textPrimary; Layout.fillWidth: true }
                }
                MouseArea {
                    id: unpinM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        ShellState.unpinApp(menuCard.md.appId);
                        ShellState.closePopovers();
                    }
                }
            }

            // Close Window(s)
            Rectangle {
                visible: menuCard.hasRunning
                Layout.fillWidth: true
                height: 30
                radius: Theme.radiusXs
                color: closeM.containsMouse ? Theme.dangerSoft : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8
                    MaterialIcon { icon: "close"; size: 15; color: Theme.red }
                    Text {
                        text: menuCard.tls.length > 1 ? ("Close All (" + menuCard.tls.length + ")") : "Close Window"
                        font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.Medium
                        color: Theme.red
                        Layout.fillWidth: true
                    }
                }
                MouseArea {
                    id: closeM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        for (let i = 0; i < menuCard.tls.length; i++) {
                            if (menuCard.tls[i]) menuCard.tls[i].close();
                        }
                        ShellState.closePopovers();
                    }
                }
            }

            Rectangle {
                visible: menuCard.isPinnedMode || menuCard.isUnpinnedMode
                Layout.fillWidth: true
                height: 1
                color: Theme.glassBorder
                Layout.topMargin: 2
                Layout.bottomMargin: 2
            }

            // Auto-Hide Dock Toggle
            Rectangle {
                Layout.fillWidth: true
                height: 30
                radius: Theme.radiusXs
                color: ahM.containsMouse ? Theme.glassTileHover : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8
                    MaterialIcon { icon: "vertical_align_bottom"; size: 15; color: ShellState.dockAutoHide ? Theme.accent : Theme.textSecondary }
                    Text { text: "Auto-Hide Dock"; font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.Medium; color: Theme.textPrimary; Layout.fillWidth: true }
                    Rectangle {
                        width: 30; height: 16; radius: 8
                        color: ShellState.dockAutoHide ? Theme.accent : Theme.switchTrackOff
                        Rectangle {
                            width: 12; height: 12; radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            x: ShellState.dockAutoHide ? 16 : 2
                            color: ShellState.dockAutoHide ? Theme.accentFg : Theme.switchKnobOff
                            Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        }
                    }
                }
                MouseArea {
                    id: ahM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: ShellState.toggleDockAutoHide()
                }
            }

            // Liquid Glass Toggle
            Rectangle {
                Layout.fillWidth: true
                height: 30
                radius: Theme.radiusXs
                color: lgM.containsMouse ? Theme.glassTileHover : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8
                    MaterialIcon { icon: "lens_blur"; size: 15; color: ShellState.liquidGlassEnabled ? Theme.accent : Theme.textSecondary }
                    Text { text: "Liquid Glass"; font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.Medium; color: Theme.textPrimary; Layout.fillWidth: true }
                    Rectangle {
                        width: 30; height: 16; radius: 8
                        color: ShellState.liquidGlassEnabled ? Theme.accent : Theme.switchTrackOff
                        Rectangle {
                            width: 12; height: 12; radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            x: ShellState.liquidGlassEnabled ? 16 : 2
                            color: ShellState.liquidGlassEnabled ? Theme.accentFg : Theme.switchKnobOff
                            Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        }
                    }
                }
                MouseArea {
                    id: lgM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: ShellState.toggleLiquidGlass()
                }
            }

            // Reset Default Pinned Apps (shown in Dock Settings mode)
            Rectangle {
                visible: !menuCard.isPinnedMode && !menuCard.isUnpinnedMode
                Layout.fillWidth: true
                height: 30
                radius: Theme.radiusXs
                color: rstM.containsMouse ? Theme.glassTileHover : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8
                    MaterialIcon { icon: "restart_alt"; size: 15; color: Theme.textSecondary }
                    Text { text: "Reset Pinned Apps"; font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.Medium; color: Theme.textPrimary; Layout.fillWidth: true }
                }
                MouseArea {
                    id: rstM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        ShellState.resetPinnedApps();
                        ShellState.closePopovers();
                    }
                }
            }
        }
    }
}
