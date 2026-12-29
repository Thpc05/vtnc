import QtQuick
import Quickshell
import Quickshell.Widgets

// Searches and opens apps. Option: "terminal", which runs terminal apps
// (e.g. "kitty" or ["alacritty", "-e"]).
Item {
    id: root

    required property var options
    required property color foreground

    // Requests to the group that contains it.
    readonly property bool wantsKeyboard: true
    signal closeRequested

    readonly property int rowHeight: 40
    readonly property int visibleRows: 6

    // The menu apps (Quickshell already drops NoDisplay and Hidden), in
    // alphabetical order, with the name ready to compare.
    readonly property var apps: DesktopEntries.applications.values
        .filter(entry => entry.command.length > 0)
        .map(entry => ({ key: root.fold(entry.name), entry: entry }))
        .sort((a, b) => a.key.localeCompare(b.key))

    // Those starting with the text, then those only containing it.
    readonly property var results: {
        const query = fold(input.text);
        const starts = apps.filter(app => app.key.startsWith(query));
        const contains = apps.filter(app => app.key.indexOf(query) > 0);
        return starts.concat(contains).map(app => app.entry);
    }

    property int selected: 0
    // Last mouse position in the window; null until the first event.
    property var pointer: null

    // Fixed size: doesn't change with the number of results.
    implicitWidth: 388
    implicitHeight: field.height + 8 + visibleRows * rowHeight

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

    // Lowercase and without accents.
    function fold(text) {
        return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    }

    function move(step) {
        selected = Math.max(0, Math.min(results.length - 1, selected + step));
        list.positionViewAtIndex(selected, ListView.Contain);
    }

    function terminalCommand() {
        const terminal = options.terminal;
        if (typeof terminal === "string" && terminal !== "")
            return [terminal];
        // A JSON list gets here as a Qt list, which Array.isArray rejects.
        const parts = [];
        for (let i = 0; typeof terminal === "object" && i < (terminal?.length ?? 0); i++)
            parts.push(terminal[i]);
        if (parts.length > 0 && parts.every(part => typeof part === "string"))
            return parts;
        if (terminal !== undefined)
            console.warn("vtnc: launcher: \"terminal\" must be a text or a list of texts, using \"kitty\".");
        return ["kitty"];
    }

    function launch(index) {
        const entry = results[index];
        if (!entry)
            return;
        // execDetached: the app stays open when vtnc closes.
        Quickshell.execDetached({
            command: (entry.runInTerminal ? terminalCommand() : []).concat([...entry.command]),
            workingDirectory: entry.workingDirectory || Quickshell.env("HOME")
        });
        closeRequested();
    }

    Rectangle {
        id: field

        width: parent.width
        height: 36
        radius: 12
        color: Qt.alpha(root.foreground, 0.08)

        TextInput {
            id: input

            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            color: root.foreground
            selectionColor: Qt.alpha(root.foreground, 0.3)
            selectedTextColor: root.foreground
            font.pixelSize: 15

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
        anchors.topMargin: 8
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
            radius: 12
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
                radius: 6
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
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.name
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: root.foreground
                font.pixelSize: 15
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
            font.pixelSize: 15
        }
    }
}
