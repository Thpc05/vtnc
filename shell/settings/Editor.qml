import QtQuick
import Quickshell
import Quickshell.Io
import "common"
import "common/Values.js" as Values

// The changes of the settings window. It shows each one at once and hands them,
// one at a time, to "vtnc set" and "vtnc reset": the window never writes
// vtnc.json. It also does "Undo all" and keeps why a change wasn't saved.
Scope {
    id: root

    required property string path // the vtnc.json

    property var data: null // the file's content, with what isn't in it yet
    readonly property alias error: store.error
    property string saveError: "" // stays until a new change, or the same one saved
    property string failed: "" // id of the change "saveError" is about, if any
    property bool closing: false // nothing from outside hides a failure

    // A change: { id, anchor, widgetType, option, key, value, fallback, restore }.
    // "restore": an "Undo all" one. "undefined" as value takes the option out.
    property var pending: [] // not sent yet, the newest of each option; "ready": may go
    property var current: null // the one whose command is running
    // id -> { anchor, widgetType, option, before }: what "Undo all" puts back.
    property var originals: ({})

    readonly property bool busy: current !== null || pending.length > 0
    readonly property bool canUndo: error === "" && store.data !== null && (pending.some(change => !change.restore)
        || (current !== null && !current.restore)
        || Object.values(originals).some(entry => JSON.stringify(store.value(entry.anchor, entry.widgetType, entry.option.key)) !== JSON.stringify(entry.before)))

    // The file was edited by someone else; "data" is still the previous one.
    signal replaced(var before, var after)

    Store {
        id: store
        path: root.path
        onDataChanged: root.refresh()
        onReplaced: (before, after) => root.outside(before, after)
        onErrorChanged: {
            // Fixed: the notice about the lost change no longer applies.
            if (error === "" && !root.closing)
                root.saveError = "";
        }
    }

    // Merges the changes of a dragged control or of typing.
    Timer {
        id: wait
        onTriggered: root.flush()
    }

    Process {
        id: command
        // Both are read: the command writes its answer to them.
        stdout: StdioCollector {}
        stderr: StdioCollector {
            id: errors
        }
        onExited: code => root.finished(code, errors.text)
    }

    function copy(object) {
        return JSON.parse(JSON.stringify(object));
    }

    // A new content of the file, from the command running or from someone else.
    function outside(before, after) {
        if (current && !current.landed) {
            const next = copy(before);
            if (store.apply(next, current) && JSON.stringify(next) === JSON.stringify(after)) {
                current.landed = true;
                return;
            }
        }
        if (!closing) {
            saveError = "";
            failed = "";
        }
        const same = change => change.widgetType === "" || store.samePlace(before, after, change.anchor);
        // Someone else's edit is where "Undo all" goes back to from now on.
        const next = {};
        if (current && !same(current))
            current.stale = true;
        else if (current && !current.restore && !current.landed)
            next[current.id] = original(current, after);
        originals = next;
        const kept = pending.filter(change => !change.restore && same(change));
        if (pending.some(change => !same(change))) {
            saveError = "The change in progress was dropped: the group's widget list changed in the file.";
            failed = "";
        }
        pending = kept;
        replaced(before, after);
    }

    function samePlace(before, after, anchor) {
        return store.samePlace(before, after, anchor);
    }

    function refresh() {
        if (!store.data)
            return;
        const next = copy(store.data);
        // The running one stays on screen until it is read back from the file.
        if (current && !current.landed && !current.stale)
            store.apply(next, current);
        for (const change of pending)
            store.apply(next, change);
        data = next;
    }

    function value(anchor, widgetType, key) {
        const object = data ? store.locate(data, anchor, widgetType) : null;
        return object ? Values.read(object, key) : undefined;
    }

    function changeId(anchor, key) {
        return JSON.stringify([anchor, key]);
    }

    // "delay": 0 sends now; otherwise waits. Typing restarts the count; dragging
    // doesn't, so the screen keeps up.
    function set(anchor, widgetType, option, value, delay, typing) {
        if (error !== "")
            return;
        const id = changeId(anchor, option.key);
        // A new change. More of the one that failed waits to be saved.
        if (id !== failed)
            saveError = "";
        pending = pending.filter(change => change.id !== id).concat([{
            id: id, anchor: anchor, widgetType: widgetType, option: option,
            key: option.key, value: value, fallback: option.default
        }]);
        refresh();
        if (delay === 0) {
            flush();
        } else if (typing || !wait.running || delay < wait.interval) {
            wait.interval = delay;
            wait.restart();
        }
    }

    // Gives up on a change not yet sent (the text became invalid).
    function cancel(anchor, key) {
        const id = changeId(anchor, key);
        if (pending.some(change => change.id === id)) {
            pending = pending.filter(change => change.id !== id);
            refresh();
        }
    }

    function flush() {
        wait.stop();
        for (const change of pending)
            change.ready = true;
        // Not from here: "send" reads the file, which can change the page, whose
        // field then loses focus and flushes again, in the middle of it.
        Qt.callLater(root.send);
    }

    // What "Undo all" needs to take "change" back, given the file's content.
    function original(change, content) {
        const object = store.locate(content, change.anchor, change.widgetType);
        return {
            anchor: change.anchor, widgetType: change.widgetType, option: change.option,
            before: object ? Values.read(object, change.key) : undefined
        };
    }

    // How "vtnc" names the item of a change, or "" if it can't. A widget goes by
    // name if it is the only one with it, which holds if the list is reordered.
    function item(change) {
        const name = change.anchor[1];
        if (change.anchor[0] === "islands")
            return "island/" + name;
        if (change.anchor.length === 2)
            return "group/" + name;
        // A group may be named like a widget of another: "clock/1".
        const free = which => !Object.prototype.hasOwnProperty.call(store.data.groups, name + "/" + which);
        const type = change.widgetType;
        const only = !/^[0-9]*$/.test(type) && !type.includes("/")
            && store.data.groups[name].widgets.filter(widget => widget?.type === type).length === 1;
        const which = only && free(type) ? type : free(change.anchor[3]) ? change.anchor[3] : "";
        return which === "" ? "" : "group/" + name + "/" + which;
    }

    // Starts the command of the next change that may go, if none is running.
    function send() {
        while (current === null && pending.some(change => change.ready)) {
            store.sync(); // may bring an outside edit, which drops changes
            if (error !== "") {
                saveError = "The last change wasn't saved.";
                failed = "";
                pending = [];
                break;
            }
            const change = pending.find(entry => entry.ready);
            if (!change)
                break;
            const rest = pending.filter(entry => entry !== change);
            // Nothing to do: the file already has it, or the item is gone.
            if (!store.apply(copy(store.data), change)) {
                if (change.id === failed)
                    saveError = "";
                pending = rest;
                continue;
            }
            const target = item(change);
            if (target === "") {
                saveError = "Couldn't change this widget: a group has the same name as it. Edit vtnc.json.";
                failed = "";
                pending = rest;
                continue;
            }
            if (!change.restore && !originals[change.id]) {
                const next = Object.assign({}, originals);
                next[change.id] = original(change, store.data);
                originals = next;
            }
            current = change; // before "pending": "busy" never drops in between
            pending = rest;
            const words = change.value === undefined ? ["reset", target, change.key]
                : ["set"].concat(change.restore ? ["--restore"] : [], [target, change.key, Values.format(change.value)]);
            // Through bash: a script that can't run still ends with "exited".
            command.command = ["bash", Quickshell.shellPath("../../bin/vtnc")].concat(words);
            command.running = true;
        }
        refresh();
    }

    function finished(code, message) {
        const change = current;
        store.sync(); // before letting go of the change: the screen never goes back
        change.landed = true;
        if (code !== 0) {
            saveError = message.replace(/^vtnc: /gm, "").trim() || "The last change wasn't saved.";
            failed = change.id;
        } else {
            if (change.id === failed)
                saveError = "";
            if (change.restore) {
                const next = Object.assign({}, originals);
                delete next[change.id];
                originals = next;
            }
        }
        // A process can't be started again from its own "exited": next cycle.
        // "current" stays until then, so "busy" never drops in between.
        Qt.callLater(root.next);
    }

    function next() {
        current = null;
        send();
    }

    function undo() {
        wait.stop();
        pending = [];
        saveError = "";
        failed = "";
        // An outside edit not seen yet becomes the reference.
        store.sync();
        if (error === "") {
            // Only what isn't as it was, or is about to stop being.
            pending = Object.keys(originals).filter(id => current?.id === id
                || JSON.stringify(store.value(originals[id].anchor, originals[id].widgetType, originals[id].option.key)) !== JSON.stringify(originals[id].before)
            ).map(id => {
                const entry = originals[id];
                // Not in the file, or nothing the shell used: back to the default.
                const unset = entry.before === undefined || entry.before === null
                    || (entry.option.type === "color" && entry.before === "") || !Values.valid(entry.option, entry.before);
                return {
                    id: id, anchor: entry.anchor, widgetType: entry.widgetType, option: entry.option,
                    key: entry.option.key, value: unset ? undefined : entry.before,
                    fallback: entry.option.default, restore: true, ready: true
                };
            });
        }
        send();
    }
}
