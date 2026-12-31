import QtQuick
import Quickshell.Io
import "common/Keybinds.js" as Keybinds
import "common/Theme.js" as Theme

// The ready-made sets of keybinds, one card each, with what is on their keys before
// they are added.
Column {
    id: root

    required property var page // the KeybindPage
    readonly property var store: page.store
    property var absent: [] // programs the sets need that aren't installed

    enabled: store.error === ""
    opacity: enabled ? 1 : 0.5
    spacing: 8

    Process {
        running: true
        command: ["bash", "-c", "for program; do command -v -- \"$program\" >/dev/null || echo \"$program\"; done", "bash"]
            .concat([].concat(...root.store.sets.map(set => set.needs ?? [])))
        stdout: StdioCollector {
            onStreamFinished: root.absent = text.split("\n").filter(line => line !== "")
        }
    }

    // What to say about one keybind of a set, and whether it deserves attention.
    function status(found) {
        const named = entry => "\"" + Keybinds.title(entry) + "\"";
        if (found.exact.length > 0)
            return { text: "added", warn: false };
        if (found.present.length > 0)
            return { text: "there, as you have it", warn: false };
        if (found.taken.length > 0)
            return { text: "key used by your keybind " + found.taken.map(named).join(", ") + ": this one is skipped", warn: true };
        if (found.config.length > 0)
            return { text: "replaces yours (" + found.config.map(entry => entry.what
                + (entry.description ? ", " + entry.description : "")).join("; ") + ")", warn: false };
        return { text: "", warn: false };
    }

    Text {
        width: parent.width
        text: "Sets of keybinds to start from. Nothing is added by itself, and each keybind added can then be changed or removed. "
            + "Removing a set keeps the ones you changed. \"Replaces yours\": the key is in your Hyprland config, and vtnc's keybind "
            + "takes its place; one from your custom folder " + (root.store.outdated ? "fires too." : "stays.")
        wrapMode: Text.Wrap
        color: Theme.dim
        font.pixelSize: Theme.textSize
    }

    Text {
        width: parent.width
        visible: text !== ""
        text: root.store.setsError
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Theme.error
        font.pixelSize: Theme.textSize
    }

    Repeater {
        model: root.store.sets.length

        Rectangle {
            id: card

            required property int index
            readonly property var set: root.store.sets[index]
            readonly property var states: Keybinds.readyState(set, root.store.entries, root.store.keysyms())
            readonly property int there: states.filter(found => found.present.length > 0).length
            readonly property bool addable: states.some(found => found.present.length === 0 && found.taken.length === 0)
            readonly property bool removable: states.some(found => found.exact.length > 0)
            readonly property var missing: (set.needs ?? []).filter(program => root.absent.includes(program))

            width: root.width
            height: lines.implicitHeight + 2 * Theme.cardPadding
            radius: Theme.cardRadius
            color: Theme.panel
            border.color: Theme.border

            Column {
                id: lines

                x: Theme.cardPadding
                y: Theme.cardPadding
                width: parent.width - 2 * Theme.cardPadding
                spacing: 4

                Text {
                    width: parent.width
                    text: card.set.title + " — " + (card.there === 0 ? "not added" : card.there === card.states.length ? "added"
                        : "partly added (" + card.there + " of " + card.states.length + ")")
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Theme.accent
                    font.pixelSize: Theme.textSize
                    font.bold: true
                }
                Text {
                    width: parent.width
                    text: card.set.description
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Theme.text
                    font.pixelSize: Theme.textSize
                }
                Text {
                    width: parent.width
                    visible: card.missing.length > 0
                    text: card.missing.join(", ") + " wasn't found: keybinds that need it won't work until it is installed."
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Theme.error
                    font.pixelSize: Theme.noteSize
                }

                Repeater {
                    model: card.states.length

                    Text {
                        required property int index
                        // When shrinking, the line disappears a moment after the list.
                        readonly property var found: card.states[index] ?? null
                        readonly property var status: found ? root.status(found) : ({ text: "", warn: false })

                        width: lines.width
                        text: found ? Keybinds.label(found.bind) + " · " + Keybinds.describe(found.bind.action)
                            + (status.text === "" ? "" : " — " + status.text) : ""
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        color: status.warn ? Theme.error : Theme.dim
                        font.pixelSize: Theme.noteSize
                    }
                }

                Flow {
                    width: parent.width
                    spacing: Theme.smallSpacing
                    topPadding: 4

                    ActionButton {
                        visible: card.addable
                        text: card.there === 0 ? "Add" : "Add the rest"
                        onClicked: root.page.changeSet(card.set, false)
                        onActiveFocusChanged: {
                            if (activeFocus)
                                root.page.reveal(this);
                        }
                    }
                    ActionButton {
                        visible: card.removable
                        text: "Remove"
                        onClicked: root.page.changeSet(card.set, true)
                        onActiveFocusChanged: {
                            if (activeFocus)
                                root.page.reveal(this);
                        }
                    }
                }
            }
        }
    }
}
