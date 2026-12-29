import QtQuick
import Quickshell
import Quickshell.Io
import "Keybinds.js" as Keybinds

// The keybinds as the window sees them: the user's list (keybinds.json, or the
// initial one while it doesn't exist), the keybinds.lua generated from it and what
// Hyprland has bound. Fields it doesn't know stay as they are.
Scope {
    id: root

    required property string directory // the folder of vtnc.json

    readonly property string path: directory + "/keybinds.json"
    // Hyprland reads next to the vtnc folder, in the same XDG_CONFIG_HOME.
    readonly property string hyprDirectory: directory.substring(0, directory.lastIndexOf("/")) + "/hypr/vtnc"

    property var list: [] // the last good version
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
    property var fileData: null // goodText already parsed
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
                let parsed = null;
                try {
                    parsed = JSON.parse(text);
                } catch (failure) {}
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

    Component.onCompleted: {
        sync();
        refreshBinds();
    }

    function refreshBinds() {
        query.running = true;
    }

    function sync() {
        readError = -1;
        file.reload();
        let text = file.text();
        if (readError === FileViewError.FileNotFound) {
            initial.reload();
            text = initial.text();
        }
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
        if (error !== "")
            saveError = "";
        error = "";
        if (text !== goodText) {
            // Came from outside: becomes the reference for "undo".
            goodText = text;
            original = text;
            fileData = parsed;
            list = parsed.binds;
            saveError = "";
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
        applied = installed && error === "" && lua.text() === Keybinds.generate(list);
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
        fileData = parsed;
        list = parsed.binds;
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
        lua.setText(Keybinds.generate(list));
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

    // Replaces keybind "index" with "entry" (null removes). "seen" is the keybind
    // the person saw: if the file changed and it is no longer that one, nothing is done.
    function change(index, seen, entry) {
        sync();
        if (error !== "")
            return false;
        if (JSON.stringify(list[index]) !== seen) {
            saveError = "The change was dropped: the keybind list changed in the file.";
            return false;
        }
        const next = JSON.parse(JSON.stringify(fileData));
        if (entry === null)
            next.binds.splice(index, 1);
        else
            next.binds[index] = entry;
        return write(JSON.stringify(next, null, 2) + "\n", next);
    }

    // A new keybind, still without a key. Returns the position, or -1.
    function add() {
        sync();
        if (error !== "")
            return -1;
        const next = JSON.parse(JSON.stringify(fileData));
        next.binds.push({ mods: [], key: "", action: { type: "app" } });
        return write(JSON.stringify(next, null, 2) + "\n", next) ? next.binds.length - 1 : -1;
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

    // The other keybinds in the list on the same key as "entry".
    function repeated(entry, index) {
        const mine = Keybinds.combo(entry);
        return mine ? list.filter((other, i) => {
            const theirs = Keybinds.combo(other);
            return i !== index && theirs !== null && Keybinds.same(mine, theirs);
        }) : [];
    }

    // What is wrong with keybind "index", in sentences.
    function problems(index) {
        const entry = list[index];
        const found = Keybinds.combo(entry);
        const out = [];
        if (!found)
            out.push(entry?.key ? "The key of this keybind is invalid: choose another one." : "No key chosen yet.");
        if (!Keybinds.run(entry?.action))
            out.push("The action is incomplete.");
        if (!found || out.length > 0)
            return out;
        for (const other of repeated(entry, index))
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
