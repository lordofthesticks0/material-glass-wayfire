import QtQuick
import "../services"

Text {
    id: root

    property string icon: ""
    property int size: 18
    property bool filled: false

    text: icon
    font.family: Theme.fontIcon
    font.pixelSize: size
    font.weight: filled ? Font.DemiBold : Font.Normal
    color: Theme.textPrimary
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
    renderType: Text.NativeRendering
}
