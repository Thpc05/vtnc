import QtQuick
import Quickshell
import Quickshell.Widgets

// Searches and opens apps. This file is the looks, keyboard and mouse; the search
// is in AppSearch.qml. Option: "terminal", which runs terminal apps (e.g. "kitty"
// or ["alacritty", "-e"]).
Item {
    id: root

    required property var options
    required property color foreground
    required property var theme

    // Requests to the group that contains it.
    readonly property bool wantsKeyboard: true
    signal closeRequested

    readonly property int rowHeight: 40
    readonly property int visibleRows: 6

    // Loaded by file name: the shell doesn't register the types of widget folders.
    Loader {
        id: search
        source: "AppSearch.qml"
    }

    readonly property var results: search.item?.filter(input.text) ?? []

    property int selected: 0
    // Last mouse position in the window; null until the first event.
    property var pointer: null

    // Fixed size: doesn't change with the number of results.
    implicitWidth: 388
    implicitHeight: field.height + theme.spacing + visibleRows * rowHeight

    // When it stops being "active", forgets the mouse: the stored position won't
    // apply when the group comes back.
    onEnabledChanged: {
        if (!enabled)
            pointer = null;
    }

    onResultsChanged: {
        selected = 0;
        list.positionViewAtBeginning();
    }

    function move(step) {
        selected = Math.max(0, Math.min(results.length - 1, selected + step));
        list.positionViewAtIndex(selected, ListView.Contain);
    }

    function launch(index) {
        const entry = results[index];
        if (!entry)
            return;
        search.item.open(entry, options.terminal);
        closeRequested();
    }

    Rectangle {
        id: field

        width: parent.width
        height: 36
        radius: root.theme.cornerRadius
        color: Qt.alpha(root.foreground, 0.08)

        TextInput {
            id: input

            anchors.fill: parent
            anchors.leftMargin: root.theme.padding
            anchors.rightMargin: root.theme.padding
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            color: root.foreground
            selectionColor: Qt.alpha(root.foreground, 0.3)
            selectedTextColor: root.foreground
            font.pixelSize: root.theme.fontSize

            // Focus comes back when an invisible group is shown again.
            Component.onCompleted: forceActiveFocus()
            onEnabledChanged: {
                if (enabled)
                    forceActiveFocus();
            }

            Keys.onUpPressed: root.move(-1)
            Keys.onDownPressed: root.move(1)
            Keys.onReturnPressed: root.launch(root.selected)
            Keys.onEnterPressed: root.launch(root.selected)
            Keys.onEscapePressed: root.closeRequested()

            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                visible: input.text === "" && input.preeditText === ""
                text: "Search apps"
                color: Qt.alpha(root.foreground, 0.5)
                font: input.font
            }
        }
    }

    ListView {
        id: list

        anchors.top: field.bottom
        anchors.topMargin: root.theme.spacing
        width: parent.width
        height: root.visibleRows * root.rowHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.results

        // Only mouse movement selects: a list that shows up or scrolls under a
        // still mouse keeps the position in the window.
        HoverHandler {
            id: hover

            // The mouse left or was covered: the stored position no longer counts.
            onHoveredChanged: {
                if (!hovered)
                    root.pointer = null;
            }

            onPointChanged: {
                // "enabled": when covered, the handler may still send an event.
                if (!hovered || !root.enabled)
                    return;
                const at = point.scenePosition;
                const last = root.pointer;
                root.pointer = Qt.point(at.x, at.y);
                if (!last || (last.x === at.x && last.y === at.y))
                    return;
                // From scene to content, wherever Qt puts the handler.
                const inContent = list.contentItem.mapFromItem(null, at.x, at.y);
                const index = list.indexAt(inContent.x, inContent.y);
                if (index >= 0)
                    root.selected = index;
            }
        }

        delegate: Rectangle {
            id: row

            required property var modelData
            required property int index
            readonly property string iconSource: {
                const icon = modelData.icon;
                return icon.startsWith("/") ? "file://" + icon : Quickshell.iconPath(icon, true);
            }

            width: ListView.view.width
            height: root.rowHeight
            radius: root.theme.cornerRadius
            color: index === root.selected ? Qt.alpha(root.foreground, 0.14) : "transparent"

            IconImage {
                id: image

                x: 8
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: 24
                source: row.iconSource
                asynchronous: true
            }

            // No icon: a square with the initial.
            Rectangle {
                anchors.fill: image
                visible: row.iconSource === "" || image.status === Image.Error
                radius: root.theme.cornerRadiusSmall
                color: Qt.alpha(root.foreground, 0.14)

                Text {
                    anchors.centerIn: parent
                    text: row.modelData.name.charAt(0).toUpperCase()
                    color: root.foreground
                    font.pixelSize: 13
                }
            }

            Text {
                anchors.left: image.right
                anchors.leftMargin: root.theme.padding
                anchors.right: parent.right
                anchors.rightMargin: root.theme.padding
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.name
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: root.foreground
                font.pixelSize: root.theme.fontSize
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.launch(row.index)
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 10
            visible: root.results.length === 0
            text: "No apps found"
            color: Qt.alpha(root.foreground, 0.6)
            font.pixelSize: root.theme.fontSize
        }
    }
}
