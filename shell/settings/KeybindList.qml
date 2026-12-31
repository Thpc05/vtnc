import QtQuick
import "common/Keybinds.js" as Keybinds
import "common/Theme.js" as Theme

// Without a group, the summary: one card per group. With one, its keybinds.
Column {
    id: root

    required property var page // the KeybindPage
    readonly property var store: page.store
    readonly property var groups: store.groups
    readonly property var current: groups.find(group => group.id === page.group) ?? null

    enabled: store.error === ""
    opacity: enabled ? 1 : 0.5
    spacing: 8

    Text {
        width: parent.width
        text: root.current === null ? "Each vtnc keybind takes the place of what already exists on the same key"
                + (root.store.outdated ? "." : "; those in your custom win over these.")
            : root.current.id === "hyprland" ? "Actions of Hyprland itself. These come from your Hyprland config; adding them here isn't possible yet."
            : root.current.entries.length === 0 ? "No keybinds here yet." : ""
        visible: text !== ""
        wrapMode: Text.Wrap
        color: Theme.dim
        font.pixelSize: Theme.textSize
    }

    // The summary.
    Repeater {
        model: root.current === null ? root.groups.length : 0

        KeybindCard {
            id: summary

            required property int index
            readonly property var group: root.groups[index]
            readonly property int count: group.entries.length

            page: root.page
            width: root.width
            onClicked: root.page.picked(["keybinds", group.id])

            Text {
                width: parent.width
                text: summary.group.name + " — " + summary.count + (summary.count === 1 ? " keybind" : " keybinds")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.accent
                font.pixelSize: Theme.textSize
                font.bold: true
            }
            Repeater {
                model: Math.min(3, summary.count)

                Text {
                    required property int index
                    // When shrinking, the line disappears a moment after the list.
                    readonly property var bind: summary.group.entries[index]

                    width: parent.width
                    text: bind ? Keybinds.label(bind) + " · " + (bind.description || Keybinds.title(bind)) : ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.text
                    font.pixelSize: Theme.noteSize
                }
            }
            Text {
                visible: summary.count > 3
                text: "and " + (summary.count - 3) + " more"
                color: Theme.dim
                font.pixelSize: Theme.captionSize
            }
            Text {
                width: parent.width
                visible: summary.group.entries.some(entry => root.store.problems(entry).length > 0)
                text: "A keybind here has a problem."
                wrapMode: Text.Wrap
                color: Theme.error
                font.pixelSize: Theme.captionSize
            }
        }
    }

    // A group.
    Repeater {
        model: root.current?.entries.length ?? 0

        KeybindCard {
            id: card

            required property int index
            readonly property var bind: root.current?.entries[index] ?? null

            page: root.page
            width: root.width
            onClicked: root.page.picked(["bind", bind.id])

            Item {
                width: parent.width
                height: 18

                Text {
                    width: parent.width - tag.width - 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: card.bind ? Keybinds.label(card.bind) : ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.accent
                    font.pixelSize: Theme.textSize
                    font.bold: true
                }
                LevelTag {
                    id: tag
                    anchors.right: parent.right
                    level: card.bind?.level ?? "free"
                }
            }
            Text {
                width: parent.width
                text: card.bind ? Keybinds.title(card.bind) : ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.text
                font.pixelSize: Theme.textSize
            }
            Text {
                width: parent.width
                visible: text !== ""
                text: card.bind?.description ? String(card.bind.description) : ""
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                color: Theme.dim
                font.pixelSize: Theme.noteSize
            }
            Text {
                width: parent.width
                visible: text !== ""
                text: root.store.problems(card.bind).join("\n")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.error
                font.pixelSize: Theme.captionSize
            }
        }
    }

    ActionButton {
        visible: !!root.current?.add
        text: "Add keybind"
        onClicked: root.page.add(root.current.add)
    }
}
