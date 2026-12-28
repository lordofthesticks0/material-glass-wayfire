import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"
import "../components"

Item {
    id: sysMenuWin

    required property var backdrop
    required property bool revealed

    visible: ShellState.activePopover === "system" || card.opacity > 0.004

    GlassCard {
        id: card
        anchors.top: parent.top
        anchors.topMargin: Theme.barHeight + 10
        anchors.left: parent.left
        anchors.leftMargin: 12
        width: 274
        implicitHeight: menuCol.implicitHeight + 24
        radius: Theme.radiusLg
        elevated: true
        borderAlpha: 0.24
        backdrop: sysMenuWin.backdrop
        bouncyReveal: true
        revealed: sysMenuWin.revealed
        revealEdge: Item.TopLeft

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: menuCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 6

            // ABOUT THIS MACHINE CARD
            Rectangle {
                id: aboutCard
                Layout.fillWidth: true
                implicitHeight: 62
                radius: Theme.radiusMd
                color: Theme.glassTile
                border.width: 1
                border.color: Theme.glassBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 11
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 40; Layout.preferredHeight: 40; radius: 12
                        color: Theme.accentSoft
                        border.width: 1; border.color: Theme.accentBorder
                        FedoraLogo {
                            anchors.centerIn: parent
                            size: 26
                        }
                    }

                    Column {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2
                        Text {
                            text: "Fedora 44"
                            font.family: Theme.fontSans; font.pixelSize: 13; font.weight: Font.Bold
                            color: Theme.textPrimary
                        }
                        Text {
                            text: SystemService.userName + "@" + SystemService.hostName
                            font.family: Theme.fontMono; font.pixelSize: 10
                            color: Theme.textSecondary
                            elide: Text.ElideRight; width: parent.width
                        }
                    }
                }
            }

            // MENU ACTIONS
            Repeater {
                model: [
                    { label: "Overview", hint: "Super+`", ic: "view_cozy", act: "overview" },
                    { label: "Window Spread", hint: "Super+S", ic: "grid_view", act: "scale" },
                    { label: "Toggle Widgets", hint: "Super+W", ic: "widgets", act: "widgets" },
                    { label: "Wayfire Config Manager", hint: "WCM", ic: "tune", act: "wcm" },
                    { label: "System Settings", hint: "GNOME", ic: "settings", act: "settings" },
                    { label: "Reload Shell", hint: "QS", ic: "refresh", act: "reload" }
                ]

                Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    height: 32
                    radius: Theme.radiusXs
                    color: itemM.containsMouse ? Theme.accentSoft : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10

                        MaterialIcon {
                            icon: modelData.ic
                            size: 16
                            color: itemM.containsMouse ? Theme.accent : Theme.textSecondary
                        }
                        Text {
                            text: modelData.label
                            font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.Medium
                            color: Theme.textPrimary
                            Layout.fillWidth: true
                        }
                        Text {
                            text: modelData.hint
                            font.family: Theme.fontMono; font.pixelSize: 10
                            color: Theme.textMuted
                        }
                    }

                    MouseArea {
                        id: itemM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            ShellState.closePopovers();
                            if (modelData.act === "overview") WayfireService.toggleOverview();
                            else if (modelData.act === "scale") WayfireService.toggleScale();
                            else if (modelData.act === "widgets") ShellState.widgetsVisible = !ShellState.widgetsVisible;
                            else if (modelData.act === "wcm") Quickshell.execDetached(["wcm"]);
                            else if (modelData.act === "settings") Quickshell.execDetached(["gnome-control-center"]);
                            else if (modelData.act === "reload") Quickshell.reload(false);
                        }
                    }
                }
            }
        }
    }
}
