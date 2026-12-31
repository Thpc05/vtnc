import QtQuick
import QtQuick.Controls.Basic
import "common/Keybinds.js" as Keybinds
import "common/Theme.js" as Theme

// The keybinds page: the summary, a group's list, the ready-made sets or one
// keybind, under the warnings that concern all of them. Only shows and asks: the
// changes go through KeybindStore.
Flickable {
    id: root

    required property var store // the KeybindStore
    required property string group // "": the summary; "ready": the ready-made sets
    required property string entryId // "": a list
    required property var openable // names of the groups that commands open
    signal picked(var path) // id of the tree node

    readonly property int margin: width < 500 ? Theme.narrowPageMargin : Theme.pageMargin
    readonly property var entry: entryId !== "" ? store.entry(entryId) : null
    property string lastId: "" // the entryId before
    readonly property string groupName: {
        const id = entry ? Keybinds.group(entry) : group;
        return id === "ready" ? "Ready-made" : Keybinds.GROUPS.find(found => found.id === id)?.name ?? "";
    }

    // Saves what was typed and still waits for Enter. false if it was refused.
    function commit() {
        return view.item && typeof view.item.commit === "function" ? view.item.commit() : true;
    }

    // A new view: ends any capture, typed text and choice.
    function reload() {
        view.source = "";
        view.setSource(view.file, { page: root });
    }

    // A card or the way back.
    function open(path) {
        if (!store.locked)
            picked(path);
    }

    function changeSet(set, remove) {
        if (!store.locked)
            store.changeSet(set, remove);
    }

    function add(type) {
        if (store.locked)
            return;
        const id = store.add(type);
        if (id !== "")
            picked(["bind", id]);
    }

    // Here and not in the keybind's view, which goes away along with it.
    function remove(id, seen) {
        if (store.locked)
            return;
        const path = ["keybinds", Keybinds.group(JSON.parse(seen))];
        // The new one only has to be forgotten.
        if (id === "draft")
            store.draft = null;
        else if (!store.change(id, seen, null))
            return;
        picked(path);
    }

    function reveal(item) {
        const top = item.mapToItem(content, 0, 0).y + margin;
        if (top - 8 < contentY)
            contentY = Math.max(0, top - 8);
        else if (top + item.height + 8 > contentY + height)
            contentY = Math.min(top - 8, top + item.height + 8 - height);
    }

    // Over the page while locked: takes the clicks and shows nothing. The keys can
    // still get to it, so what moves or changes the list checks "locked" too.
    MouseArea {
        parent: root
        anchors.fill: parent
        z: 1
        visible: root.store.locked
        acceptedButtons: Qt.AllButtons
    }

    // The integration may have been copied after the window opened.
    Component.onCompleted: store.check()

    contentWidth: width
    contentHeight: content.implicitHeight + 2 * margin
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    acceptedButtons: Qt.NoButton
    ScrollBar.vertical: ScrollBar {}

    onGroupChanged: {
        if (entryId === "")
            contentY = 0;
        // Which keys are in use may have changed.
        if (group === "ready")
            store.refreshBinds();
    }
    onEntryIdChanged: {
        // A new keybind that was saved is the same page.
        if (lastId !== "draft" || entryId === "")
            contentY = 0;
        lastId = entryId;
        store.check();
    }

    Column {
        id: content

        x: root.margin
        y: root.margin
        width: root.width - 2 * root.margin
        spacing: Theme.spacing

        // The tree doesn't show the keybinds: this is the way back to the list.
        ActionButton {
            visible: root.entry !== null
            text: "‹ " + root.groupName
            onClicked: root.open(["keybinds", Keybinds.group(root.entry)])
        }

        Column {
            width: parent.width
            spacing: 2

            Text {
                width: parent.width
                text: ["Keybinds", root.groupName, root.entry ? Keybinds.label(root.entry) : ""].filter(part => part !== "").join(" / ")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.dim
                font.pixelSize: Theme.captionSize
            }
            Text {
                width: parent.width
                text: root.entry ? Keybinds.label(root.entry) : root.groupName || "Keybinds"
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.text
                font.pixelSize: Theme.titleSize
                font.bold: true
            }
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: {
                const lines = [];
                if (root.store.error !== "")
                    lines.push("keybinds.json has a problem, nothing is saved until it is fixed. " + root.store.error);
                if (root.store.failure !== "")
                    lines.push(root.store.failure);
                if (root.store.warning !== "")
                    lines.push(root.store.warning);
                if (root.store.outdated)
                    lines.push("The integration is outdated (~/.config/hypr/vtnc/hyprland.lua): your custom doesn't win yet, and a keybind of yours on the same key fires too. Copy vtnc's hypr/hyprland.lua again.");
                if (!root.store.installed)
                    lines.push("The Hyprland integration isn't installed (~/.config/hypr/vtnc/): the list is saved, but the keybinds don't work.");
                else if (root.store.binds === null)
                    lines.push("Couldn't ask Hyprland which keys are in use.");
                return lines.join("\n");
            }
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: Theme.error
            font.pixelSize: Theme.noteSize
        }

        Column {
            width: parent.width
            visible: root.store.installed && root.store.error === "" && !root.store.applied && !root.store.busy
            spacing: 8

            Text {
                width: parent.width
                text: "Hyprland doesn't have this list yet."
                wrapMode: Text.Wrap
                color: Theme.error
                font.pixelSize: Theme.noteSize
            }
            ActionButton {
                text: "Apply now"
                onClicked: root.store.applyNow()
            }
        }

        Loader {
            id: view

            readonly property string file: root.entryId !== "" ? "KeybindDetail.qml"
                : root.group === "ready" ? "KeybindReady.qml" : "KeybindList.qml"

            width: parent.width
            onFileChanged: setSource(file, { page: root })
            Component.onCompleted: setSource(file, { page: root })
        }
    }
}
