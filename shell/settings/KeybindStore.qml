import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "Keybinds.js" as Keybinds

// The keybinds as the window sees them: vtnc's (config/keybinds.json), what the
// user changed or added (keybinds.json), the keybinds.lua generated from both and
// what Hyprland has bound. Fields it doesn't know stay as they are.
Scope {
    id: root

    required property string directory // the folder of vtnc.json

    readonly property string path: directory + "/keybinds.json"
    // Hyprland reads next to the vtnc folder, in the same XDG_CONFIG_HOME.
    readonly property string hyprDirectory: directory.substring(0, directory.lastIndexOf("/")) + "/hypr/vtnc"

    property var project: [] // vtnc's keybinds
    property var data: ({ binds: [] }) // the last good version of the user's file, in the current format
    readonly property var managed: Keybinds.merge(project, data) // what goes into keybinds.lua
    // Plus the ones of the Hyprland config, which only show.
    readonly property var entries: managed.concat(Keybinds.external(binds, data.notes ?? []))
    readonly property var groups: Keybinds.GROUPS.map(group => Object.assign({
        entries: entries.filter(entry => Keybinds.group(entry) === group.id)
    }, group))
    property string error: "" // broken file: nothing is written
    property string saveError: ""
    property string applyError: ""
    property bool installed: false // the Hyprland integration exists
    property var binds: null // from "hyprctl binds -j"; null if it couldn't be read
    property bool applied: false // the keybinds.lua on disk is this list's
    property bool outdated: false // the installed hyprland.lua doesn't let custom win
    property string copyNotice: "" // where the keybinds.lua that wasn't generated went
    readonly property bool canUndo: error === "" && original !== "" && goodText !== original

    property string original: "" // where "undo" goes back to
    property string goodText: "" // the last good content
    property string bindsText: "" // what "binds" came from
    // Around taking an edit made outside: ids are positions, so what is under one may change.
    signal replacing
    signal replaced
    property bool writeFailed: false
    property int readError: -1
    property int luaError: -1
    property int copyError: -1

    FileView {
        id: file
        path: root.path
        blockAllReads: true
        blockWrites: true
        atomicWrites: true
        printErrors: false
        watchChanges: true
        onFileChanged: changed.start()
        onLoadFailed: failure => root.readError = failure
        onSaveFailed: root.writeFailed = true
    }

    FileView {
        path: root.directory
        preload: false
        printErrors: false
        watchChanges: true
        onFileChanged: changed.start()
    }

    FileView {
        id: initial
        path: Quickshell.shellPath("../config/keybinds.json")
        blockAllReads: true
        printErrors: false
    }

    FileView {
        id: integration
        path: root.hyprDirectory + "/hyprland.lua"
        blockAllReads: true
        printErrors: false
    }

    FileView {
        id: lua
        path: root.hyprDirectory + "/keybinds.lua"
        blockAllReads: true
        blockWrites: true
        atomicWrites: true
        printErrors: false
        onLoadFailed: failure => root.luaError = failure
        onSaveFailed: root.writeFailed = true
    }

    FileView {
        id: copy
        blockAllReads: true
        blockWrites: true
        atomicWrites: true
        printErrors: false
        onLoadFailed: failure => root.copyError = failure
        onSaveFailed: root.writeFailed = true
    }

    Timer {
        id: changed
        interval: 100
        onTriggered: root.sync()
    }

    Process {
        id: query
        command: ["hyprctl", "binds", "-j"]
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
    }

    // The reload runs detached, to finish even if the window closes; asks again a
    // little later.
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

    function sync() {
        initial.reload();
        let own = null;
        try {
            own = JSON.parse(initial.text()).binds;
        } catch (failure) {}
        if (!Array.isArray(own)) {
            error = "vtnc's own keybind list (config/keybinds.json) couldn't be read.";
            check();
            return;
        }
        if (JSON.stringify(own) !== JSON.stringify(project))
            project = own;
        readError = -1;
        file.reload();
        let text = file.text(); // only reading tells whether it exists
        // While it doesn't, the user has nothing of their own.
        if (readError === FileViewError.FileNotFound)
            text = "{\n  \"version\": 2,\n  \"binds\": []\n}\n";
        let parsed = null;
        try {
            parsed = JSON.parse(text);
        } catch (failure) {
            error = text ? "Invalid JSON: " + failure.message : "The file is empty or couldn't be read.";
            check();
            return;
        }
        if (!Keybinds.isObject(parsed) || !Array.isArray(parsed.binds)) {
            error = "The file needs the \"binds\" list.";
            check();
            return;
        }
        if ((parsed.keys !== undefined && !Keybinds.isObject(parsed.keys)) || (parsed.notes !== undefined && !Array.isArray(parsed.notes))) {
            error = "In the file, \"keys\" must be an object and \"notes\" a list.";
            check();
            return;
        }
        if (error !== "")
            saveError = "";
        error = "";
        if (text !== goodText) {
            // Came from outside: becomes the reference for "undo".
            goodText = text;
            original = text;
            saveError = "";
            replacing();
            data = Keybinds.upgrade(parsed, project);
            replaced();
        }
        check();
    }

    function check() {
        integration.reload();
        const entry = integration.text();
        installed = entry !== "";
        // The name the "custom" part reads, outside a comment. The rest of the
        // file may have changed.
        outdated = installed && !/^(?:(?!--).)*\bvtnc_binds\b/m.test(entry);
        luaError = -1;
        lua.reload();
        applied = installed && error === "" && lua.text() === Keybinds.generate(managed);
    }

    function write(text, parsed) {
        writeFailed = false;
        file.setText(text);
        if (writeFailed) {
            saveError = "Couldn't write the file. Check its permissions and the folder's.";
            return false;
        }
        saveError = "";
        goodText = text;
        data = Keybinds.upgrade(parsed, project);
        apply();
        return true;
    }

    // Generates keybinds.lua and tells Hyprland to read it. Without the integration, creates nothing.
    function apply() {
        applyError = "";
        check();
        if (!installed || applied || error !== "")
            return;
        if (!keepCopy())
            return;
        writeFailed = false;
        lua.setText(Keybinds.generate(managed));
        if (writeFailed) {
            applyError = "The list was saved, but Hyprland's keybinds.lua couldn't be written.";
            return;
        }
        check();
        Quickshell.execDetached(["hyprctl", "reload", "config-only"]);
        reloaded.restart();
    }

    // Before replacing a keybinds.lua that wasn't generated (or can't be read),
    // keeps a copy next to it. Returns whether it can write.
    function keepCopy() {
        const text = lua.text();
        // "ARQUIVO GERADO": marker of the files generated by earlier versions.
        if (luaError === FileViewError.FileNotFound || text.includes("GENERATED FILE") || text.includes("ARQUIVO GERADO"))
            return true;
        if (luaError !== -1) {
            applyError = "Hyprland's keybinds.lua couldn't be read, so it wasn't replaced.";
            return false;
        }
        for (let number = 1; number < 100; number++) {
            const name = "keybinds.lua.bak" + (number > 1 ? number : "");
            copyError = -1;
            copy.path = hyprDirectory + "/" + name;
            copy.reload();
            const there = copy.text();
            if (copyError !== FileViewError.FileNotFound) {
                if (copyError === -1 && there === text)
                    return true; // already kept
                continue; // never overwrites a copy
            }
            writeFailed = false;
            copy.setText(text);
            if (writeFailed)
                break;
            copyNotice = "The keybinds.lua that was there hadn't been generated by this window: a copy was kept next to it, as " + name + ".";
            return true;
        }
        applyError = "Couldn't keep a copy of the current keybinds.lua, so it wasn't replaced.";
        return false;
    }

    // The "Apply now" button.
    function applyNow() {
        sync();
        apply();
    }

    function label(entry) {
        return Keybinds.label(entry);
    }

    function entry(id) {
        return entries.find(found => found.id === id) ?? null;
    }

    // A change left undone because the keybind it was for is no longer there.
    function drop() {
        saveError = "The change was dropped: the keybind list changed in the meantime.";
    }

    function save(next) {
        return write(JSON.stringify(next, null, 2) + "\n", next);
    }

    // Changes keybind "id" (null removes), as far as its level allows. "seen" is the
    // keybind the person saw: if the file changed and it is no longer that one,
    // nothing is done.
    function change(id, seen, changes) {
        sync();
        if (error !== "")
            return false;
        const current = entry(id);
        if (!current || JSON.stringify(current) !== seen) {
            drop();
            return false;
        }
        const next = Keybinds.edit(data, project, current, changes);
        if (!next) {
            saveError = "This keybind can't be changed that way.";
            return false;
        }
        return save(next);
    }

    // A new keybind, still without a key. Returns its id, or "".
    function add(type) {
        sync();
        if (error !== "")
            return "";
        const next = JSON.parse(JSON.stringify(data));
        next.binds.push({ mods: [], key: "", action: { type: type } });
        return save(next) ? "free:" + (next.binds.length - 1) : "";
    }

    function undo() {
        sync();
        if (error === "" && goodText !== original)
            write(original, JSON.parse(original));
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
        if (!entry || entry.level === "config")
            return [];
        const found = Keybinds.combo(entry);
        const out = [];
        if (!found)
            out.push(entry.key ? "The key of this keybind is invalid: choose another one." : "No key chosen yet.");
        if (!Keybinds.run(entry.action))
            out.push("The action is incomplete.");
        if (!found || out.length > 0)
            return out;
        const needed = entry.level === "free" ? reserved(entry, entry.id) : null;
        if (needed)
            return ["This key is reserved for \"" + Keybinds.describe(needed.action) + "\": this keybind doesn't work until you choose another."];
        if (entry.ignored)
            out.push("The key written for it in keybinds.json is " + entry.ignored + ": the default key is used.");
        for (const other of repeated(entry, entry.id))
            out.push("Repeated key: also used by \"" + Keybinds.describe(other.action) + "\".");
        // Only after applying can we know what Hyprland did with it.
        if (applied && binds !== null && !reloaded.running && !query.running
                && !matching(found).some(bind => String(bind.description).startsWith("vtnc: "))) {
            out.push(others(found).length > 0 ? "Replaced by custom: a keybind of yours on this key works instead of this one."
                : "Hyprland doesn't have this keybind bound: it may not accept the key or may not have reread the file yet.");
        }
        return out;
    }
}
