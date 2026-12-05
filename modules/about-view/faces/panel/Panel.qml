import QtQuick

// A unica face de vtnc.about-view.
Rectangle {
    required property var palette

    id: root

    required property string version
    required property int pluginApi
    required property var paths

    color: root.palette.surfaceContainer
    border.color: root.palette.surfaceContainerHighest
    border.width: 1
    radius: 4

    Column {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 14
        spacing: 10

        Text {
            text: "vtnc " + root.version
            color: root.palette.overSurface
            font.pixelSize: 18
            font.bold: true
        }

        Text {
            text: "A shell for Hyprland, written in QML on Quickshell.\n"
                  + "Plugin API level " + root.pluginApi + "."
            color: root.palette.overSurface
            opacity: 0.8
            font.pixelSize: 12
        }

        Item { width: 1; height: 6 }

        Column {
            spacing: 6

            Text {
                text: "Where things live"
                color: root.palette.overSurface
                font.pixelSize: 13
                font.bold: true
            }

            Repeater {
                model: [
                    { label: "Config — yours to edit by hand", path: root.paths.config },
                    { label: "State — the shell's own, don't edit", path: root.paths.state },
                    { label: "Plugins", path: root.paths.plugins }
                ]

                Column {
                    required property var modelData
                    spacing: 1

                    Text {
                        text: modelData.label
                        color: root.palette.overSurface
                        opacity: 0.7
                        font.pixelSize: 11
                    }

                    Text {
                        text: modelData.path
                        color: root.palette.overSurface
                        font.pixelSize: 11
                        font.family: "monospace"
                    }
                }
            }
        }

        Item { width: 1; height: 6 }

        Text {
            text: "Everything Settings does, it does by calling the vtnc command. "
                  + "Run `vtnc help` to see the same things from a terminal."
            width: parent.width - 20
            wrapMode: Text.WordWrap
            color: root.palette.overSurface
            opacity: 0.7
            font.pixelSize: 11
        }
    }
}
