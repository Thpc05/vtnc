import QtQuick
import QtQuick.Controls.Basic
import "common/Keybinds.js" as Keybinds
import "common/Theme.js" as Theme

// The keybinds page: the summary, a group's list or one keybind, under the warnings
// that concern all of them. Only shows and asks: the one that writes is KeybindStore.
Flickable {
    id: root

    required property var store // the KeybindStore
    required property string group // "": the summary
    required property string entryId // "": a list
    required property var openable // names of the groups that commands open
    signal picked(var path) // id of the tree node

    readonly property int margin: width < 500 ? Theme.narrowPageMargin : Theme.pageMargin
    readonly property var entry: entryId !== "" ? store.entry(entryId) : null
    readonly property string groupName: {
        const id = entry ? Keybinds.group(entry) : group;
        return Keybinds.GROUPS.find(found => found.id === id)?.name ?? "";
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

    function add(type) {
        const id = store.add(type);
        if (id !== "")
            picked(["bind", id]);
    }

    // Here and not in the keybind's view, which goes away along with it.
    function remove(id, seen) {
        const path = ["keybinds", Keybinds.group(JSON.parse(seen))];
        if (store.change(id, seen, null))
            picked(path);
    }

    function reveal(item) {
        const top = item.mapToItem(content, 0, 0).y + margin;
        if (top - 8 < contentY)
            contentY = Math.max(0, top - 8);
        else if (top + item.height + 8 > contentY + height)
            contentY = Math.min(top - 8, top + item.height + 8 - height);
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
    }
    onEntryIdChanged: {
        contentY = 0;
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
            onClicked: root.picked(["keybinds", Keybinds.group(root.entry)])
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
                if (root.store.saveError !== "")
                    lines.push(root.store.saveError);
                if (root.store.applyError !== "")
                    lines.push(root.store.applyError);
                if (root.store.copyNotice !== "")
                    lines.push(root.store.copyNotice);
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
            visible: root.store.installed && root.store.error === "" && !root.store.applied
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

            readonly property string file: root.entryId !== "" ? "KeybindDetail.qml" : "KeybindList.qml"

            width: parent.width
            onFileChanged: setSource(file, { page: root })
            Component.onCompleted: setSource(file, { page: root })
        }
    }
}
