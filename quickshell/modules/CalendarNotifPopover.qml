import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"
import "../components"

Item {
    id: calWin

    required property var backdrop
    required property bool revealed

    visible: ShellState.activePopover === "calendar"

    property int monthOffset: 0

    readonly property date viewDate: {
        const d = new Date(SystemService.now.getFullYear(), SystemService.now.getMonth() + monthOffset, 1);
        return d;
    }

    readonly property var calendarCells: {
        const year = viewDate.getFullYear();
        const month = viewDate.getMonth();
        const firstDay = new Date(year, month, 1);
        // Monday-start index (0..6)
        const startPad = (firstDay.getDay() + 6) % 7;
        const daysInMonth = new Date(year, month + 1, 0).getDate();
        const prevMonthDays = new Date(year, month, 0).getDate();
        const today = SystemService.now;

        const cells = [];
        for (let i = startPad - 1; i >= 0; i--) {
            cells.push({ day: prevMonthDays - i, current: false, isToday: false });
        }
        for (let d = 1; d <= daysInMonth; d++) {
            const isT = (d === today.getDate() && month === today.getMonth() && year === today.getFullYear());
            cells.push({ day: d, current: true, isToday: isT });
        }
        while (cells.length < 42) {
            cells.push({ day: cells.length - (startPad + daysInMonth) + 1, current: false, isToday: false });
        }
        return cells;
    }

    GlassCard {
        anchors.top: parent.top
        anchors.topMargin: Theme.barHeight + 10
        anchors.horizontalCenter: parent.horizontalCenter
        width: 632
        height: 396
        radius: Theme.radiusLg
        elevated: true
        borderAlpha: 0.24
        backdrop: calWin.backdrop
        opacity: calWin.revealed ? 1.0 : 0.0
        scale: calWin.revealed ? 1.0 : 0.96
        transformOrigin: Item.Top

        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutBack } }

        MouseArea { anchors.fill: parent }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 16

            // LEFT PANE: NOTIFICATION CENTER
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "Notifications"
                        font.family: Theme.fontSans; font.pixelSize: 14; font.weight: Font.Bold
                        color: Theme.textPrimary
                        Layout.fillWidth: true
                    }

                    // DND Pill
                    Rectangle {
                        implicitWidth: dndRow.implicitWidth + 14
                        implicitHeight: 24
                        radius: Theme.radiusPill
                        color: ShellState.dnd ? Qt.rgba(0.78, 0.47, 0.87, 0.25) : Theme.glassTile
                        border.width: 1
                        border.color: ShellState.dnd ? Theme.purple : Theme.glassBorder

                        Row {
                            id: dndRow
                            anchors.centerIn: parent
                            spacing: 4
                            MaterialIcon { icon: "do_not_disturb_on"; size: 13; color: ShellState.dnd ? Theme.purple : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                            Text { text: "DND"; font.family: Theme.fontSans; font.pixelSize: 11; font.weight: Font.Medium; color: Theme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: ShellState.dnd = !ShellState.dnd
                        }
                    }

                    // Clear All
                    Rectangle {
                        visible: NotifService.history.length > 0
                        implicitWidth: 52; implicitHeight: 24; radius: Theme.radiusPill
                        color: clrM.containsMouse ? Theme.glassTileHover : Theme.glassTile
                        border.width: 1; border.color: Theme.glassBorder
                        Text { anchors.centerIn: parent; text: "Clear"; font.family: Theme.fontSans; font.pixelSize: 11; color: Theme.textSecondary }
                        MouseArea {
                            id: clrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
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
                            font.family: Theme.fontSans; font.pixelSize: 13; font.weight: Font.Medium
                            color: Theme.textSecondary
                        }
                    }

                    ListView {
                        visible: NotifService.history.length > 0
                        anchors.fill: parent
                        spacing: 8
                        clip: true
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
                                        font.family: Theme.fontSans; font.pixelSize: 10; font.weight: Font.DemiBold
                                        color: Theme.accent
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        text: modelData.time
                                        font.family: Theme.fontMono; font.pixelSize: 10
                                        color: Theme.textMuted
                                    }
                                    MaterialIcon {
                                        icon: "close"; size: 14; color: Theme.textMuted
                                        MouseArea {
                                            anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                                            onClicked: NotifService.dismiss(modelData.id)
                                        }
                                    }
                                }

                                Text {
                                    visible: modelData.summary !== ""
                                    text: modelData.summary
                                    font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.Bold
                                    color: Theme.textPrimary
                                    width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                                }

                                Text {
                                    visible: modelData.body !== ""
                                    text: modelData.body
                                    font.family: Theme.fontSans; font.pixelSize: 12
                                    color: Theme.textSecondary
                                    width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 3; elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }

            // VERTICAL DIVIDER
            Rectangle {
                width: 1
                Layout.fillHeight: true
                color: Theme.glassBorder
            }

            // RIGHT PANE: GNOME-STYLE INTERACTIVE CALENDAR
            ColumnLayout {
                Layout.preferredWidth: 274
                Layout.fillHeight: true
                spacing: 10

                // Big Today Header
                Column {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: Qt.formatDateTime(SystemService.now, "dddd")
                        font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.DemiBold
                        color: Theme.accent
                    }
                    Text {
                        text: Qt.formatDateTime(SystemService.now, "MMMM d, yyyy")
                        font.family: Theme.fontSans; font.pixelSize: 18; font.weight: Font.Bold
                        color: Theme.textPrimary
                    }
                }

                // Month Navigation Row
                RowLayout {
                    Layout.fillWidth: true
                    Rectangle {
                        width: 26; height: 26; radius: 13
                        color: prevM.containsMouse ? Theme.glassTileHover : Theme.glassTile
                        MaterialIcon { anchors.centerIn: parent; icon: "chevron_left"; size: 18; color: Theme.textPrimary }
                        MouseArea { id: prevM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: calWin.monthOffset -= 1 }
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: Qt.formatDateTime(calWin.viewDate, "MMMM yyyy")
                        font.family: Theme.fontSans; font.pixelSize: 13; font.weight: Font.DemiBold
                        color: Theme.textPrimary
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: calWin.monthOffset = 0
                        }
                    }

                    Rectangle {
                        width: 26; height: 26; radius: 13
                        color: nextM.containsMouse ? Theme.glassTileHover : Theme.glassTile
                        MaterialIcon { anchors.centerIn: parent; icon: "chevron_right"; size: 18; color: Theme.textPrimary }
                        MouseArea { id: nextM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: calWin.monthOffset += 1 }
                    }
                }

                // Weekday Labels
                Grid {
                    Layout.fillWidth: true
                    columns: 7
                    Repeater {
                        model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                        Text {
                            required property string modelData
                            width: 38; height: 20
                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                            text: modelData
                            font.family: Theme.fontSans; font.pixelSize: 10; font.weight: Font.DemiBold
                            color: Theme.textMuted
                        }
                    }
                }

                // Day Cells
                Grid {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    columns: 7
                    rowSpacing: 4

                    Repeater {
                        model: calWin.calendarCells

                        Item {
                            required property var modelData
                            width: 38
                            height: 30

                            Rectangle {
                                anchors.centerIn: parent
                                width: 28; height: 28; radius: 14
                                color: modelData.isToday ? Theme.accent : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: String(modelData.day)
                                    font.family: Theme.fontSans
                                    font.pixelSize: 12
                                    font.weight: modelData.isToday ? Font.Bold : Font.Normal
                                    color: modelData.isToday
                                        ? "#0e1118"
                                        : (modelData.current ? Theme.textPrimary : Theme.textMuted)
                                    opacity: modelData.current ? 1.0 : 0.45
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
