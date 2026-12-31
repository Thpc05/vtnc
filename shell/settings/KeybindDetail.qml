import QtQuick
import "common/Keybinds.js" as Keybinds
import "common/Theme.js" as Theme

// One keybind. What can be changed depends on its level: "free", everything;
// "recommended", the key; "needed", nothing; from the Hyprland config, the
// description.
Column {
    id: root

    required property var page // the KeybindPage
    readonly property var store: page.store
    readonly property string entryId: page.entryId
    // As text: controls only change if the keybind changes.
    readonly property string entryText: page.entry ? JSON.stringify(page.entry) : ""
    readonly property var entry: entryText !== "" ? JSON.parse(entryText) : null
    readonly property string level: entry?.level ?? ""
    readonly property var action: Keybinds.isObject(entry?.action) ? entry.action : ({})
    readonly property bool wide: width >= 560
    readonly property bool tap: Keybinds.LONE.test(String(entry?.key ?? ""))
    property var proposal: null // captured key awaiting confirmation
    property string refused: "" // why the captured key can't be used
    // Typed text not yet saved: { id, seen, changes }. "seen" is from when the typing started.
    property var waiting: null
    readonly property bool isDraft: entryId === "draft" // the new keybind
    // What was chosen of the action and isn't in the file: it only takes it complete.
    property var chosen: ({})
    readonly property string actionText: JSON.stringify(entry?.action ?? null)
    // Only from "entryText" and "chosen": a passing type would rebuild the field in use.
    readonly property string type: chosen.type
        ?? (entryText !== "" ? JSON.parse(entryText)?.action?.type : undefined) ?? "app"
    property var before: null // { text, busy }: from before an outside edit

    spacing: Theme.spacing

    onEntryIdChanged: {
        chosen = ({});
        refused = "";
    }
    onActionTextChanged: chosen = ({})
    onEntryTextChanged: proposal = null
    // Gone along with its keybind, removed outside.
    Component.onDestruction: {
        if (waiting !== null || keyField.item?.capturing)
            store.drop();
    }

    Connections {
        target: root.store
        // What was typed still goes to the same keybind after a change of ours.
        function onFollowed(from, to) {
            if (root.waiting?.id === from)
                root.waiting = { id: to, seen: JSON.stringify(root.store.entry(to)), changes: root.waiting.changes };
        }
        function onRefused() {
            if (root.waiting === null && keyField.item?.capturing !== true)
                Qt.callLater(root.page.reload);
        }
        function onOutsideBefore() {
            root.before = {
                text: root.entryText,
                busy: root.waiting !== null || root.proposal !== null || keyField.item?.capturing === true
                    || root.Window.activeFocusItem?.dirty === true
            };
        }
        // Another keybind, or a changed one, is under this id now: nothing in progress goes to it.
        function onOutsideAfter() {
            if (root.entryText === root.before.text)
                return;
            root.waiting = null;
            if (root.before.busy)
                root.store.drop();
            Qt.callLater(root.page.reload);
        }
    }

    // The only way to change the keybind: what was typed is saved first, so the
    // other change doesn't leave it behind.
    function change(changes) {
        if (commit())
            store.change(entryId, entryText, changes);
    }

    // The action on screen for "wanted": what the file has only under its own type,
    // so another type starts empty. Whatever unknown it has stays.
    function actionOf(wanted) {
        const stored = Object.assign({}, action);
        if (wanted !== stored.type) {
            for (const field of ["id", "name", "command", "directory", "terminal", "verb", "group", "dispatch", "value"])
                delete stored[field];
        }
        return Object.assign(stored, wanted === type ? chosen : {}, { type: wanted });
    }

    // Changes the action. Incomplete, it waits on screen for the rest.
    function setAction(changes) {
        if (!commit())
            return;
        const current = actionOf(changes.type ?? type);
        const next = Object.assign(current, typeof changes === "function" ? changes(current) : changes);
        if (!isDraft) {
            chosen = next;
            if (!Keybinds.run(next))
                return;
        }
        store.change(entryId, entryText, { action: next });
    }

    function setKey(mods, key) {
        proposal = null;
        change({ mods: Keybinds.combo({ mods: mods, key: key }).mods, key: key }); // in order
    }

    // The captured key: saves, or warns first if it is already in use. The key of a
    // "needed" keybind is refused.
    function capture(mods, key) {
        const next = { mods: mods, key: key };
        const found = Keybinds.combo(next);
        proposal = null;
        refused = "";
        // A captured key counts for the discard warning, even one not used.
        if (isDraft)
            store.draft.touched = true;
        if (!found)
            return;
        const needed = store.reserved(next, entryId);
        if (needed) {
            refused = Keybinds.label(next) + " is reserved for \"" + Keybinds.describe(needed.action)
                + "\", which can't be changed. Choose another key.";
            return;
        }
        const now = Keybinds.combo(entry);
        if (now && now.mask === found.mask && now.key.toLowerCase() === found.key.toLowerCase())
            return;
        const warnings = [];
        for (const other of store.repeated(next, entryId))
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

    function useDefault() {
        const own = store.project.find(found => found.id === entryId);
        // With a wrong key in the file the default is in use already: only clears it.
        if (entry.ignored)
            setKey(own.mods, own.key);
        else
            capture(own.mods, own.key);
    }

    // Saves what was typed and still waits for Enter. false if it was refused.
    function commit() {
        const typedText = waiting;
        waiting = null;
        return !typedText || store.change(typedText.id, typedText.seen, typedText.changes);
    }

    function typed(changes) {
        waiting = { id: entryId, seen: waiting ? waiting.seen : entryText, changes: changes };
    }

    Row {
        width: parent.width
        spacing: 8
        visible: root.entry !== null

        LevelTag {
            id: tag
            level: root.level || "free"
        }
        Text {
            width: parent.width - tag.width - 8
            text: root.level === "recommended" ? "Part of vtnc: only the key can be changed."
                : root.level === "needed" ? "Part of vtnc: it can't be changed or removed."
                : root.level === "config" ? "From your Hyprland config: only the description can be changed here."
                : ""
            wrapMode: Text.Wrap
            color: Theme.dim
            font.pixelSize: Theme.noteSize
        }
    }

    Text {
        width: parent.width
        visible: root.isDraft
        text: "Not saved yet: choose a key and an action. Leaving this page or closing the window discards it."
        wrapMode: Text.Wrap
        color: Theme.accent
        font.pixelSize: Theme.noteSize
    }

    Text {
        width: parent.width
        visible: text !== ""
        text: root.store.problems(root.entry).join("\n")
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Theme.error
        font.pixelSize: Theme.noteSize
    }

    Option {
        width: parent.width
        visible: root.level === "free" || root.level === "config"
        enabled: root.store.error === ""
        option: ({ name: "Description", type: "text", default: "", optional: true, help: "Optional. Enter saves." })
        stored: root.entry?.description
        onEdited: value => root.typed({ description: value })
        onDropped: root.waiting = null
        onCommitted: root.commit()
    }

    Text {
        width: parent.width
        visible: (root.level === "recommended" || root.level === "needed") && text !== ""
        text: String(root.entry?.description ?? "")
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Theme.text
        font.pixelSize: Theme.textSize
    }

    Grid {
        width: parent.width
        visible: root.entry !== null
        enabled: root.store.error === ""
        opacity: enabled ? 1 : 0.5
        columns: root.wide ? 2 : 1
        spacing: Theme.gap

        Rectangle {
            width: root.wide ? (root.width - Theme.gap) / 2 : root.width
            height: keyColumn.implicitHeight + 2 * Theme.cardPadding
            radius: Theme.cardRadius
            color: Theme.panel
            border.color: Theme.border

            Column {
                id: keyColumn

                x: Theme.cardPadding
                y: Theme.cardPadding
                width: parent.width - 2 * Theme.cardPadding
                spacing: Theme.spacing

                Text {
                    text: "Key"
                    color: Theme.accent
                    font.pixelSize: Theme.noteSize
                    font.bold: true
                }

                Text {
                    width: parent.width
                    visible: root.level === "needed" || root.level === "config"
                    text: root.entry ? Keybinds.label(root.entry) : ""
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Theme.text
                    font.pixelSize: Theme.textSize
                }

                // One per keybind: switching keybinds ends the capture.
                Loader {
                    id: keyField

                    width: parent.width
                    visible: active
                    active: root.level === "free" || root.level === "recommended"
                    sourceComponent: KeyCapture {
                        readonly property string owner: root.entryId
                        onOwnerChanged: stop()
                        text: Keybinds.label(root.entry)
                        onCaptureStarted: {
                            root.proposal = null;
                            root.refused = "";
                            root.store.refreshBinds();
                        }
                        onCaptured: (mods, key) => root.capture(mods, key)
                    }
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    text: root.refused
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Theme.error
                    font.pixelSize: Theme.noteSize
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
                        font.pixelSize: Theme.noteSize
                    }
                    Flow {
                        width: parent.width
                        spacing: Theme.smallSpacing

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

                ActionButton {
                    visible: root.level === "recommended" && (root.entry?.changed === true || root.entry?.ignored !== undefined)
                    text: "Use default key"
                    onClicked: root.useDefault()
                }

                // Each apply rereads the whole Hyprland config, without the old bind.
                Text {
                    width: parent.width
                    visible: root.level === "recommended" && root.store.applied
                    text: "A key vtnc stops using goes back to what your Hyprland config has on it."
                    wrapMode: Text.Wrap
                    color: Theme.dim
                    font.pixelSize: Theme.captionSize
                }

                Option {
                    width: parent.width
                    visible: root.level === "free" && !root.tap
                    option: ({ name: "Repeat while held", type: "boolean", default: false })
                    stored: root.entry?.repeating
                    onEdited: value => root.change({ repeating: value })
                }

                Text {
                    width: parent.width
                    visible: root.level === "free" && root.tap
                    text: "Repeating doesn't apply to a tap."
                    wrapMode: Text.Wrap
                    color: Theme.dim
                    font.pixelSize: Theme.captionSize
                }

                Option {
                    width: parent.width
                    visible: root.level === "free"
                    option: ({ name: "Works when locked", type: "boolean", default: false })
                    stored: root.entry?.locked
                    onEdited: value => root.change({ locked: value })
                }
            }
        }

        Rectangle {
            width: root.wide ? (root.width - Theme.gap) / 2 : root.width
            height: actionColumn.implicitHeight + 2 * Theme.cardPadding
            radius: Theme.cardRadius
            color: Theme.panel
            border.color: Theme.border

            Column {
                id: actionColumn

                x: Theme.cardPadding
                y: Theme.cardPadding
                width: parent.width - 2 * Theme.cardPadding
                spacing: Theme.gap

                Text {
                    text: "Action"
                    color: Theme.accent
                    font.pixelSize: Theme.noteSize
                    font.bold: true
                }

                Text {
                    width: parent.width
                    visible: root.level !== "free" && root.entry !== null
                    text: visible ? Keybinds.title(root.entry) : ""
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Theme.text
                    font.pixelSize: Theme.textSize
                }

                Text {
                    width: parent.width
                    visible: root.level === "config"
                    text: "Hyprland only tells which kind of action this is, not its details."
                    wrapMode: Text.Wrap
                    color: Theme.dim
                    font.pixelSize: Theme.captionSize
                }

                Loader {
                    width: parent.width
                    visible: active
                    active: root.level === "free"
                    sourceComponent: KeybindAction {
                        type: root.type
                        action: root.actionOf(root.type)
                        openable: root.page.openable
                        onTypeChosen: value => {
                            root.waiting = null;
                            if (root.isDraft)
                                root.setAction({ type: value });
                            else
                                root.chosen = { type: value };
                        }
                        onChanged: changes => root.setAction(changes)
                        // With the type on screen, which may not be in the file yet.
                        onTyped: (key, value) => root.typed(key === "terminal" && !root.isDraft ? { terminal: value }
                            : { action: Object.assign(root.actionOf(root.type), { [key]: value }) })
                        onDropped: root.waiting = null
                        onCommitted: root.commit()
                    }
                }
            }
        }
    }

    ActionButton {
        visible: root.level === "free"
        enabled: root.store.error === ""
        text: "Remove keybind"
        onClicked: {
            root.waiting = null;
            root.page.remove(root.entryId, root.entryText);
        }
    }
}
