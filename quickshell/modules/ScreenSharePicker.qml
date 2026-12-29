import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../services"
import "../components"

Item {
    id: pickerWin

    required property var backdrop
    required property bool revealed

    visible: ShellState.activePopover === "screenshare" || modal.opacity > 0.004

    // Snapshot items during close fade-out so content doesn't flash empty
    property var displayItems: ShellState.screenShareItems.length > 0 ? ShellState.screenShareItems : []
    property int selectedIndex: 0

    readonly property int itemCount: displayItems.length
    readonly property bool isSingle: itemCount <= 1
    readonly property bool hasWindows: {
        for (let i = 0; i < displayItems.length; i++) {
            if (displayItems[i] && displayItems[i].kind === "window") return true;
        }
        return false;
    }
    readonly property var selectedItem: (selectedIndex >= 0 && selectedIndex < displayItems.length)
        ? displayItems[selectedIndex]
        : (displayItems.length > 0 ? displayItems[0] : null)

    function findScreenByName(name) {
        if (!name || name === "") return null;
        const screens = Quickshell.screens;
        for (let i = 0; i < screens.length; i++) {
            if (screens[i] && screens[i].name === name) return screens[i];
        }
        return null;
    }

    function monitorMetaText(item) {
        if (!item) return "";
        if (item.kind !== "monitor") return item.subtitle || "Application Window";
        const parts = [];
        if (item.meta && item.meta !== "") {
            parts.push(item.meta);
        } else {
            const scr = findScreenByName(item.id);
            if (scr && scr.width > 0 && scr.height > 0) {
                parts.push(Math.round(scr.width) + " × " + Math.round(scr.height));
            }
        }
        if (item.subtitle && item.subtitle !== "" && item.subtitle !== item.title && item.subtitle !== item.id) {
            parts.push(item.subtitle);
        }
        return parts.length > 0 ? parts.join(" · ") : (item.id || "");
    }

    function grabFocus() {
        if (!pickerWin.visible) return;
        keyScope.forceActiveFocus();
    }

    function onOpened() {
        if (ShellState.screenShareItems.length > 0) {
            displayItems = ShellState.screenShareItems;
        }
        selectedIndex = 0;
        grabFocus();
        focusDelay.restart();
    }

    function moveSelection(delta) {
        if (itemCount <= 1) return;
        selectedIndex = (selectedIndex + delta + itemCount) % itemCount;
    }

    function confirmSelection() {
        if (!selectedItem || !selectedItem.raw) return;
        ShellState.selectScreenShare(selectedItem.raw);
    }

    function confirmItem(item) {
        if (!item || !item.raw) return;
        ShellState.selectScreenShare(item.raw);
    }

    Component.onCompleted: {
        if (ShellState.activePopover === "screenshare") onOpened();
    }

    onVisibleChanged: {
        if (visible && ShellState.activePopover === "screenshare") {
            onOpened();
        }
    }

    onRevealedChanged: {
        if (revealed) grabFocus();
    }

    Connections {
        target: ShellState
        function onScreenShareItemsChanged() {
            if (ShellState.screenShareItems.length > 0) {
                pickerWin.displayItems = ShellState.screenShareItems;
                pickerWin.selectedIndex = 0;
            }
        }
        function onScreenShareRequestIdChanged() {
            if (ShellState.screenShareRequestId !== "" && ShellState.activePopover === "screenshare") {
                pickerWin.onOpened();
            }
        }
    }

    Connections {
        target: pickerWin.Window.window
        ignoreUnknownSignals: true
        function onActiveChanged() {
            if (pickerWin.Window.window && pickerWin.Window.window.active && pickerWin.visible) {
                pickerWin.grabFocus();
            }
        }
    }

    Timer {
        id: focusDelay
        interval: 20
        onTriggered: pickerWin.grabFocus()
    }

    Item {
        id: keyScope
        focus: true

        Keys.onEscapePressed: event => {
            event.accepted = true;
            ShellState.cancelScreenShare("");
        }
        Keys.onReturnPressed: event => {
            event.accepted = true;
            pickerWin.confirmSelection();
        }
        Keys.onEnterPressed: event => {
            event.accepted = true;
            pickerWin.confirmSelection();
        }
        Keys.onSpacePressed: event => {
            event.accepted = true;
            pickerWin.confirmSelection();
        }
        Keys.onLeftPressed: event => {
            event.accepted = true;
            pickerWin.moveSelection(-1);
        }
        Keys.onUpPressed: event => {
            event.accepted = true;
            pickerWin.moveSelection(-1);
        }
        Keys.onRightPressed: event => {
            event.accepted = true;
            pickerWin.moveSelection(1);
        }
        Keys.onDownPressed: event => {
            event.accepted = true;
            pickerWin.moveSelection(1);
        }
        Keys.onTabPressed: event => {
            event.accepted = true;
            pickerWin.moveSelection(1);
        }
        Keys.onBacktabPressed: event => {
            event.accepted = true;
            pickerWin.moveSelection(-1);
        }
        Keys.onPressed: event => {
            if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                const idx = event.key - Qt.Key_1;
                if (idx < pickerWin.itemCount) {
                    pickerWin.selectedIndex = idx;
                    event.accepted = true;
                }
            }
        }
    }

    // Subtle full-screen dim scrim matching PowerCountdownOverlay
    Rectangle {
        anchors.fill: parent
        color: Theme.scrimBg
        opacity: pickerWin.revealed ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }

    GlassCard {
        id: modal
        anchors.centerIn: parent
        width: pickerWin.isSingle
            ? Math.min(440, parent.width - 48)
            : Math.min(680, parent.width - 48)
        implicitHeight: Math.min(parent.height - 96, contentCol.implicitHeight + 36)
        height: implicitHeight
        radius: 24
        elevated: true
        borderAlpha: 0.28
        backdrop: pickerWin.backdrop
        bouncyReveal: true
        revealed: pickerWin.revealed
        revealEdge: Item.Center

        // Absorb clicks inside the card so OverlayHost's fullCatcher only cancels on outside clicks
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            spacing: 14

            // HEADER
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    radius: Theme.radiusSm
                    color: Theme.accentSoft
                    border.width: 1
                    border.color: Theme.accentBorder

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: "screen_share"
                        size: 20
                        color: Theme.accent
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: "Share Screen"
                        font.family: Theme.fontSans
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: pickerWin.hasWindows
                            ? "Choose a display or window to share via PipeWire"
                            : (pickerWin.isSingle
                                ? "Confirm display to share via PipeWire"
                                : "Choose a display to share via PipeWire")
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        color: Theme.textSecondary
                        elide: Text.ElideRight
                    }
                }

                // Close icon button
                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 15
                    color: closeM.containsMouse ? Theme.glassTileHover : Theme.glassTile
                    border.width: 1
                    border.color: Theme.glassBorder
                    Behavior on color { ColorAnimation { duration: 120 } }

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: "close"
                        size: 16
                        color: Theme.textSecondary
                    }

                    MouseArea {
                        id: closeM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.cancelScreenShare("")
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.glassBorder
            }

            // SOURCE GRID
            Flickable {
                id: gridScroll
                Layout.fillWidth: true
                readonly property int cols: pickerWin.isSingle ? 1 : 2
                readonly property int rows: Math.max(1, Math.ceil(pickerWin.itemCount / cols))
                readonly property int cardWidth: cols === 1
                    ? width
                    : Math.floor((width - 12) / 2)
                readonly property int previewHeight: Math.round(cardWidth * (9.0 / 16.0))
                readonly property int cardHeight: previewHeight + 58
                readonly property int naturalHeight: rows * cardHeight + Math.max(0, rows - 1) * 12

                Layout.preferredHeight: Math.min(naturalHeight, Math.max(240, pickerWin.height - 270))
                contentWidth: width
                contentHeight: naturalHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height

                Grid {
                    id: sourceGrid
                    width: gridScroll.width
                    columns: gridScroll.cols
                    columnSpacing: 12
                    rowSpacing: 12

                    Repeater {
                        model: pickerWin.displayItems

                        delegate: Rectangle {
                            id: sourceCard
                            required property var modelData
                            required property int index

                            readonly property bool isSelected: index === pickerWin.selectedIndex
                            readonly property bool hasThumb: !!(modelData && modelData.thumbPath && modelData.thumbPath !== "")
                            readonly property bool isWindow: !!(modelData && modelData.kind === "window")

                            width: gridScroll.cardWidth
                            height: gridScroll.cardHeight
                            radius: Theme.radiusMd
                            color: isSelected
                                ? Theme.accentSoft
                                : (cardM.containsMouse ? Theme.glassTileHover : Theme.glassTile)
                            border.width: isSelected ? 2 : 1
                            border.color: isSelected
                                ? Theme.accentBorder
                                : (cardM.containsMouse ? Theme.glassBorderStrong : Theme.glassBorder)
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Behavior on border.color { ColorAnimation { duration: 120 } }

                            MouseArea {
                                id: cardM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pickerWin.selectedIndex = sourceCard.index
                                onDoubleClicked: pickerWin.confirmItem(sourceCard.modelData)
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 8

                                // 16:9 Preview Frame
                                ClippingRectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: gridScroll.previewHeight - 8
                                    radius: Theme.radiusSm
                                    color: Theme.inputBg
                                    border.width: 1
                                    border.color: sourceCard.isSelected ? Theme.accentBorder : Theme.glassBorder

                                    Image {
                                        visible: sourceCard.hasThumb
                                        anchors.fill: parent
                                        source: sourceCard.hasThumb ? ("file://" + sourceCard.modelData.thumbPath) : ""
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        cache: false
                                        smooth: true
                                    }

                                    // Fallback icon if thumbnail wasn't captured
                                    Column {
                                        visible: !sourceCard.hasThumb
                                        anchors.centerIn: parent
                                        spacing: 6

                                        MaterialIcon {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            icon: sourceCard.isWindow
                                                ? "web_asset"
                                                : (sourceCard.modelData.isBuiltin ? "laptop_mac" : "desktop_windows")
                                            size: 36
                                            color: sourceCard.isSelected ? Theme.accent : Theme.textMuted
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: sourceCard.modelData.id || ""
                                            font.family: Theme.fontMono
                                            font.pixelSize: 11
                                            color: Theme.textSecondary
                                        }
                                    }

                                    // Connector / source badge (top-left)
                                    Rectangle {
                                        anchors.top: parent.top
                                        anchors.left: parent.left
                                        anchors.margins: 8
                                        implicitWidth: badgeRow.implicitWidth + 12
                                        height: 22
                                        radius: Theme.radiusPill
                                        color: Qt.rgba(0.06, 0.08, 0.11, 0.76)
                                        border.width: 1
                                        border.color: Qt.rgba(1.0, 1.0, 1.0, 0.18)

                                        Row {
                                            id: badgeRow
                                            anchors.centerIn: parent
                                            spacing: 4

                                            MaterialIcon {
                                                anchors.verticalCenter: parent.verticalCenter
                                                icon: sourceCard.isWindow
                                                    ? "web_asset"
                                                    : (sourceCard.modelData.isBuiltin ? "laptop_mac" : "monitor")
                                                size: 12
                                                color: "#e6edf7"
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: sourceCard.modelData.id || ""
                                                font.family: Theme.fontMono
                                                font.pixelSize: 10
                                                font.weight: Font.Medium
                                                color: "#f2f6fc"
                                            }
                                        }
                                    }

                                    // Selected check badge (top-right)
                                    Rectangle {
                                        visible: sourceCard.isSelected
                                        anchors.top: parent.top
                                        anchors.right: parent.right
                                        anchors.margins: 8
                                        width: 24
                                        height: 24
                                        radius: 12
                                        color: Theme.accent

                                        MaterialIcon {
                                            anchors.centerIn: parent
                                            icon: "check"
                                            size: 15
                                            color: Theme.accentFg
                                        }
                                    }
                                }

                                // Source Title & Resolution Metadata
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 4
                                    Layout.rightMargin: 4
                                    spacing: 8

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            Layout.fillWidth: true
                                            text: sourceCard.modelData.title || sourceCard.modelData.id || "Display"
                                            font.family: Theme.fontSans
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                            color: Theme.textPrimary
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: pickerWin.monitorMetaText(sourceCard.modelData)
                                            font.family: Theme.fontMono
                                            font.pixelSize: 11
                                            color: Theme.textSecondary
                                            elide: Text.ElideRight
                                        }
                                    }

                                    // Number key shortcut pill when multiple displays exist
                                    Rectangle {
                                        visible: !pickerWin.isSingle && sourceCard.index < 9
                                        Layout.preferredWidth: 22
                                        Layout.preferredHeight: 22
                                        radius: 6
                                        color: sourceCard.isSelected ? Theme.accentStrong : Theme.inputBg
                                        border.width: 1
                                        border.color: sourceCard.isSelected ? Theme.accentBorder : Theme.glassBorder

                                        Text {
                                            anchors.centerIn: parent
                                            text: String(sourceCard.index + 1)
                                            font.family: Theme.fontMono
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            color: sourceCard.isSelected ? Theme.accent : Theme.textMuted
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.glassBorder
            }

            // FOOTER: Keyboard hints + Cancel / Share buttons
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    Layout.fillWidth: true
                    text: pickerWin.isSingle
                        ? "↵ Share   ·   Esc Cancel"
                        : "↵ Share   ·   ←→ Switch   ·   Esc Cancel"
                    font.family: Theme.fontSans
                    font.pixelSize: 11
                    color: Theme.textMuted
                    elide: Text.ElideRight
                }

                Rectangle {
                    implicitWidth: Math.max(82, cancelTxt.implicitWidth + 28)
                    Layout.preferredHeight: 36
                    radius: Theme.radiusSm
                    color: cancelBtnM.containsMouse ? Theme.glassTileHover : Theme.glassTile
                    border.width: 1
                    border.color: Theme.glassBorder
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        id: cancelTxt
                        anchors.centerIn: parent
                        text: "Cancel"
                        font.family: Theme.fontSans
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Theme.textPrimary
                    }

                    MouseArea {
                        id: cancelBtnM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.cancelScreenShare("")
                    }
                }

                Rectangle {
                    implicitWidth: Math.max(116, shareRow.implicitWidth + 28)
                    Layout.preferredHeight: 36
                    radius: Theme.radiusSm
                    color: shareBtnM.containsMouse ? Theme.accentStrong : Theme.accentSoft
                    border.width: 1
                    border.color: Theme.accentBorder
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Row {
                        id: shareRow
                        anchors.centerIn: parent
                        spacing: 6

                        MaterialIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "screen_share"
                            size: 16
                            color: Theme.accent
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: (pickerWin.selectedItem && pickerWin.selectedItem.kind === "window")
                                ? "Share Window"
                                : "Share"
                            font.family: Theme.fontSans
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: Theme.accent
                        }
                    }

                    MouseArea {
                        id: shareBtnM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pickerWin.confirmSelection()
                    }
                }
            }
        }
    }
}
