import QtQuick
import "common/Theme.js" as Theme

// The level of a keybind.
Rectangle {
    id: root

    required property string level // "free", "recommended", "needed" or "config"

    implicitWidth: text.implicitWidth + 14
    implicitHeight: 18
    radius: 9
    color: "transparent"
    border.color: Theme.line

    Text {
        id: text
        anchors.centerIn: parent
        text: root.level === "config" ? "from your config" : root.level
        textFormat: Text.PlainText
        color: Theme.dim
        font.pixelSize: Theme.tagSize
    }
}
