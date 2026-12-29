import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "Theme.js" as Theme

// Busca e escolhe um dos aplicativos instalados.
Column {
    id: root

    required property string current // o id do escolhido
    signal picked(var entry)

    readonly property var apps: DesktopEntries.applications.values
        .filter(entry => entry.command.length > 0)
        .sort((a, b) => a.name.localeCompare(b.name))
    readonly property var results: apps.filter(entry => fold(entry.name).indexOf(fold(search.text)) >= 0)

    spacing: 6

    // Minúsculas e sem acentos.
    function fold(text) {
        return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    }

    TextField {
        id: search

        width: parent.width
        implicitHeight: 32
        activeFocusOnTab: true
        selectByMouse: true
        placeholderText: "Buscar aplicativo"
        placeholderTextColor: Theme.dim
        color: Theme.text
        font.pixelSize: 14
        Keys.onDownPressed: view.forceActiveFocus()
        onAccepted: {
            // Sem nada digitado não há o que escolher.
            if (search.text.trim() !== "" && root.results.length > 0)
                root.picked(root.results[0]);
        }
        background: Rectangle {
            radius: 8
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
            radius: 6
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
                font.pixelSize: 14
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
            text: "Nenhum aplicativo encontrado"
            color: Theme.dim
            font.pixelSize: 13
        }
    }
}
