import QtQuick
import QtQuick.Window
import "../services"

// Resilient album art renderer with MaterialIcon fallback and automatic retry
// on transient network/file errors so music widgets never render a blank box.
Item {
    id: root

    property string artUrl: ""
    property string fallbackIcon: "album"
    property int iconSize: 24
    property color iconColor: Theme.accent
    property int pixelSize: 96
    property bool crispSmall: false

    readonly property bool ready: artImg.status === Image.Ready && _activeSource !== ""

    property string _activeSource: ""
    property bool _useCache: true
    property int _retryCount: 0

    function _applyUrl(url) {
        retryTimer.stop();
        reloadKickTimer.stop();
        _retryCount = 0;
        _useCache = true;
        _activeSource = url ? String(url).trim() : "";
    }

    Component.onCompleted: _applyUrl(artUrl)
    onArtUrlChanged: _applyUrl(artUrl)

    Timer {
        id: retryTimer
        repeat: false
        onTriggered: {
            if (root.artUrl === "") return;
            root._activeSource = "";
            root._useCache = false;
            reloadKickTimer.restart();
        }
    }

    Timer {
        id: reloadKickTimer
        interval: 24
        repeat: false
        onTriggered: {
            root._activeSource = root.artUrl ? String(root.artUrl).trim() : "";
        }
    }

    MaterialIcon {
        anchors.centerIn: parent
        icon: root.fallbackIcon
        size: root.iconSize
        color: root.iconColor
        visible: !root.ready
    }

    Image {
        id: artImg
        anchors.fill: parent
        source: root._activeSource
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: root._useCache
        smooth: !root.crispSmall
        mipmap: !root.crispSmall
        sourceSize.width: Math.max(root.pixelSize, Math.round(root.pixelSize * ((Screen && Screen.devicePixelRatio > 0) ? Screen.devicePixelRatio : 1)))
        sourceSize.height: Math.max(root.pixelSize, Math.round(root.pixelSize * ((Screen && Screen.devicePixelRatio > 0) ? Screen.devicePixelRatio : 1)))
        visible: root.ready

        onStatusChanged: {
            if (status === Image.Ready) {
                root._retryCount = 0;
                retryTimer.stop();
                reloadKickTimer.stop();
            } else if (status === Image.Error && root.artUrl !== "" && root._retryCount < 3) {
                root._retryCount += 1;
                retryTimer.interval = 600 * Math.pow(2, root._retryCount - 1);
                retryTimer.restart();
            }
        }
    }
}
