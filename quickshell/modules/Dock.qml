import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "../services"
import "../components"

PanelWindow {
    id: dockWin

    required property ShellScreen targetScreen
    screen: targetScreen

    anchors {
        bottom: true
    }

    // Wide bottom window so the hover zone is generous and tooltips never clip
    implicitWidth: Math.max(760, dockPill.implicitWidth + 160)
    implicitHeight: 112
    exclusiveZone: ShellState.dockAutoHide ? 0 : 64
    margins.bottom: 0
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "material-glass-dock"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    readonly property string glassSurfaceNamespace: "material-glass-dock"

    // Auto-hide state
    property bool dockRevealed: !ShellState.dockAutoHide
    property bool _recapturing: false
    property int activeSlotHovers: 0
    readonly property bool menuOpen: ShellState.activePopover === "dockmenu"

    readonly property bool pointerInside: stageHover.hovered || edgeHover.hovered || dockBgMouse.containsMouse || activeSlotHovers > 0
    readonly property bool dockShown: !ShellState.dockAutoHide || dockRevealed || menuOpen

    // Direct reactive Wayland input region:
    // - Hidden: generous 14px tall bottom edge strip (click-through everywhere above it)
    // - Revealed: full dock window so every icon, tooltip, and click works cleanly
    mask: Region {
        x: 0
        y: dockWin.dockShown ? 0 : Math.max(0, dockWin.height - 14)
        width: dockWin.width
        height: dockWin.dockShown ? dockWin.height : 14
    }

    Connections {
        target: ShellState
        function onDockAutoHideChanged() {
            if (!ShellState.dockAutoHide) {
                hideTimer.stop();
                dockWin.dockRevealed = true;
                if (!GlassBridge.connected) dockBackdrop.capture();
            } else if (!dockWin.pointerInside && !dockWin.menuOpen) {
                hideTimer.restart();
            }
        }
        function onCurrentWallpaperChanged() {
            if (dockWin.dockShown && !GlassBridge.connected) {
                dockThemeRecapture.interval = 700;
                dockThemeRecapture.restart();
            }
        }
    }

    Connections {
        target: Theme
        function onEffectiveModeChanged() {
            if (dockWin.dockShown && !GlassBridge.connected) {
                dockThemeRecapture.interval = 750;
                dockThemeRecapture.restart();
            }
        }
        function onSystemThemeApplied(mode) {
            if (dockWin.dockShown && !GlassBridge.connected) {
                dockThemeRecapture.interval = 550;
                dockThemeRecapture.restart();
            }
        }
    }

    Timer {
        id: dockThemeRecapture
        interval: 700
        repeat: false
        onTriggered: {
            if (!dockWin.dockShown || GlassBridge.connected) return;
            dockWin._recapturing = true;
            dockBackdrop.capture(32);
            dockRecaptureFallback.restart();
        }
    }

    Timer {
        id: dockRecaptureFallback
        interval: 160
        repeat: false
        onTriggered: dockWin._recapturing = false
    }

    onPointerInsideChanged: {
        if (!ShellState.dockAutoHide) return;
        if (pointerInside) {
            hideTimer.stop();
            if (!dockRevealed) {
                if (GlassBridge.connected) {
                    // Live compositor glass needs zero pre-capture delay
                    dockWin.dockRevealed = true;
                } else {
                    // Grab live screen immediately BEFORE sliding the dock into view (zero feedback loop)
                    dockBackdrop.capture(0);
                    revealDelayTimer.restart();
                }
            }
        } else if (!menuOpen) {
            hideTimer.restart();
        }
    }

    onMenuOpenChanged: {
        if (!menuOpen && ShellState.dockAutoHide && !pointerInside) {
            hideTimer.restart();
        }
    }

    Timer {
        id: revealDelayTimer
        interval: 46
        onTriggered: {
            if (!ShellState.dockAutoHide || dockWin.pointerInside) {
                dockWin.dockRevealed = true;
            }
        }
    }

    Timer {
        id: hideTimer
        interval: 520
        onTriggered: {
            if (ShellState.dockAutoHide && !dockWin.pointerInside && !dockWin.menuOpen) {
                dockWin.dockRevealed = false;
                dockWin.hoveredIndex = -1;
            }
        }
    }

    // Live DMABUF Screencopy backdrop (fallback when mg-glass compositor plugin is inactive)
    LiquidGlassBackdrop {
        id: dockBackdrop
        targetScreen: dockWin.targetScreen
        useScreencopy: true
        surfaceNamespace: "material-glass-dock"
        suspended: GlassBridge.connected
        onCaptured: {
            dockRecaptureFallback.stop();
            dockWin._recapturing = false;
            if (dockWin.pointerInside && !dockWin.dockRevealed) {
                revealDelayTimer.stop();
                dockWin.dockRevealed = true;
            }
        }
    }

    Component.onCompleted: {
        if (!ShellState.dockAutoHide) {
            initialCaptureTimer.restart();
        }
    }

    Timer {
        id: initialCaptureTimer
        interval: 250
        onTriggered: dockBackdrop.capture()
    }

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
        if (fallbackIcon && fallbackIcon.startsWith("/")) {
            return "file://" + fallbackIcon;
        }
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

    function matchingToplevels(appId) {
        const out = [];
        const tls = ToplevelManager.toplevels ? ToplevelManager.toplevels.values : [];
        const target = (appId || "").toLowerCase();
        for (let i = 0; i < tls.length; i++) {
            const tl = tls[i];
            if (!tl || !tl.appId) continue;
            const aid = tl.appId.toLowerCase();
            if (aid === target || aid.indexOf(target) !== -1 || target.indexOf(aid) !== -1) {
                out.push(tl);
            }
        }
        return out;
    }

    // Running toplevels that aren't already in ShellState.pinnedApps
    readonly property var unpinnedToplevels: {
        const tls = ToplevelManager.toplevels ? ToplevelManager.toplevels.values : [];
        const pinned = ShellState.pinnedApps || [];
        const res = [];
        for (let i = 0; i < tls.length; i++) {
            const tl = tls[i];
            if (!tl || !tl.appId) continue;
            const aid = tl.appId.toLowerCase();
            let isPinned = false;
            for (let j = 0; j < pinned.length; j++) {
                const pid = (pinned[j].id || "").toLowerCase();
                if (pid !== "" && (aid === pid || aid.indexOf(pid) !== -1 || pid.indexOf(aid) !== -1)) {
                    isPinned = true;
                    break;
                }
            }
            if (!isPinned) res.push(tl);
        }
        return res;
    }

    property int hoveredIndex: -1

    function openContextMenu(itemRef, data) {
        const scrW = targetScreen ? targetScreen.width : 1536;
        const winLeft = (scrW - dockWin.width) * 0.5;
        let cx = scrW * 0.5;
        if (itemRef) {
            const pt = itemRef.mapToItem(null, itemRef.width * 0.5, 0);
            if (pt) cx = winLeft + pt.x;
        }
        ShellState.openDockMenu(data, cx);
    }

    function launchApp(appId, fallbackCmd) {
        const entry = findDesktopEntry(appId);
        if (entry) {
            entry.execute();
        } else if (Array.isArray(fallbackCmd) && fallbackCmd.length > 0) {
            Quickshell.execDetached(fallbackCmd);
        } else if (appId) {
            Quickshell.execDetached(["gtk-launch", appId]);
        }
    }

    function pinRunningToplevel(tl) {
        if (!tl || !tl.appId) return;
        const entry = findDesktopEntry(tl.appId);
        const label = (entry && entry.name) ? entry.name : WayfireService.prettyAppName(tl.appId, tl.title);
        const icon = (entry && entry.icon) ? entry.icon : tl.appId;
        const fallbackCmd = entry ? ["gtk-launch", entry.id || (tl.appId + ".desktop")] : [tl.appId];
        ShellState.pinApp(tl.appId, label, icon, fallbackCmd);
    }

    // Root stage wrapping BOTH the hot-edge trigger and dockPill as children so
    // ancestor HoverHandler NEVER loses hover when moving onto child app icons!
    Item {
        id: dockStage
        anchors.fill: parent

        HoverHandler {
            id: stageHover
        }

        // Bottom hot-edge trigger strip (14px tall when hidden so it's easy to hit)
        Item {
            id: hotEdge
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 14

            HoverHandler {
                id: edgeHover
            }

            // Subtle minimal pill indicator when hidden so you know where to hover
            Rectangle {
                visible: ShellState.dockAutoHide && !dockWin.dockShown
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 3
                width: 96
                height: 3.5
                radius: 2
                color: Theme.indicatorMuted
                opacity: dockWin.dockShown ? 0.0 : 1.0
                Behavior on opacity { NumberAnimation { duration: 180 } }
            }
        }

        // Floating macOS Liquid Glass Dock Container (wrapped for zero-flicker recapture hide)
        Item {
            anchors.fill: parent
            opacity: dockWin._recapturing ? 0.0 : 1.0

        GlassCard {
            id: dockPill
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 8
            implicitWidth: dockRow.implicitWidth + 24
            implicitHeight: 58
            radius: 21
            color: Theme.dockBg
            borderAlpha: 0.24
            backdrop: dockBackdrop
            windowOffsetX: (dockBackdrop.screenW - dockWin.width) * 0.5
            windowOffsetY: dockBackdrop.screenH - dockWin.height
            slideY: 96

            property var _dockSpring: ({ x: 96, v: 0 })
            property bool _dockSliding: false

            Component.onCompleted: {
                const startY = dockWin.dockShown ? 0 : 96;
                _dockSpring = { x: startY, v: 0 };
                slideY = startY;
            }

            Connections {
                target: dockWin
                function onDockShownChanged() {
                    dockPill._dockSliding = true;
                    if (dockWin.dockShown) {
                        dockPill.pulse(1.4, 2.2);
                    }
                }
            }

            FrameAnimation {
                running: dockPill._dockSliding
                onTriggered: {
                    const dt = frameTime > 0 ? frameTime : 0.016;
                    const b = GlassConfig.bouncy ? GlassConfig.bounceIntensity : 0.0;
                    const sp = dockWin.dockShown ? GlassPhysics.dockOpen(b) : GlassPhysics.dockClose();
                    const moving = GlassPhysics.stepSpring(dockPill._dockSpring, dockWin.dockShown ? 0 : 96, sp.omega, sp.zeta, dt);
                    dockPill.slideY = dockPill._dockSpring.x;
                    if (!moving) dockPill._dockSliding = false;
                }
            }

            opacity: dockWin.dockShown ? 1.0 : 0.0
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation {
                    duration: 160
                    easing.type: Easing.OutCubic
                }
            }

            // Right-click on dock background opens Dock Settings
            MouseArea {
                id: dockBgMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        dockWin.openContextMenu(dockPill, { mode: "dock" });
                    }
                }
            }

        Row {
            id: dockRow
            anchors.centerIn: parent
            spacing: 6

            // Pinned Favorite Apps
            Repeater {
                model: ShellState.pinnedApps

                Item {
                    id: appSlot
                    required property var modelData
                    required property int index

                    readonly property var matches: dockWin.matchingToplevels(modelData.id)
                    readonly property bool isRunning: matches.length > 0
                    readonly property bool isActive: isRunning && matches.some(t => t.activated)
                    readonly property bool isHovered: slotMouse.containsMouse
                    property bool _countedHover: false
                    function _setCountedHover(on) {
                        if (_countedHover === on) return;
                        _countedHover = on;
                        dockWin.activeSlotHovers = Math.max(0, dockWin.activeSlotHovers + (on ? 1 : -1));
                    }
                    Component.onDestruction: {
                        _setCountedHover(false);
                        if (dockWin.hoveredIndex === index) dockWin.hoveredIndex = -1;
                    }
                    readonly property real magScale: {
                        if (isHovered) return 1.22;
                        if (dockWin.hoveredIndex >= 0 && Math.abs(dockWin.hoveredIndex - index) === 1) return 1.08;
                        return 1.0;
                    }

                    width: 44
                    height: 46

                    // Floating Tooltip Pill
                    Rectangle {
                        visible: appSlot.isHovered && !dockWin.menuOpen
                        opacity: (appSlot.isHovered && !dockWin.menuOpen) ? 1.0 : 0.0
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: iconHolder.top
                        anchors.bottomMargin: 10
                        width: tipText.implicitWidth + 16
                        height: 24
                        radius: Theme.radiusPill
                        color: Theme.glassElevated
                        border.width: 1
                        border.color: Theme.glassBorderStrong
                        z: 10

                        Text {
                            id: tipText
                            anchors.centerIn: parent
                            text: appSlot.modelData.label
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Theme.textPrimary
                        }
                    }

                    // Icon container with smooth bouncy spring magnification & lift
                    Item {
                        id: iconHolder
                        width: 40
                        height: 40
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4

                        SpringDriver {
                            id: iconSpring
                            hovered: appSlot.isHovered
                            pressed: slotMouse.pressed
                            restScaleX: appSlot.magScale
                            restScaleY: appSlot.magScale
                            hoverScaleX: 1.22
                            hoverScaleY: 1.22
                            pressScaleX: 0.92
                            pressScaleY: 0.92
                            targetY: appSlot.isHovered ? -6 : (appSlot.magScale > 1.0 ? -1 : 0)
                        }

                        transform: [
                            Scale {
                                xScale: iconSpring.scaleX
                                yScale: iconSpring.scaleY
                                origin.x: iconHolder.width * 0.5
                                origin.y: iconHolder.height * 0.5
                            },
                            Translate {
                                y: iconSpring.offsetY
                            }
                        ]

                        Rectangle {
                            anchors.fill: parent
                            radius: 11
                            color: appSlot.isActive
                                ? Theme.accentSoft
                                : (appSlot.isHovered ? Theme.glassTileHover : "transparent")
                            border.width: appSlot.isActive ? 1 : 0
                            border.color: Theme.accentBorder
                        }

                        IconImage {
                            anchors.centerIn: parent
                            width: 34
                            height: 34
                            source: dockWin.resolveIconSource(appSlot.modelData.id, appSlot.modelData.icon)
                        }
                    }

                    // Running / Active macOS indicator dot
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 0
                        width: appSlot.isActive ? 14 : (appSlot.isRunning ? 5 : 0)
                        height: 3.5
                        radius: 2
                        color: appSlot.isActive ? Theme.accent : Theme.indicatorStrong
                        visible: appSlot.isRunning

                        Behavior on width { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
                    }

                    MouseArea {
                        id: slotMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor

                        onContainsMouseChanged: {
                            appSlot._setCountedHover(containsMouse);
                            if (containsMouse) {
                                dockWin.hoveredIndex = appSlot.index;
                            } else if (dockWin.hoveredIndex === appSlot.index) {
                                dockWin.hoveredIndex = -1;
                            }
                        }

                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                dockWin.openContextMenu(appSlot, {
                                    mode: "pinned",
                                    appId: appSlot.modelData.id,
                                    label: appSlot.modelData.label,
                                    icon: appSlot.modelData.icon,
                                    fallbackCmd: appSlot.modelData.fallbackCmd,
                                    pinnedIndex: appSlot.index,
                                    toplevels: appSlot.matches
                                });
                                return;
                            }
                            const pt = appSlot.mapToItem(dockPill, appSlot.width * 0.5, appSlot.height * 0.5);
                            dockPill.triggerGlow(pt.x, dockPill.height * 0.5, 1.0);
                            iconSpring.kick(2.5, 4.0, -45);
                            if (mouse.button === Qt.MiddleButton || !appSlot.isRunning) {
                                dockWin.launchApp(appSlot.modelData.id, appSlot.modelData.fallbackCmd);
                            } else {
                                const tl = appSlot.matches[0];
                                if (tl) {
                                    if (tl.minimized) tl.minimized = false;
                                    tl.activate();
                                }
                            }
                        }
                    }
                }
            }

            // Divider before unpinned live apps (when any exist)
            Rectangle {
                visible: dockWin.unpinnedToplevels.length > 0 && ShellState.pinnedApps.length > 0
                width: 1
                height: 30
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.glassBorderStrong
            }

            // Live Unpinned Open Windows
            Repeater {
                model: dockWin.unpinnedToplevels

                Item {
                    id: dynSlot
                    required property var modelData
                    readonly property bool isHovered: dynMouse.containsMouse
                    property bool _countedHover: false
                    function _setCountedHover(on) {
                        if (_countedHover === on) return;
                        _countedHover = on;
                        dockWin.activeSlotHovers = Math.max(0, dockWin.activeSlotHovers + (on ? 1 : -1));
                    }
                    Component.onDestruction: _setCountedHover(false)

                    width: 44
                    height: 46

                    Rectangle {
                        visible: dynSlot.isHovered && !dockWin.menuOpen
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: dynIcon.top
                        anchors.bottomMargin: 10
                        width: Math.min(dynTip.implicitWidth + 16, 200)
                        height: 24
                        radius: Theme.radiusPill
                        color: Theme.glassElevated
                        border.width: 1
                        border.color: Theme.glassBorderStrong
                        z: 10

                        Text {
                            id: dynTip
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, 180)
                            elide: Text.ElideRight
                            text: modelData.title || WayfireService.prettyAppName(modelData.appId, "")
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            color: Theme.textPrimary
                        }
                    }

                    Item {
                        id: dynIcon
                        width: 40
                        height: 40
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4

                        SpringDriver {
                            id: dynSpring
                            hovered: dynSlot.isHovered
                            pressed: dynMouse.pressed
                            hoverScaleX: 1.18
                            hoverScaleY: 1.18
                            pressScaleX: 0.92
                            pressScaleY: 0.92
                            targetY: dynSlot.isHovered ? -6 : 0
                        }

                        transform: [
                            Scale {
                                xScale: dynSpring.scaleX
                                yScale: dynSpring.scaleY
                                origin.x: dynIcon.width * 0.5
                                origin.y: dynIcon.height * 0.5
                            },
                            Translate {
                                y: dynSpring.offsetY
                            }
                        ]

                        Rectangle {
                            anchors.fill: parent
                            radius: 11
                            color: modelData.activated ? Theme.accentSoft : (dynSlot.isHovered ? Theme.glassTileHover : "transparent")
                            border.width: modelData.activated ? 1 : 0
                            border.color: Theme.accentBorder
                        }

                        IconImage {
                            anchors.centerIn: parent
                            width: 32
                            height: 32
                            source: dockWin.resolveIconSource(modelData.appId, "")
                        }
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: modelData.activated ? 14 : 5
                        height: 3.5
                        radius: 2
                        color: modelData.activated ? Theme.accent : Theme.indicatorStrong
                    }

                    MouseArea {
                        id: dynMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: dynSlot._setCountedHover(containsMouse)
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                dockWin.openContextMenu(dynSlot, {
                                    mode: "unpinned",
                                    appId: modelData.appId,
                                    label: WayfireService.prettyAppName(modelData.appId, modelData.title),
                                    icon: "",
                                    toplevel: modelData
                                });
                                return;
                            }
                            if (mouse.button === Qt.MiddleButton) {
                                modelData.close();
                            } else {
                                if (modelData.minimized) modelData.minimized = false;
                                modelData.activate();
                            }
                        }
                    }
                }
            }

            // Right utility divider
            Rectangle {
                width: 1
                height: 30
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.glassBorderStrong
            }

            // Overview Button
            Item {
                id: overviewSlot
                width: 42
                height: 46
                readonly property bool isHovered: overviewMouse.containsMouse

                Rectangle {
                    visible: overviewSlot.isHovered && !dockWin.menuOpen
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: overviewBox.top
                    anchors.bottomMargin: 10
                    width: Math.max(74, overviewTooltipText.implicitWidth + 20)
                    height: 24
                    radius: Theme.radiusPill
                    color: Theme.glassElevated
                    border.width: 1
                    border.color: Theme.glassBorderStrong

                    Text {
                        id: overviewTooltipText
                        anchors.centerIn: parent
                        text: "Overview"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        color: Theme.textPrimary
                    }
                }

                Rectangle {
                    id: overviewBox
                    width: 38
                    height: 38
                    radius: 11
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: overviewSlot.isHovered ? 10 : 4
                    scale: overviewSlot.isHovered ? 1.15 : 1.0
                    color: overviewSlot.isHovered ? Theme.accentSoft : Theme.glassTile
                    border.width: 1
                    border.color: overviewSlot.isHovered ? Theme.accentBorder : Theme.glassBorder

                    Behavior on anchors.bottomMargin { NumberAnimation { duration: 150; easing.type: Easing.OutBack } }
                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: "view_cozy"
                        size: 20
                        color: overviewSlot.isHovered ? Theme.accent : Theme.textPrimary
                    }
                }

                MouseArea {
                    id: overviewMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    property bool _countedHover: false
                    onContainsMouseChanged: {
                        if (_countedHover === containsMouse) return;
                        _countedHover = containsMouse;
                        dockWin.activeSlotHovers = Math.max(0, dockWin.activeSlotHovers + (containsMouse ? 1 : -1));
                    }
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            dockWin.openContextMenu(overviewSlot, { mode: "dock" });
                        } else {
                            WayfireService.toggleOverview();
                        }
                    }
                }
            }

            // Launchpad / App Drawer Button
            Item {
                id: appsSlot
                width: 42
                height: 46
                readonly property bool isHovered: appsMouse.containsMouse

                Rectangle {
                    visible: appsSlot.isHovered && !dockWin.menuOpen
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: appsBox.top
                    anchors.bottomMargin: 10
                    width: 84
                    height: 24
                    radius: Theme.radiusPill
                    color: Theme.glassElevated
                    border.width: 1
                    border.color: Theme.glassBorderStrong

                    Text {
                        anchors.centerIn: parent
                        text: "Applications"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        color: Theme.textPrimary
                    }
                }

                Rectangle {
                    id: appsBox
                    width: 38
                    height: 38
                    radius: 11
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: appsSlot.isHovered ? 10 : 4
                    scale: appsSlot.isHovered ? 1.15 : 1.0
                    color: ShellState.activePopover === "spotlight" || appsSlot.isHovered ? Theme.accentSoft : Theme.glassTile
                    border.width: 1
                    border.color: ShellState.activePopover === "spotlight" || appsSlot.isHovered ? Theme.accentBorder : Theme.glassBorder

                    Behavior on anchors.bottomMargin { NumberAnimation { duration: 150; easing.type: Easing.OutBack } }
                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: "apps"
                        size: 21
                        color: ShellState.activePopover === "spotlight" || appsSlot.isHovered ? Theme.accent : Theme.textPrimary
                    }
                }

                MouseArea {
                    id: appsMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    property bool _countedHover: false
                    onContainsMouseChanged: {
                        if (_countedHover === containsMouse) return;
                        _countedHover = containsMouse;
                        dockWin.activeSlotHovers = Math.max(0, dockWin.activeSlotHovers + (containsMouse ? 1 : -1));
                    }
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            dockWin.openContextMenu(appsSlot, { mode: "dock" });
                        } else {
                            ShellState.togglePopover("spotlight");
                        }
                    }
                }
            }
        }
    }
        }
    }
}
