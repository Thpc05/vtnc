import QtQuick
import QtQuick.Controls.Basic
import "Keybinds.js" as Keybinds
import "Theme.js" as Theme

// The keybind list (index -1) or one keybind. Only shows and asks: the one that
// writes is KeybindStore.
Flickable {
    id: root

    required property var store // the KeybindStore
    required property int index
    required property var groups // names of the groups that commands open
    signal picked(int index) // -1: the list

    readonly property int margin: width < 500 ? 14 : 24
    readonly property bool wide: width - 2 * margin >= 560
    // As text: controls only change if the keybind changes.
    readonly property string entryText: index >= 0 && index < store.list.length ? JSON.stringify(store.list[index]) : ""
    readonly property var entry: entryText !== "" ? JSON.parse(entryText) : null
    readonly property var action: Keybinds.isObject(entry?.action) ? entry.action : ({})
    property var proposal: null // captured key awaiting confirmation
    property var draft: null // typed text not yet saved: { index, seen, key, value }
    // The type chosen on screen; only goes into the file along with the action.
    property var chosen: null // { entry, type }
    // Only from "entryText" and "chosen": a passing type would rebuild the field in use.
    readonly property string type: chosen && chosen.entry === entryText ? chosen.type
        : (entryText !== "" ? JSON.parse(entryText)?.action?.type : undefined) ?? "app"

    // The integration may have been copied after the window opened.
    Component.onCompleted: store.check()

    contentWidth: width
    contentHeight: content.implicitHeight + 2 * margin
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    acceptedButtons: Qt.NoButton
    ScrollBar.vertical: ScrollBar {}

    onIndexChanged: {
        contentY = 0;
        proposal = null;
        chosen = null;
        store.check();
    }
    onEntryTextChanged: proposal = null

    function copy() {
        const next = JSON.parse(entryText);
        return Keybinds.isObject(next) ? next : ({});
    }

    // Changes the action; whatever unknown it has stays.
    function setAction(changes) {
        const next = copy();
        next.action = Object.assign({}, action, changes);
        store.change(index, entryText, next);
    }

    function setKey(mods, key) {
        const next = copy();
        next.mods = Keybinds.combo({ mods: mods, key: key }).mods; // in order
        next.key = key;
        proposal = null;
        store.change(index, entryText, next);
    }

    // The captured key: saves, or warns first if it is already in use.
    function capture(mods, key) {
        const next = { mods: mods, key: key };
        const found = Keybinds.combo(next);
        if (!found)
            return;
        const now = Keybinds.combo(entry);
        if (now && now.mask === found.mask && now.key.toLowerCase() === found.key.toLowerCase()) {
            proposal = null;
            return;
        }
        const warnings = [];
        for (const other of store.repeated(next, index))
            warnings.push("Already the key of the keybind \"" + Keybinds.describe(other.action) + "\": both will fire together.");
        if (store.others(found).length > 0)
            warnings.push("Already in use in Hyprland: vtnc will take its place. " + (store.outdated
                ? "If the keybind is from your custom, both will fire, because the integration is outdated."
                : "If the keybind is from your custom, it is the one that stays."));
        if (warnings.length > 0)
            proposal = { mods: mods, key: key, label: Keybinds.label(next), warnings: warnings };
        else
            setKey(mods, key);
    }

    // Saves what was typed and still waits for Enter.
    function commit() {
        const waiting = draft;
        draft = null;
        if (!waiting)
            return;
        const next = JSON.parse(waiting.seen);
        next.action = Object.assign({}, next.action, { type: waiting.type });
        next.action[waiting.key] = waiting.value;
        store.change(waiting.index, waiting.seen, next);
    }

    function typed(key, value) {
        draft = { index: index, seen: entryText, type: type, key: key, value: value };
    }

    function pickApp(app) {
        const changes = { type: "app", id: app.id, name: app.name, command: [...app.command], directory: app.workingDirectory };
        // A terminal app needs one: the same default as the launcher.
        changes.terminal = app.runInTerminal ? action.terminal || "kitty" : "";
        setAction(changes);
    }

    function reveal(item) {
        const top = item.mapToItem(content, 0, 0).y + margin;
        if (top - 8 < contentY)
            contentY = Math.max(0, top - 8);
        else if (top + item.height + 8 > contentY + height)
            contentY = Math.min(top - 8, top + item.height + 8 - height);
    }

    Column {
        id: content

        x: root.margin
        y: root.margin
        width: root.width - 2 * root.margin
        spacing: 12

        Column {
            width: parent.width
            spacing: 2

            Text {
                width: parent.width
                text: root.index < 0 ? "Keybinds" : "Keybinds / " + Keybinds.label(root.entry)
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.dim
                font.pixelSize: 12
            }
            Text {
                width: parent.width
                text: root.index < 0 ? "Keybinds" : Keybinds.label(root.entry)
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.text
                font.pixelSize: 22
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
            font.pixelSize: 13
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
                font.pixelSize: 13
            }
            ActionButton {
                text: "Apply now"
                onClicked: root.store.applyNow()
            }
        }

        // The list.
        Column {
            width: parent.width
            visible: root.index < 0
            enabled: root.store.error === ""
            opacity: enabled ? 1 : 0.5
            spacing: 8

            Text {
                width: parent.width
                text: "vtnc keybinds. Each one takes the place of what already exists on the same key"
                    + (root.store.outdated ? "." : "; those in your custom win over these.")
                wrapMode: Text.Wrap
                color: Theme.dim
                font.pixelSize: 14
            }

            Repeater {
                model: root.index < 0 ? root.store.list.length : 0

                Button {
                    id: card

                    required property int index
                    readonly property var bind: root.store.list[index]
                    readonly property var problems: root.store.problems(index)

                    width: content.width
                    padding: 12
                    activeFocusOnTab: true
                    Keys.onReturnPressed: clicked()
                    Keys.onEnterPressed: clicked()
                    onClicked: root.picked(index)
                    onActiveFocusChanged: {
                        if (activeFocus)
                            root.reveal(this);
                    }

                    contentItem: Column {
                        spacing: 4

                        Text {
                            width: parent.width
                            text: Keybinds.label(card.bind)
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.accent
                            font.pixelSize: 14
                            font.bold: true
                        }
                        Text {
                            width: parent.width
                            text: Keybinds.describe(card.bind?.action)
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.text
                            font.pixelSize: 14
                        }
                        Text {
                            width: parent.width
                            visible: text !== ""
                            text: card.problems.join("\n")
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            color: Theme.error
                            font.pixelSize: 12
                        }
                    }
                    background: Rectangle {
                        radius: 12
                        color: card.hovered ? Theme.field : Theme.panel
                        border.width: card.activeFocus ? 2 : 1
                        border.color: card.activeFocus ? Theme.accent : Theme.border
                    }
                }
            }

            ActionButton {
                text: "Add keybind"
                onClicked: {
                    const added = root.store.add();
                    if (added >= 0)
                        root.picked(added);
                }
            }
        }

        // One keybind.
        Text {
            width: parent.width
            visible: text !== ""
            text: root.entry !== null ? root.store.problems(root.index).join("\n") : ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: Theme.error
            font.pixelSize: 13
        }

        Grid {
            width: parent.width
            visible: root.entry !== null
            enabled: root.store.error === ""
            opacity: enabled ? 1 : 0.5
            columns: root.wide ? 2 : 1
            spacing: 16

            Rectangle {
                width: root.wide ? (content.width - 16) / 2 : content.width
                height: keyColumn.implicitHeight + 28
                radius: 12
                color: Theme.panel
                border.color: Theme.border

                Column {
                    id: keyColumn

                    x: 14
                    y: 14
                    width: parent.width - 28
                    spacing: 12

                    Text {
                        text: "Key"
                        color: Theme.accent
                        font.pixelSize: 13
                        font.bold: true
                    }

                    // One per keybind: switching keybinds ends the capture.
                    Loader {
                        width: parent.width
                        active: root.entry !== null
                        sourceComponent: KeyCapture {
                            readonly property int owner: root.index
                            onOwnerChanged: stop()
                            text: Keybinds.label(root.entry)
                            onCaptureStarted: {
                                root.proposal = null;
                                root.store.refreshBinds();
                            }
                            onCaptured: (mods, key) => root.capture(mods, key)
                        }
                    }

                    Column {
                        width: parent.width
                        visible: root.proposal !== null
                        spacing: 8

                        Text {
                            width: parent.width
                            text: root.proposal ? root.proposal.label + ", not saved yet.\n" + root.proposal.warnings.join("\n") : ""
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            color: Theme.error
                            font.pixelSize: 13
                        }
                        Flow {
                            width: parent.width
                            spacing: 8

                            ActionButton {
                                text: "Use anyway"
                                onClicked: root.setKey(root.proposal.mods, root.proposal.key)
                            }
                            ActionButton {
                                text: "Keep the old one"
                                onClicked: root.proposal = null
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: root.wide ? (content.width - 16) / 2 : content.width
                height: actionColumn.implicitHeight + 28
                radius: 12
                color: Theme.panel
                border.color: Theme.border

                Column {
                    id: actionColumn

                    x: 14
                    y: 14
                    width: parent.width - 28
                    spacing: 16

                    Text {
                        text: "Action"
                        color: Theme.accent
                        font.pixelSize: 13
                        font.bold: true
                    }

                    Option {
                        width: parent.width
                        option: ({
                            name: "Type", type: "choice", default: "app", choices: [
                                { value: "app", name: "Open an app" },
                                { value: "vtnc", name: "vtnc command" },
                                { value: "command", name: "Custom command" }
                            ]
                        })
                        stored: root.type
                        onEdited: value => {
                            root.draft = null;
                            root.chosen = { entry: root.entryText, type: value };
                        }
                    }

                    Loader {
                        width: parent.width
                        active: root.entry !== null
                        sourceComponent: root.type === "app" ? appAction : root.type === "vtnc" ? vtncAction
                            : root.type === "command" ? commandAction : null
                    }
                }
            }
        }

        ActionButton {
            visible: root.entry !== null
            enabled: root.store.error === ""
            text: "Remove keybind"
            onClicked: {
                root.draft = null;
                if (root.store.change(root.index, root.entryText, null))
                    root.picked(-1);
            }
        }
    }

    Component {
        id: appAction

        Column {
            spacing: 10

            Text {
                width: parent.width
                text: Keybinds.run(root.action) && root.action.type === "app" ? Keybinds.describe(root.action) : "Choose an app."
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.text
                font.pixelSize: 14
            }

            AppPicker {
                width: parent.width
                current: root.action.type === "app" ? root.action.id ?? "" : ""
                onPicked: entry => root.pickApp(entry)
            }

            Option {
                width: parent.width
                visible: root.action.type === "app" && !!root.action.terminal
                option: ({ name: "Terminal", type: "text", default: "", help: "This app runs in a terminal. Enter saves." })
                stored: root.action.terminal
                onEdited: value => root.typed("terminal", value)
                onDropped: root.draft = null
                onCommitted: root.commit()
            }
        }
    }

    Component {
        id: vtncAction

        Column {
            spacing: 16

            Option {
                width: parent.width
                option: ({
                    name: "What to do", type: "choice", default: "toggle", choices: [
                        { value: "toggle", name: "Open or close" },
                        { value: "open", name: "Open" },
                        { value: "close", name: "Close" }
                    ]
                })
                stored: root.action.verb
                onEdited: value => root.setAction({ type: "vtnc", verb: value })
            }

            Option {
                width: parent.width
                option: ({
                    name: "Which one", type: "choice", default: "",
                    choices: [{ value: "", name: "Choose…" }, { value: "settings", name: "Settings" }]
                        .concat(root.groups.map(name => ({ value: name, name: "Group " + name })))
                })
                stored: root.action.group
                onEdited: value => root.setAction({ type: "vtnc", verb: root.action.verb ?? "toggle", group: value })
            }
        }
    }

    Component {
        id: commandAction

        Option {
            option: ({ name: "Command", type: "text", default: "", help: "Runs as in a terminal. Enter saves." })
            stored: root.action.type === "command" ? root.action.command : undefined
            onEdited: value => root.typed("command", value)
            onDropped: root.draft = null
            onCommitted: root.commit()
        }
    }
}
