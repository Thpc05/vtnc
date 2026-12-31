import QtQuick
import Quickshell
import Quickshell.Io
import "Values.js" as Values

// The vtnc.json as the window and the API see it: reads, follows outside edits and writes.
// Only changes the requested key, always on top of the file's current content.
Scope {
    id: root

    required property string path

    property var data: null // the last good version, with what is left to write
    property string error: "" // file missing or broken: nothing is written
    property string saveError: ""
    readonly property bool canUndo: error === "" && original !== "" && (pending.length > 0 || goodText !== original)

    property string original: "" // where "undo" goes back to
    property string goodText: "" // the last good content of the file
    property var fileData: null // goodText already parsed
    property var pending: [] // [{ id, anchor, widgetType, key, value, fallback }]
    property bool writeFailed: false
    // An outside edit took effect; "data" is still the previous one.
    signal replaced(var before, var after)

    // Reads and writes right away: writing always starts from what is on disk, and
    // the last one ends before the window goes away. "atomicWrites" swaps the file
    // at once and, for a link, swaps the target and keeps the link.
    FileView {
        id: file
        path: root.path
        blockAllReads: true
        blockWrites: true
        atomicWrites: true
        printErrors: false
        watchChanges: true
        onFileChanged: changed.start()
        onSaveFailed: root.writeFailed = true
    }

    // The folder covers a swapped link or a recreated folder.
    FileView {
        path: root.path.substring(0, root.path.lastIndexOf("/"))
        preload: false
        printErrors: false
        watchChanges: true
        onFileChanged: changed.start()
    }

    Timer {
        id: changed
        interval: 100
        onTriggered: root.sync()
    }

    // Merges the changes of a dragged control or of typing.
    Timer {
        id: save
        onTriggered: root.flush()
    }

    Component.onCompleted: sync()
    // The window closed before the time was up: writes what is left.
    Component.onDestruction: flush()

    // Reads the file. A good text different from the last can only come from outside.
    function sync() {
        file.reload();
        const text = file.text();
        let parsed = null;
        try {
            parsed = JSON.parse(text);
        } catch (failure) {
            error = text ? "Invalid JSON: " + failure.message : "The file is missing or empty.";
            return;
        }
        if (!Values.isObject(parsed) || !Values.isObject(parsed.islands) || !Values.isObject(parsed.groups)) {
            error = "The description needs the \"islands\" and \"groups\" objects.";
            return;
        }
        // Fixed: the notice about the lost change no longer applies.
        if (error !== "")
            saveError = "";
        error = "";
        if (text === goodText)
            return;
        const before = fileData;
        goodText = text;
        original = text;
        fileData = parsed;
        saveError = "";
        if (before) {
            const kept = pending.filter(patch => patch.widgetType === "" || samePlace(before, parsed, patch.anchor));
            if (kept.length < pending.length) {
                pending = kept;
                saveError = "The change in progress was dropped: the group's widget list changed in the file.";
            }
            replaced(before, parsed);
        }
        refresh();
    }

    // Whether the widget at "anchor" (["groups", name, "widgets", position]) is
    // surely still the same: nothing changed up to it, or the types stay in the
    // same places and it is equal or was the only one of its type to change.
    function samePlace(before, after, anchor) {
        const position = anchor[3];
        const old = before.groups[anchor[1]]?.widgets;
        const now = after.groups[anchor[1]]?.widgets;
        if (!Array.isArray(old) || !Array.isArray(now) || position >= now.length)
            return false;
        const same = i => JSON.stringify(old[i]) === JSON.stringify(now[i]);
        if (old.slice(0, position + 1).every((widget, i) => same(i)))
            return true;
        return old.length === now.length && old.every((widget, i) => widget?.type === now[i]?.type)
            && (same(position) || old.every((widget, i) => i === position || widget?.type !== old[position]?.type || same(i)));
    }

    // The object at "anchor" (e.g. ["groups", "clock", "widgets", 1]), or null. The
    // type checks that the widget at that position is still the same.
    function locate(object, anchor, widgetType) {
        for (const part of anchor) {
            if (typeof object !== "object" || object === null || !Object.prototype.hasOwnProperty.call(object, part))
                return null;
            object = object[part];
        }
        if (!Values.isObject(object) || (widgetType !== "" && object.type !== widgetType))
            return null;
        return object;
    }

    // Applies a change; returns whether anything changed. A missing option only
    // goes into the file if the value differs from the default. An undefined value
    // takes the option out of the file.
    function apply(target, patch) {
        const object = locate(target, patch.anchor, patch.widgetType);
        if (!object)
            return false;
        if (patch.value === undefined)
            return Values.remove(object, patch.key);
        const current = Values.read(object, patch.key);
        const next = current === undefined ? patch.fallback : current;
        if (JSON.stringify(next) === JSON.stringify(patch.value))
            return false;
        const parts = patch.key.split(".");
        let parent = object;
        for (const part of parts.slice(0, -1)) {
            if (!Values.isObject(parent[part]))
                parent[part] = {};
            parent = parent[part];
        }
        parent[parts[parts.length - 1]] = patch.value;
        return true;
    }

    function refresh() {
        if (!fileData)
            return;
        const next = JSON.parse(JSON.stringify(fileData));
        for (const patch of pending)
            apply(next, patch);
        data = next;
    }

    function value(anchor, widgetType, key) {
        const object = data ? locate(data, anchor, widgetType) : null;
        return object ? Values.read(object, key) : undefined;
    }

    function patchId(anchor, key) {
        return JSON.stringify([anchor, key]);
    }

    // "delay": 0 writes now; otherwise waits. Typing restarts the count; dragging
    // doesn't, so the screen keeps up.
    function set(anchor, widgetType, key, value, fallback, delay, typing) {
        if (error !== "")
            return;
        const id = patchId(anchor, key);
        pending = pending.filter(patch => patch.id !== id)
            .concat([{ id: id, anchor: anchor, widgetType: widgetType, key: key, value: value, fallback: fallback }]);
        refresh();
        if (delay === 0) {
            flush();
        } else if (typing || !save.running || delay < save.interval) {
            save.interval = delay;
            save.restart();
        }
    }

    // Gives up on a change not yet written (the text became invalid).
    function cancel(anchor, key) {
        const id = patchId(anchor, key);
        if (pending.some(patch => patch.id === id)) {
            pending = pending.filter(patch => patch.id !== id);
            refresh();
        }
    }

    function flush() {
        save.stop();
        if (pending.length === 0)
            return;
        sync();
        const patches = pending;
        pending = [];
        if (error !== "") {
            saveError = "The last change wasn't saved.";
            refresh();
            return;
        }
        const next = JSON.parse(JSON.stringify(fileData));
        let differs = false;
        for (const patch of patches)
            differs = apply(next, patch) || differs;
        if (differs)
            write(JSON.stringify(next, null, 2) + "\n", next);
        else
            refresh();
    }

    function write(text, parsed) {
        writeFailed = false;
        file.setText(text); // blocks: the failure is known by the next line
        if (writeFailed) {
            saveError = "Couldn't write the file. Check its permissions and the folder's.";
        } else {
            saveError = "";
            goodText = text;
            fileData = parsed;
        }
        refresh();
    }

    function undo() {
        save.stop();
        pending = [];
        // An outside edit not seen yet becomes the reference.
        sync();
        if (error === "" && goodText !== original)
            write(original, JSON.parse(original));
        else
            refresh();
    }
}
