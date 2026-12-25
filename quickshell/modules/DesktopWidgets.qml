import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "../services"
import "../components"

PanelWindow {
    id: widgetLayer

    required property ShellScreen targetScreen
    screen: targetScreen

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    margins {
        top: Theme.barHeight + 16
        bottom: 24
        left: 20
        right: 20
    }

    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    // Keep always mapped so toggling widgets never triggers Qt 6.11.3 Wayland remap crashes
    visible: true

    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "material-glass-widget"
    WlrLayershell.keyboardFocus: ShellState.widgetsVisible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    LiquidGlassBackdrop {
        id: widgetBackdrop
        targetScreen: widgetLayer.targetScreen
        useScreencopy: false
        blurStrength: 0.85
        blurMax: 24
    }

    Item {
        id: zeroMask
        width: 0
        height: 0
    }

    // Only intercept clicks over the left & right widget columns when visible
    mask: Region {
        Region { item: ShellState.widgetsVisible ? leftCol : zeroMask }
        Region { item: ShellState.widgetsVisible ? rightCol : zeroMask }
    }

    // LEFT WIDGET STACK: Hero Clock + Weather + Editable Scratchpad Notes
    Column {
        id: leftCol
        visible: ShellState.widgetsVisible
        anchors.left: parent.left
        anchors.top: parent.top
        width: 296
        spacing: 14

        // 1. HERO CLOCK & GREETING WIDGET
        GlassCard {
            width: parent.width
            height: 142
            widgetSurface: true
            radius: Theme.radiusLg
            backdrop: widgetBackdrop
            windowOffsetX: widgetLayer.margins.left
            windowOffsetY: widgetLayer.margins.top

            Column {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 4

                RowLayout {
                    width: parent.width

                    Text {
                        text: SystemService.greeting() + ", " + SystemService.userName
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Theme.accent
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        implicitWidth: upText.implicitWidth + 12
                        implicitHeight: 20
                        radius: Theme.radiusPill
                        color: Theme.glassTile
                        border.width: 1
                        border.color: Theme.glassBorder

                        Text {
                            id: upText
                            anchors.centerIn: parent
                            text: "up " + SystemService.uptimeText
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            color: Theme.textSecondary
                        }
                    }
                }

                Row {
                    spacing: 4
                    Text {
                        text: Qt.formatDateTime(SystemService.now, "HH:mm")
                        font.family: Theme.fontSans
                        font.pixelSize: 48
                        font.weight: Font.Bold
                        color: Theme.textPrimary
                    }
                    Text {
                        text: Qt.formatDateTime(SystemService.now, "ss")
                        font.family: Theme.fontMono
                        font.pixelSize: 16
                        font.weight: Font.Medium
                        color: Theme.textMuted
                        anchors.baseline: parent.children[0].baseline
                    }
                }

                Text {
                    text: Qt.formatDateTime(SystemService.now, "dddd, MMMM d")
                    font.family: Theme.fontSans
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                }
            }
        }

        // 2. WEATHER & ATMOSPHERE WIDGET
        GlassCard {
            width: parent.width
            height: 112
            widgetSurface: true
            radius: Theme.radiusLg
            backdrop: widgetBackdrop
            windowOffsetX: widgetLayer.margins.left
            windowOffsetY: widgetLayer.margins.top

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: SystemService.refreshWeather()
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 14

                Rectangle {
                    width: 58
                    height: 58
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

                Column {
                    Layout.fillWidth: true
                    spacing: 2

                    Row {
                        spacing: 8
                        Text {
                            text: SystemService.weatherTemp
                            font.family: Theme.fontSans
                            font.pixelSize: 28
                            font.weight: Font.Bold
                            color: Theme.textPrimary
                        }
                        Text {
                            text: SystemService.weatherCity
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Theme.textSecondary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Text {
                        text: SystemService.weatherDesc
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        color: Theme.textPrimary
                        elide: Text.ElideRight
                        width: parent.width
                    }

                    Row {
                        spacing: 10
                        Text {
                            text: "Feels " + SystemService.weatherFeels
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            color: Theme.textMuted
                        }
                        Text {
                            text: "Hum " + SystemService.weatherHumidity
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            color: Theme.textMuted
                        }
                    }
                }
            }
        }

        // 3. PERSISTENT SCRATCHPAD / STICKY NOTES WIDGET
        GlassCard {
            width: parent.width
            height: 182
            widgetSurface: true
            radius: Theme.radiusLg
            backdrop: widgetBackdrop
            windowOffsetX: widgetLayer.margins.left
            windowOffsetY: widgetLayer.margins.top

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true

                    // Subtle macOS traffic-light dots
                    Row {
                        spacing: 5
                        Rectangle { width: 8; height: 8; radius: 4; color: Theme.trafficRed }
                        Rectangle { width: 8; height: 8; radius: 4; color: Theme.trafficYellow }
                        Rectangle { width: 8; height: 8; radius: 4; color: Theme.trafficGreen }
                    }

                    Text {
                        text: "Quick Notes"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                        Layout.leftMargin: 6
                        Layout.fillWidth: true
                    }

                    Text {
                        id: saveBadge
                        text: noteSaveDebounce.running ? "Saving..." : "Saved"
                        font.family: Theme.fontSans
                        font.pixelSize: 10
                        color: Theme.textMuted
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radiusSm
                    color: Qt.rgba(0, 0, 0, 0.22)
                    border.width: 1
                    border.color: noteEditor.activeFocus ? Theme.accentBorder : Theme.glassBorder

                    Flickable {
                        anchors.fill: parent
                        anchors.margins: 8
                        contentHeight: noteEditor.contentHeight
                        clip: true

                        TextEdit {
                            id: noteEditor
                            width: parent.width
                            text: ShellState.noteText
                            color: Theme.textPrimary
                            selectionColor: Theme.accentStrong
                            selectedTextColor: Theme.textPrimary
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            wrapMode: TextEdit.Wrap
                            onTextChanged: {
                                if (text !== ShellState.noteText) {
                                    noteSaveDebounce.restart();
                                }
                            }
                        }
                    }

                    Timer {
                        id: noteSaveDebounce
                        interval: 600
                        onTriggered: ShellState.saveNote(noteEditor.text)
                    }
                }
            }
        }
    }

    // RIGHT WIDGET STACK: System Telemetry Rings + Now Playing Media + Wallpaper & Quick Actions
    Column {
        id: rightCol
        visible: ShellState.widgetsVisible
        anchors.right: parent.right
        anchors.top: parent.top
        width: 306
        spacing: 14

        // 4. SYSTEM TELEMETRY RINGS WIDGET
        GlassCard {
            width: parent.width
            height: 148
            widgetSurface: true
            radius: Theme.radiusLg
            backdrop: widgetBackdrop
            windowOffsetX: widgetLayer.margins.left
            windowOffsetY: widgetLayer.margins.top

            Column {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                RowLayout {
                    width: parent.width

                    Text {
                        text: "System Telemetry"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        visible: SystemService.cpuTemp > 0
                        implicitWidth: tempLabel.implicitWidth + 12
                        implicitHeight: 20
                        radius: Theme.radiusPill
                        color: SystemService.cpuTemp >= 80 ? Qt.rgba(1, 0.39, 0.44, 0.25) : Theme.glassTile
                        border.width: 1
                        border.color: SystemService.cpuTemp >= 80 ? Theme.red : Theme.glassBorder

                        Text {
                            id: tempLabel
                            anchors.centerIn: parent
                            text: SystemService.cpuTemp + "°C"
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            color: SystemService.cpuTemp >= 80 ? Theme.red : Theme.textSecondary
                        }
                    }
                }

                RowLayout {
                    width: parent.width

                    CircularGauge {
                        Layout.fillWidth: true
                        value: SystemService.cpuUsage
                        label: "CPU"
                        icon: "memory"
                        ringColor: Theme.accent
                    }

                    CircularGauge {
                        Layout.fillWidth: true
                        value: SystemService.ramUsage
                        label: "RAM"
                        icon: "developer_board"
                        ringColor: Theme.purple
                    }

                    CircularGauge {
                        Layout.fillWidth: true
                        value: SystemService.diskUsage
                        label: "DISK"
                        icon: "hard_drive"
                        ringColor: Theme.cyan
                    }

                    CircularGauge {
                        Layout.fillWidth: true
                        value: SystemService.batteryPercent / 100.0
                        label: SystemService.batteryCharging ? "CHG" : "BAT"
                        icon: SystemService.batteryCharging ? "bolt" : "battery_std"
                        ringColor: SystemService.batteryPercent <= 20 ? Theme.red : Theme.green
                    }
                }
            }
        }

        // 5. NOW PLAYING MEDIA & AUDIO VISUALIZER WIDGET
        GlassCard {
            width: parent.width
            height: 132
            widgetSurface: true
            radius: Theme.radiusLg
            backdrop: widgetBackdrop
            windowOffsetX: widgetLayer.margins.left
            windowOffsetY: widgetLayer.margins.top

            RowLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 12

                // Album Art or Stylish Vinyl Placeholder
                ClippingRectangle {
                    width: 84
                    height: 84
                    radius: 14
                    color: Theme.glassTile
                    border.width: 1
                    border.color: Theme.glassBorder

                    Image {
                        anchors.fill: parent
                        source: SystemService.mediaArtUrl
                        fillMode: Image.PreserveAspectCrop
                        visible: SystemService.mediaArtUrl !== ""
                    }

                    MaterialIcon {
                        anchors.centerIn: parent
                        visible: SystemService.mediaArtUrl === ""
                        icon: "album"
                        size: 36
                        color: Theme.accent
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 4

                    Text {
                        text: SystemService.mediaTitle
                        font.family: Theme.fontSans
                        font.pixelSize: 14
                        font.weight: Font.Bold
                        color: Theme.textPrimary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        text: SystemService.mediaArtist !== "" ? SystemService.mediaArtist : "Play music to control here"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        color: Theme.textSecondary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    // Mini reactive equalizer bars
                    Row {
                        spacing: 3
                        height: 16
                        Layout.topMargin: 2

                        Repeater {
                            model: 12
                            Rectangle {
                                required property int index
                                readonly property real phase: Math.abs(Math.sin((index * 0.72) + (eqTick.step * 0.45)))
                                readonly property real amp: SystemService.mediaPlaying
                                    ? Math.max(0.22, Math.min(1.0, (SystemService.audioPeak > 0.02 ? SystemService.audioPeak * 1.4 : 0.7) * phase + 0.18))
                                    : 0.18
                                width: 4
                                height: Math.max(3, 15 * amp)
                                radius: 2
                                anchors.bottom: parent.bottom
                                color: SystemService.mediaPlaying ? Theme.accent : Theme.glassBorderStrong

                                Behavior on height { NumberAnimation { duration: 110; easing.type: Easing.OutQuad } }
                            }
                        }

                        Timer {
                            id: eqTick
                            property int step: 0
                            interval: 120
                            running: SystemService.mediaPlaying && ShellState.widgetsVisible
                            repeat: true
                            onTriggered: step = (step + 1) % 1000
                        }
                    }

                    Item { Layout.fillHeight: true }

                    // Playback Controls
                    Row {
                        spacing: 8

                        Repeater {
                            model: [
                                { ic: "skip_previous", act: "prev" },
                                { ic: SystemService.mediaPlaying ? "pause" : "play_arrow", act: "toggle" },
                                { ic: "skip_next", act: "next" }
                            ]

                            Rectangle {
                                required property var modelData
                                readonly property bool isMain: modelData.act === "toggle"
                                width: isMain ? 36 : 28
                                height: 26
                                radius: Theme.radiusPill
                                color: isMain
                                    ? Theme.accent
                                    : (ctrlM.containsMouse ? Theme.glassTileHover : Theme.glassTile)

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    icon: modelData.ic
                                    size: isMain ? 18 : 16
                                    color: isMain ? "#0e1118" : Theme.textPrimary
                                }

                                MouseArea {
                                    id: ctrlM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const p = SystemService.activePlayer;
                                        if (!p) return;
                                        if (modelData.act === "prev") p.previous();
                                        else if (modelData.act === "next") p.next();
                                        else p.togglePlaying();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // 6. WALLPAPER GALLERY & WAYFIRE QUICK ACTIONS WIDGET
        GlassCard {
            width: parent.width
            height: 158
            widgetSurface: true
            radius: Theme.radiusLg
            backdrop: widgetBackdrop
            windowOffsetX: widgetLayer.margins.left
            windowOffsetY: widgetLayer.margins.top

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "Wallpapers & Spaces"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                        Layout.fillWidth: true
                    }
                    Text {
                        text: "Space " + (WayfireService.currentX + 1) + "/" + WayfireService.gridWidth
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        color: Theme.accent
                    }
                }

                // Scrollable Wallpaper Thumbnails
                Flickable {
                    Layout.fillWidth: true
                    height: 62
                    contentWidth: wpStrip.implicitWidth
                    clip: true

                    Row {
                        id: wpStrip
                        spacing: 8

                        Repeater {
                            model: ShellState.wallpapers

                            ClippingRectangle {
                                id: wpThumb
                                required property string modelData
                                readonly property bool isCurrent: modelData === ShellState.currentWallpaper

                                width: 82
                                height: 56
                                radius: 10
                                color: Theme.glassTile
                                border.width: isCurrent ? 2 : 1
                                border.color: isCurrent ? Theme.accent : Theme.glassBorder

                                Image {
                                    anchors.fill: parent
                                    source: "file://" + wpThumb.modelData
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize.width: 164
                                    sourceSize.height: 112
                                    asynchronous: true
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ShellState.setWallpaper(wpThumb.modelData)
                                }
                            }
                        }
                    }
                }

                // Quick Wayfire Action Chips
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: [
                            { label: "Overview", ic: "view_cozy", act: "expo" },
                            { label: "Spread", ic: "grid_view", act: "scale" },
                            { label: "Shot", ic: "screenshot_region", act: "shot" }
                        ]

                        Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            height: 28
                            radius: Theme.radiusPill
                            color: qaMouse.containsMouse ? Theme.accentSoft : Theme.glassTile
                            border.width: 1
                            border.color: qaMouse.containsMouse ? Theme.accentBorder : Theme.glassBorder

                            Row {
                                anchors.centerIn: parent
                                spacing: 5
                                MaterialIcon {
                                    icon: modelData.ic
                                    size: 14
                                    color: qaMouse.containsMouse ? Theme.accent : Theme.textPrimary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: modelData.label
                                    font.family: Theme.fontSans
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    color: Theme.textPrimary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                id: qaMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (modelData.act === "expo") WayfireService.toggleExpo();
                                    else if (modelData.act === "scale") WayfireService.toggleScale();
                                    else Quickshell.execDetached([ShellState.homeDir + "/.local/bin/wf-screenshot", "area"]);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
