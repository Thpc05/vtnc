import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "common/Theme.js" as Theme

// Searches and picks one of the installed apps.
Column {
    id: root

    required property string current // the chosen one's id
    signal picked(var entry)

    readonly property var apps: DesktopEntries.applications.values
        .filter(entry => entry.command.length > 0)
        .sort((a, b) => a.name.localeCompare(b.name))
    readonly property var results: apps.filter(entry => fold(entry.name).indexOf(fold(search.text)) >= 0)

    spacing: 6

    // Lowercase and without accents.
    function fold(text) {
        return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    }

    TextField {
        id: search

        width: parent.width
        implicitHeight: Theme.controlHeight
        activeFocusOnTab: true
        selectByMouse: true
        placeholderText: "Search app"
        placeholderTextColor: Theme.dim
        color: Theme.text
        font.pixelSize: Theme.textSize
        Keys.onDownPressed: view.forceActiveFocus()
        onAccepted: {
            // With nothing typed there is nothing to pick.
            if (search.text.trim() !== "" && root.results.length > 0)
                root.picked(root.results[0]);
        }
        background: Rectangle {
            radius: Theme.controlRadius
            color: Theme.field
            border.width: search.activeFocus ? 2 : 1
            border.color: search.activeFocus ? Theme.accent : Theme.border
        }
    }

    ListView {
        id: view

        width: parent.width
        height: 6 * 30
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: true
        keyNavigationEnabled: true
        model: root.results
        ScrollBar.vertical: ScrollBar {}
        Keys.onReturnPressed: view.currentItem?.choose()
        Keys.onEnterPressed: view.currentItem?.choose()
        Keys.onSpacePressed: view.currentItem?.choose()

        delegate: Rectangle {
            id: row

            required property var modelData
            required property int index
            readonly property bool chosen: modelData.id === root.current

            function choose() {
                root.picked(modelData);
            }

            width: view.width
            height: 30
            radius: Theme.rowRadius
            color: chosen ? Theme.selected : hover.hovered ? Theme.field : "transparent"
            border.width: view.activeFocus && view.currentIndex === index ? 1 : 0
            border.color: Theme.accent

            Text {
                x: 10
                width: parent.width - 20
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.name
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.text
                font.pixelSize: Theme.textSize
            }

            HoverHandler {
                id: hover
            }

            MouseArea {
                anchors.fill: parent
                onClicked: row.choose()
            }
        }

        Text {
            x: 10
            y: 6
            visible: root.results.length === 0
            text: "No apps found"
            color: Theme.dim
            font.pixelSize: Theme.noteSize
        }
    }
}
