import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "common"
import "common/Keybinds.js" as Keybinds

// The keybinds as the window sees them: the files (KeybindFile), what Hyprland
// has bound, the new keybind not yet saved and what "Undo all" goes back to. The
// window never writes them: each change (a ready-made set too) goes, one at a time,
// to "vtnc add", "set", "reset" or "remove", and the page shows what the file then has.
KeybindFile {
    id: root

    watching: true

    // Plus the ones of the Hyprland config, which only show.
    readonly property var entries: managed.concat(Keybinds.external(binds, data.notes ?? []))
    readonly property var groups: Keybinds.GROUPS.map(group => Object.assign({
        entries: entries.filter(entry => Keybinds.group(entry) === group.id)
    }, group))
    property var binds: null // from "hyprctl binds -j"; null if it couldn't be read

    // The new keybind, with id "draft": only here until it has a key and an action.
    property var draft: null
    // Changes not sent yet, and the one whose command is running. A change is
    // { id, seen, changes } (the fields of Keybinds.edit, or "terminal"; null
    // removes), { bind } (the new keybind), { set, remove } (a ready-made set),
    // { restore } ("Undo all") or { apply }.
    property var queue: []
    property var current: null

    // All three stay until the next change.
    property string failure: "" // why a change wasn't made
    property string warning: "" // what else the commands said
    property string discarded: "" // the new keybind that was given up

    readonly property var unfinished: queue.concat(current ?? [])
    readonly property bool busy: unfinished.length > 0
    // While keybinds are added, removed or put back, the positions that name them
    // change: the page takes no clicks or keys.
    readonly property bool locked: unfinished.some(item => item.bind || item.set || item.restore || item.changes === null)
    readonly property bool canUndo: error === "" && original !== ""
        && (goodText !== original || unfinished.some(item => !item.restore && !item.apply))

    property string original: "" // where "undo" goes back to
    property string bindsText: "" // what "binds" came from
    property bool outside: false // the edit being taken isn't from one of our commands

    signal outsideBefore // an edit made outside is about to be taken
    signal outsideAfter
    signal followed(string from, string to) // our command changed keybind "from", now "to"
    signal added(string id) // the new keybind was saved
    signal refused // a change wasn't made: the controls go back to the file

    onReplacing: next => {
        outside = !(current && !current.landed && Keybinds.ownChange(data, next, current));
        if (!outside) {
            current.landed = true;
            return;
        }
        if (current)
            current.stale = true;
        failure = "";
        warning = "";
        outsideBefore();
    }
    onReplaced: {
        // Until Hyprland rereads, what it has bound is of the list before.
        if (original !== "")
            reloaded.restart();
        // An edit made outside becomes the reference for "undo".
        if (outside) {
            original = goodText;
            outsideAfter();
        }
    }

    Command {
        id: command
        onDone: (code, message) => root.finished(code, message)
    }

    Process {
        id: query
        command: ["timeout", "2", "hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                // The same list again doesn't rebuild the page.
                if (text === root.bindsText && root.binds !== null)
                    return;
                let parsed = null;
                try {
                    parsed = JSON.parse(text);
                } catch (failure) {}
                root.bindsText = text;
                root.binds = Array.isArray(parsed) ? parsed : null;
            }
        }
        // A change may be waiting for the list.
        onExited: Qt.callLater(root.send)
    }

    // The command reloads Hyprland; asks again a little later.
    Timer {
        id: reloaded
        interval: 700
        onTriggered: root.refreshBinds()
    }

    // A reload from outside changes the list too.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded")
                reloaded.restart();
        }
    }

    Component.onCompleted: {
        sync();
        refreshBinds();
    }

    function refreshBinds() {
        query.running = true;
    }

    function entry(id) {
        return id === "draft" ? draft : entries.find(found => found.id === id) ?? null;
    }

    // A change left undone because the keybind it was for is no longer there.
    function drop() {
        failure = "The change was dropped: the keybind list changed in the meantime.";
    }

    // Whatever the person does next clears what was said about the last change.
    function clear() {
        failure = "";
        warning = "";
        discarded = "";
    }

    // Changes keybind "id" (null removes). "seen" is the keybind the person saw: if
    // it is no longer that one when its turn comes, nothing is done. false if the
    // file has a problem.
    function change(id, seen, changes) {
        clear();
        sync();
        if (error !== "")
            return false;
        if (id !== "draft")
            enqueue({ id: id, seen: seen, changes: changes });
        else if (draft !== null)
            updateDraft(Object.assign({}, draft, changes));
        return true;
    }

    // The "Apply now" button.
    function applyNow() {
        clear();
        enqueue({ apply: true });
    }

    // Adds or removes a ready-made set.
    function changeSet(set, remove) {
        clear();
        sync();
        if (error === "")
            enqueue({ set: set, remove: remove });
    }

    function undo() {
        clear();
        draft = null;
        queue = [];
        enqueue({ restore: true });
    }

    // A new keybind, still without a key. Returns its id, or "".
    function add(type) {
        clear();
        sync();
        if (error !== "")
            return "";
        draft = { id: "draft", level: "free", mods: [], key: "", action: { type: type } };
        return "draft";
    }

    // With a key and an action, it goes to "vtnc add", in place of one not sent yet.
    function updateDraft(next) {
        for (const field of ["description", "repeating", "locked"]) {
            if (!next[field])
                delete next[field];
        }
        next.touched = true;
        const old = draft;
        draft = next;
        queue = queue.filter(item => item.bind !== old);
        if (!current?.bind && Keybinds.combo(next) && Keybinds.run(next.action))
            enqueue({ bind: next });
    }

    // The page of the new keybind was left, or the window is closing: unless it
    // is being saved, it is given up.
    function leave() {
        if (draft === null)
            return;
        if (draft.touched && !unfinished.some(item => item.bind))
            discarded = Keybinds.combo(draft) && Keybinds.run(draft.action) ? "The new keybind was discarded: it couldn't be saved."
                : "The new keybind was discarded: it needs a key and an action.";
        draft = null;
    }

    function enqueue(item) {
        queue = queue.concat([item]);
        // Not from here: "send" reads the file, which can change the page.
        Qt.callLater(root.send);
    }

    // The words of the command of "item", null if there is nothing to do or "wait".
    function words(item) {
        // Changes nothing in the list, and applies it.
        if (item.apply)
            return ["reset", "keybind/settings", "key"];
        if (item.restore) {
            item.text = original;
            if (original === goodText && (applied || !installed))
                return null;
            // Linux takes at most 128 KB in one argument.
            if (encodeURI(original).replace(/%../g, ".").length >= 131072) {
                failure = "The keybind list is too big (over 128 KB) to be put back by a command: nothing was changed.";
                return null;
            }
            return ["set", "--restore", "keybind", original];
        }
        if (item.set) {
            // What "ownChange" needs to know the command's edit.
            item.project = project;
            item.header = keysyms();
            return [item.remove ? "remove" : "add", "ready-keybinds/" + item.set.name];
        }
        if (item.bind)
            return ["add", "keybind/" + Keybinds.keyText(item.bind)].concat(Keybinds.actionWords(item.bind.action));
        const now = entry(item.id);
        if (!now || JSON.stringify(now) !== item.seen) {
            drop();
            return null;
        }
        const name = Keybinds.nameOf(now, entries, keysyms());
        // Of the Hyprland config, one named only by its position: the list must be
        // the current one, so Hyprland is asked again right before.
        if (item.id.indexOf("config:") === 0 && !item.fresh && /\/\d+$/.test(name)) {
            item.fresh = true;
            refreshBinds();
        }
        if (item.fresh && query.running)
            return "wait";
        const changes = item.changes;
        if (changes === null)
            return ["remove", name];
        if (changes.key !== undefined)
            return ["set", name, "key", Keybinds.keyText(changes)];
        // The command finds the rest of an app by itself, and keeps its terminal.
        if (changes.action !== undefined)
            return ["set", name, "action"].concat(Keybinds.actionWords(changes.action));
        const field = Object.keys(changes)[0];
        return ["set", name, field === "repeating" ? "repeat" : field, String(changes[field])];
    }

    // Starts the command of the next change, if none is running.
    function send() {
        while (current === null && queue.length > 0) {
            sync(); // may bring an outside edit
            if (error !== "") {
                failure = "The last change wasn't saved.";
                queue = [];
                break;
            }
            const item = queue[0];
            const args = words(item);
            if (args === "wait")
                break;
            if (args === null) {
                queue = queue.slice(1);
                continue;
            }
            current = item; // before "queue": "busy" never drops in between
            queue = queue.slice(1);
            command.run(args);
        }
    }

    function finished(code, message) {
        const item = current;
        sync(); // before letting go of the change: tells it from an outside one
        if (code !== 0 && !item.bind)
            refused();
        if (code !== 0)
            failure = joined(failure, message || "The last change wasn't saved.");
        else if (message !== "")
            warning = joined(warning, message);
        if (item.bind) {
            finishAdd(item, code, message);
        } else if (item.id !== undefined && item.changes !== null && !item.stale && entry(item.id)) {
            // What waits for this keybind was seen before our own change: that is
            // fine. Not after a removal: another one has its position.
            for (const waiting of queue.filter(found => found.id === item.id))
                waiting.seen = JSON.stringify(entry(item.id));
            followed(item.id, item.id);
        }
        reloaded.restart();
        // A process can't be started again from its own "exited": next cycle.
        // "current" stays until then, so "busy" never drops in between.
        Qt.callLater(root.next);
    }

    function next() {
        current = null;
        send();
    }

    function joined(before, text) {
        return before.indexOf(text) >= 0 ? before : before === "" ? text : before + "\n" + text;
    }

    // "add" also fails after saving, so the file says whether it did.
    function finishAdd(item, code, message) {
        const bind = item.bind;
        // Unknown: an outside edit came in between, the file broke, or there was
        // no answer and it may still be written. Given up, so it isn't added twice.
        if (item.stale || (!item.landed && (code === 0 ? error !== "" : message.indexOf("no answer:") === 0))) {
            failure = joined(failure, "It isn't certain that the new keybind was saved: check the list. "
                + "Its description and options may not have been saved.");
            draft = null;
            return;
        }
        if (code !== 0 && !item.landed) {
            // Refused: it stays on screen, unless its page was left.
            if (draft === null)
                discarded = "The new keybind was discarded: it couldn't be saved.";
            return;
        }
        let id = "free:" + (data.binds.length - 1);
        if (!item.landed) {
            // "add" doesn't create one equal to another.
            const same = found => Keybinds.keyText(found).toLowerCase() === Keybinds.keyText(bind).toLowerCase()
                && JSON.stringify(Keybinds.run(found.action)) === JSON.stringify(Keybinds.run(bind.action));
            id = managed.find(found => Keybinds.combo(found) && same(found))?.id ?? "";
            warning = joined(warning, "This keybind already exists: nothing was added.");
        }
        const saved = entry(id);
        if (!saved)
            return;
        if (item.landed)
            queue = changesAfterAdd(bind, saved).map(changes => ({ id: id, seen: JSON.stringify(saved), changes: changes }))
                .concat(queue);
        if (draft !== null) {
            followed("draft", id); // what is being typed goes to it
            added(id);
            draft = null;
        }
    }

    // What the new keybind has that "vtnc add" doesn't take, in the order it was chosen.
    function changesAfterAdd(bind, saved) {
        const out = [];
        for (const field in bind) {
            if (field === "action" && bind.action.terminal && bind.action.terminal !== saved.action.terminal)
                out.push({ terminal: bind.action.terminal });
            else if (field === "description" || field === "locked" || (field === "repeating" && !Keybinds.LONE.test(saved.key)))
                out.push({ [field]: bind[field] });
        }
        return out;
    }

    // Binds from others (not vtnc) that fire on the same key; "bind" is
    // { mask, key }.
    function others(bind) {
        return matching(bind).filter(found => !String(found.description).startsWith("vtnc: "));
    }

    function matching(bind) {
        return (binds ?? []).filter(found => found && !found.submap && Keybinds.same(bind, {
            mask: found.modmask,
            key: found.keycode > 0 ? "code:" + found.keycode : String(found.key)
        }));
    }

    // The "needed" keybind that doesn't let "id" use the key of "next", or null.
    function reserved(next, id) {
        const found = Keybinds.combo(next);
        return found ? Keybinds.owner(managed, found, id) : null;
    }

    // The other keybinds that fire on the same key as "next".
    function repeated(next, id) {
        const mine = Keybinds.combo(next);
        return mine ? managed.filter(other => {
            const theirs = Keybinds.combo(other);
            // One left out of keybinds.lua for using a "needed" key doesn't fire.
            return other.id !== id && theirs !== null && Keybinds.same(mine, theirs)
                && !(other.level === "free" && reserved(other, other.id));
        }) : [];
    }

    // What is wrong with a keybind, in sentences.
    function problems(entry) {
        if (!entry || entry.level === "config" || entry.id === "draft")
            return [];
        const found = Keybinds.combo(entry);
        const out = [];
        if (!found)
            out.push(entry.key ? "The key of this keybind is invalid: choose another one." : "No key chosen yet.");
        if (!Keybinds.run(entry.action))
            out.push("The action is incomplete.");
        if (out.length > 0)
            return out;
        const needed = entry.level === "free" ? reserved(entry, entry.id) : null;
        if (needed)
            return ["This key is reserved for \"" + Keybinds.describe(needed.action) + "\": this keybind doesn't work until you choose another."];
        if (entry.ignored)
            out.push("The key written for it in keybinds.json is " + entry.ignored + ": the default key is used.");
        for (const other of repeated(entry, entry.id))
            out.push("Repeated key: also used by \"" + Keybinds.describe(other.action) + "\".");
        // Only after applying can we know what Hyprland did with it.
        if (applied && !busy && binds !== null && !reloaded.running && !query.running
                && !matching(found).some(bind => String(bind.description).startsWith("vtnc: "))) {
            out.push(others(found).length > 0 ? "Replaced by custom: a keybind of yours on this key works instead of this one."
                    + (entry.action.type === "hyprland" ? " Or this Hyprland doesn't have the action." : "")
                : "Hyprland doesn't have this keybind bound: it may not accept the key"
                    + (entry.action.type === "hyprland" ? " or the action" : "") + " or may not have reread the file yet.");
        }
        return out;
    }
}
