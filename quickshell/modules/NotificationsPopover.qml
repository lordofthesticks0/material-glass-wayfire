import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"
import "../components"

Item {
    id: notifWin

    required property var backdrop
    required property bool revealed

    visible: ShellState.activePopover === "notifications"

    onVisibleChanged: {
        if (visible) card.forceActiveFocus();
    }

    GlassCard {
        id: card
        anchors.left: parent.left
        anchors.leftMargin: 20
        anchors.top: parent.top
        anchors.topMargin: Theme.barHeight + 240
        width: 340
        height: Math.min(410, Math.max(240, parent.height - (Theme.barHeight + 260)))
        radius: Theme.radiusLg
        elevated: true
        borderAlpha: 0.24
        backdrop: notifWin.backdrop
        opacity: notifWin.revealed ? 1.0 : 0.0
        scale: notifWin.revealed ? 1.0 : 0.96
        transformOrigin: Item.TopLeft

        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutBack } }

        MouseArea { anchors.fill: parent }
        Keys.onEscapePressed: ShellState.closePopovers()

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "Notifications"
                    font.family: Theme.fontSans
                    font.pixelSize: 14
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                    Layout.fillWidth: true
                }

                // DND Pill
                Rectangle {
                    implicitWidth: dndRow.implicitWidth + 14
                    Layout.preferredHeight: 24
                    radius: Theme.radiusPill
                    color: ShellState.dnd ? Qt.rgba(Theme.purple.r, Theme.purple.g, Theme.purple.b, Theme.isLight ? 0.20 : 0.25) : Theme.glassTile
                    border.width: 1
                    border.color: ShellState.dnd ? Theme.purple : Theme.glassBorder

                    Row {
                        id: dndRow
                        anchors.centerIn: parent
                        spacing: 4
                        MaterialIcon {
                            icon: "do_not_disturb_on"
                            size: 13
                            color: ShellState.dnd ? Theme.purple : Theme.textSecondary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: "DND"
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: Theme.textPrimary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.dnd = !ShellState.dnd
                    }
                }

                // Clear All
                Rectangle {
                    visible: NotifService.history.length > 0
                    Layout.preferredWidth: 52
                    Layout.preferredHeight: 24
                    radius: Theme.radiusPill
                    color: clrM.containsMouse ? Theme.glassTileHover : Theme.glassTile
                    border.width: 1
                    border.color: Theme.glassBorder

                    Text {
                        anchors.centerIn: parent
                        text: "Clear"
                        font.family: Theme.fontSans
                        font.pixelSize: 11
                        color: Theme.textSecondary
                    }

                    MouseArea {
                        id: clrM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: NotifService.clearAll()
                    }
                }
            }

            // Notification List / Empty State
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Column {
                    visible: NotifService.history.length === 0
                    anchors.centerIn: parent
                    spacing: 8

                    MaterialIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        icon: ShellState.dnd ? "notifications_off" : "notifications_none"
                        size: 38
                        color: Theme.textMuted
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: ShellState.dnd ? "Do Not Disturb is On" : "No Notifications"
                        font.family: Theme.fontSans
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Theme.textSecondary
                    }
                }

                ListView {
                    visible: NotifService.history.length > 0
                    anchors.fill: parent
                    spacing: 8
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: NotifService.history

                    delegate: Rectangle {
                        required property var modelData
                        width: ListView.view.width
                        implicitHeight: nCol.implicitHeight + 18
                        radius: Theme.radiusSm
                        color: Theme.glassTile
                        border.width: 1
                        border.color: Theme.glassBorder

                        Column {
                            id: nCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 10
                            spacing: 3

                            RowLayout {
                                width: parent.width

                                Text {
                                    text: modelData.appName
                                    font.family: Theme.fontSans
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    color: Theme.accent
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: modelData.time
                                    font.family: Theme.fontMono
                                    font.pixelSize: 10
                                    color: Theme.textMuted
                                }

                                MaterialIcon {
                                    icon: "close"
                                    size: 14
                                    color: Theme.textMuted

                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: NotifService.dismiss(modelData.id)
                                    }
                                }
                            }

                            Text {
                                visible: modelData.summary !== ""
                                text: modelData.summary
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.weight: Font.Bold
                                color: Theme.textPrimary
                                width: parent.width
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: modelData.body !== ""
                                text: modelData.body
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                color: Theme.textSecondary
                                width: parent.width
                                wrapMode: Text.WordWrap
                                maximumLineCount: 3
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }
}
