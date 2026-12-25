import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"
import "../components"

Item {
    id: weatherWin

    required property var backdrop
    required property bool revealed

    visible: ShellState.activePopover === "weather"

    GlassCard {
        id: card
        x: Math.max(12, Math.min(parent.width - width - 12, ShellState.weatherAnchorX))
        y: Theme.barHeight + 10
        width: 318
        implicitHeight: contentCol.implicitHeight + 28
        radius: Theme.radiusLg
        elevated: true
        borderAlpha: 0.24
        backdrop: weatherWin.backdrop
        opacity: weatherWin.revealed ? 1.0 : 0.0
        scale: weatherWin.revealed ? 1.0 : 0.96
        transformOrigin: Item.TopLeft

        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutBack } }

        // Absorb clicks inside popover
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 12

            // HERO HEADER: Icon badge + Temperature + Location + Refresh pill
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 56
                    Layout.preferredHeight: 56
                    radius: 16
                    color: Theme.accentSoft
                    border.width: 1
                    border.color: Theme.accentBorder

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: SystemService.weatherIcon
                        size: 32
                        color: Theme.accent
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: SystemService.weatherTemp
                            font.family: Theme.fontSans
                            font.pixelSize: 28
                            font.weight: Font.Bold
                            color: Theme.textPrimary
                        }

                        Rectangle {
                            visible: SystemService.weatherLoaded && SystemService.weatherHigh !== "--"
                            implicitWidth: hlText.implicitWidth + 10
                            implicitHeight: 19
                            radius: Theme.radiusPill
                            color: Theme.glassTile
                            border.width: 1
                            border.color: Theme.glassBorder
                            Layout.alignment: Qt.AlignVCenter

                            Text {
                                id: hlText
                                anchors.centerIn: parent
                                text: "H " + SystemService.weatherHigh + " · L " + SystemService.weatherLow
                                font.family: Theme.fontMono
                                font.pixelSize: 10
                                color: Theme.textSecondary
                            }
                        }

                        Item { Layout.fillWidth: true }

                        // Refresh pill
                        Rectangle {
                            implicitWidth: refRow.implicitWidth + 10
                            implicitHeight: 22
                            radius: Theme.radiusPill
                            color: refMouse.containsMouse ? Theme.glassTileHover : Theme.glassTile
                            border.width: 1
                            border.color: Theme.glassBorder
                            Layout.alignment: Qt.AlignTop

                            Row {
                                id: refRow
                                anchors.centerIn: parent
                                spacing: 4

                                MaterialIcon {
                                    id: refIcon
                                    icon: "refresh"
                                    size: 12
                                    color: SystemService.weatherLoading ? Theme.accent : Theme.textSecondary
                                    anchors.verticalCenter: parent.verticalCenter

                                    RotationAnimation on rotation {
                                        from: 0
                                        to: 360
                                        duration: 900
                                        loops: Animation.Infinite
                                        running: SystemService.weatherLoading
                                        onStopped: refIcon.rotation = 0
                                    }
                                }

                                Text {
                                    visible: SystemService.weatherUpdated !== "" && !SystemService.weatherLoading
                                    text: SystemService.weatherUpdated
                                    font.family: Theme.fontMono
                                    font.pixelSize: 9
                                    color: Theme.textMuted
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                id: refMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: SystemService.refreshWeather()
                            }
                        }
                    }

                    Text {
                        text: SystemService.weatherRegion !== ""
                            ? (SystemService.weatherCity + ", " + SystemService.weatherRegion)
                            : SystemService.weatherCity
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.textSecondary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        text: SystemService.weatherDesc
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        color: Theme.textPrimary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            // 2x2 DETAILED METRICS GRID
            GridLayout {
                visible: SystemService.weatherLoaded
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 8
                rowSpacing: 8

                Repeater {
                    model: [
                        { ic: "thermostat", label: "Feels Like", val: SystemService.weatherFeels },
                        { ic: "water_drop", label: "Humidity", val: SystemService.weatherHumidity },
                        { ic: "air", label: "Wind", val: SystemService.weatherWind },
                        { ic: "wb_sunny", label: "UV · Vis", val: "UV " + SystemService.weatherUv + " · " + SystemService.weatherVisibility }
                    ]

                    Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 48
                        radius: Theme.radiusSm
                        color: Theme.glassTile
                        border.width: 1
                        border.color: Theme.glassBorder

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            MaterialIcon {
                                icon: modelData.ic
                                size: 17
                                color: Theme.accent
                            }

                            Column {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    text: modelData.label
                                    font.family: Theme.fontSans
                                    font.pixelSize: 10
                                    color: Theme.textMuted
                                }

                                Text {
                                    text: modelData.val
                                    font.family: Theme.fontSans
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: Theme.textPrimary
                                    elide: Text.ElideRight
                                    width: parent.width
                                }
                            }
                        }
                    }
                }
            }

            // SUNRISE / SUNSET & PRESSURE STRIP
            Rectangle {
                visible: SystemService.weatherLoaded
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: Theme.radiusSm
                color: Theme.glassTile
                border.width: 1
                border.color: Theme.glassBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    Row {
                        spacing: 4
                        MaterialIcon {
                            icon: "wb_twilight"
                            size: 14
                            color: Theme.amber
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: SystemService.weatherSunrise
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            color: Theme.textSecondary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Row {
                        spacing: 4
                        MaterialIcon {
                            icon: "nights_stay"
                            size: 14
                            color: Theme.purple
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: SystemService.weatherSunset
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            color: Theme.textSecondary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: SystemService.weatherPressure
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        color: Theme.textMuted
                    }
                }
            }

            // 3-DAY FORECAST
            Rectangle {
                visible: SystemService.weatherLoaded && SystemService.weatherForecast && SystemService.weatherForecast.length > 0
                Layout.fillWidth: true
                implicitHeight: fcCol.implicitHeight + 16
                radius: Theme.radiusMd
                color: Theme.glassTile
                border.width: 1
                border.color: Theme.glassBorder

                ColumnLayout {
                    id: fcCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8
                    spacing: 4

                    Repeater {
                        model: SystemService.weatherForecast

                        ColumnLayout {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            spacing: 4

                            Rectangle {
                                visible: index > 0
                                Layout.fillWidth: true
                                Layout.preferredHeight: 1
                                color: Theme.glassBorder
                                opacity: 0.55
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                spacing: 8

                                Text {
                                    text: modelData.label
                                    font.family: Theme.fontSans
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: index === 0 ? Theme.accent : Theme.textPrimary
                                    Layout.preferredWidth: 68
                                }

                                MaterialIcon {
                                    icon: modelData.icon
                                    size: 16
                                    color: Theme.textPrimary
                                }

                                Text {
                                    text: modelData.desc
                                    font.family: Theme.fontSans
                                    font.pixelSize: 11
                                    color: Theme.textSecondary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: modelData.low
                                    font.family: Theme.fontMono
                                    font.pixelSize: 11
                                    color: Theme.textMuted
                                }

                                Text {
                                    text: modelData.high
                                    font.family: Theme.fontMono
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: Theme.textPrimary
                                }
                            }
                        }
                    }
                }
            }

            // LOADING / OFFLINE FALLBACK
            Rectangle {
                visible: !SystemService.weatherLoaded
                Layout.fillWidth: true
                Layout.preferredHeight: 76
                radius: Theme.radiusSm
                color: Qt.rgba(0, 0, 0, 0.22)
                border.width: 1
                border.color: Theme.glassBorder

                Column {
                    anchors.centerIn: parent
                    spacing: 4

                    MaterialIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        icon: SystemService.weatherLoading ? "hourglass_top" : "cloud_off"
                        size: 20
                        color: SystemService.weatherLoading ? Theme.accent : Theme.textMuted
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: SystemService.weatherLoading ? "Fetching weather..." : "Weather unavailable — click refresh"
                        font.family: Theme.fontSans
                        font.pixelSize: 11
                        color: Theme.textSecondary
                    }
                }
            }
        }
    }
}
