import QtQuick

// Example widget: a dot and a short text. Copy this folder to
// ~/.config/vtnc/widgets/vtnc.greeting/ and add { "type": "vtnc.greeting" } to a
// group.
Item {
    id: root

    // What the group hands over. "theme" is optional: declare it to get it.
    required property var options // this widget's entry in vtnc.json
    required property color foreground // the island's text color
    required property var theme // shell/common/Theme.js, "widget"

    // vtnc.json only has what was changed: repeat the defaults of options.json.
    readonly property string message: typeof options.message === "string" && options.message !== "" ? options.message : "Hello"
    readonly property bool dot: options.dot !== false

    // The island takes its size from this.
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    Row {
        id: row

        spacing: root.theme.iconSpacing

        Rectangle {
            visible: root.dot
            anchors.verticalCenter: parent.verticalCenter
            width: 8
            height: 8
            radius: 4
            color: root.theme.urgentColor
        }

        Text {
            text: root.message
            textFormat: Text.PlainText
            color: root.foreground
            font.pixelSize: root.theme.fontSize
        }
    }
}
