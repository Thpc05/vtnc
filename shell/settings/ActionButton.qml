import QtQuick
import QtQuick.Controls.Basic
import "common/Theme.js" as Theme

// Button in the window's style.
Button {
    id: root

    activeFocusOnTab: true
    leftPadding: 12
    rightPadding: 12
    implicitHeight: Theme.controlHeight
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()

    contentItem: Text {
        text: root.text
        textFormat: Text.PlainText
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
        color: root.enabled ? Theme.text : Theme.dim
        opacity: root.enabled ? 1 : 0.5
        font.pixelSize: Theme.textSize
    }
    background: Rectangle {
        radius: Theme.controlRadius
        color: root.down ? Theme.selected : root.hovered && root.enabled ? Theme.border : Theme.field
        border.width: root.activeFocus ? 2 : 1
        border.color: root.activeFocus ? Theme.accent : Theme.border
    }
}
