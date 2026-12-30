import QtQuick
import Quickshell
import Quickshell.Hyprland

// Workspaces in use: those with windows and the current one. Numbers come first,
// in order, then the named ones. Clicking goes to the workspace. No options.
Row {
    id: root

    required property var options
    required property color foreground
    required property var theme

    // Comes from the group: when the list changes, numbers slide (0 = no slide).
    property int slideDuration: 0

    move: Transition {
        enabled: root.slideDuration > 0
        NumberAnimation {
            properties: "x"
            duration: root.slideDuration
            easing.type: Easing.OutQuart
        }
        // Finishes the fade-in the movement may have interrupted.
        NumberAnimation {
            property: "opacity"
            to: 1
            duration: root.slideDuration
        }
    }
    // The new number fades in while the neighbors make room.
    add: Transition {
        enabled: root.slideDuration > 0
        NumberAnimation {
            property: "opacity"
            from: 0
            to: 1
            duration: root.slideDuration
        }
    }

    // Color of a workspace with a window that wants attention.
    readonly property color urgentColor: theme.urgentColor

    // The list at this instant, names only. Quickshell updates it from Hyprland's
    // events.
    readonly property var current: Hyprland.workspaces.values
        .filter(ws => ws.name !== "special" && !ws.name.startsWith("special:") && (ws.focused || ws.toplevels.values.length > 0))
        .sort(root.compare)
        .map(ws => ws.name)

    // The drawn list. One change arrives in several events; the short wait joins
    // them all into a single width change.
    property var shown: []

    onCurrentChanged: settle.start()

    Component.onCompleted: {
        shown = current;
        forceLayout();
    }

    // Numeric ones (positive id) in order, then the named ones.
    function compare(a, b) {
        if (a.id > 0 && b.id > 0)
            return a.id - b.id;
        if (a.id > 0 || b.id > 0)
            return a.id > 0 ? -1 : 1;
        return a.name.localeCompare(b.name);
    }

    // Only starts if not already counting: events in a row don't put off the list.
    Timer {
        id: settle
        interval: 20
        onTriggered: root.shown = root.current
    }

    // Gives the height of one line, same as the clock's. Invisible, the Row ignores it.
    Text {
        id: line
        visible: false
        text: "0"
        font.pixelSize: root.theme.fontSize
    }

    Repeater {
        // ScriptModel: whoever stays in the list isn't recreated.
        model: ScriptModel {
            values: root.shown
        }

        Rectangle {
            id: cell

            required property string modelData
            readonly property var workspace: Hyprland.workspaces.values.find(ws => ws.name === modelData) ?? null
            readonly property bool focused: workspace?.focused === true
            readonly property bool urgent: workspace?.urgent === true

            // No space between them: the whole row is clickable.
            width: Math.max(height, Math.ceil(label.implicitWidth) + 10)
            height: line.implicitHeight
            radius: root.theme.cornerRadiusSmall
            color: Qt.alpha(root.foreground, focused ? 0.16 : 0)

            Behavior on color {
                ColorAnimation {
                    duration: 120
                }
            }

            Text {
                id: label

                anchors.centerIn: parent
                // Comes from the key: doesn't change if the workspace goes away before the list.
                text: cell.modelData
                textFormat: Text.PlainText
                color: cell.urgent ? root.urgentColor : Qt.alpha(root.foreground, cell.focused ? 1 : 0.6)
                font.pixelSize: root.theme.fontSize
                font.features: ({
                        "tnum": 1
                    })

                Behavior on color {
                    ColorAnimation {
                        duration: 120
                    }
                }
            }

            // The click area goes a bit above and below the highlight.
            MouseArea {
                anchors.fill: parent
                anchors.topMargin: -6
                anchors.bottomMargin: -6
                onClicked: {
                    if (cell.workspace && !cell.focused)
                        cell.workspace.activate();
                }
            }
        }
    }
}
