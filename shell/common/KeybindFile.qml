import QtQuick
import Quickshell
import Quickshell.Io
import "Keybinds.js" as Keybinds

// The keybind files: vtnc's (config/keybinds.json), the user's keybinds.json and
// the keybinds.lua generated from both. Reads and writes them, and nothing else:
// telling Hyprland to reread is for whoever uses this (see "generated"). The
// settings window (KeybindStore) and the API use it.
Scope {
    id: root

    required property string directory // the folder of vtnc.json
    property bool watching: false // follows outside edits of keybinds.json

    readonly property string path: directory + "/keybinds.json"
    // Hyprland reads next to the vtnc folder, in the same XDG_CONFIG_HOME.
    readonly property string hyprDirectory: directory.substring(0, directory.lastIndexOf("/")) + "/hypr/vtnc"

    property var project: [] // vtnc's keybinds
    property var data: ({ binds: [] }) // the last good version of the user's file, in the current format
    readonly property var managed: Keybinds.merge(project, data) // what goes into keybinds.lua
    property string error: "" // broken file: nothing is written
    property string saveError: ""
    property string applyError: ""
    property bool installed: false // the Hyprland integration exists
    property bool applied: false // the keybinds.lua on disk is this list's
    property bool outdated: false // the installed hyprland.lua doesn't let custom win
    property string luaCopy: "" // name of the copy of a keybinds.lua that wasn't generated
    property string oldCopy: "" // name of the copy of a keybinds.json in the old format

    property string goodText: "" // the last good content
    // Around taking an edit made outside: ids are positions, so what is under one may change.
    signal replacing
    signal replaced
    signal generated // a new keybinds.lua was written
    property bool writeFailed: false
    property int readError: -1
    property int luaError: -1
    property int copyError: -1
    property bool copied: false // the last "keep" made a new file

    FileView {
        id: file
        path: root.path
        blockAllReads: true
        blockWrites: true
        atomicWrites: true
        printErrors: false
        watchChanges: root.watching
        onFileChanged: changed.start()
        onLoadFailed: failure => root.readError = failure
        onSaveFailed: root.writeFailed = true
    }

    FileView {
        path: root.directory
        preload: false
        printErrors: false
        watchChanges: root.watching
        onFileChanged: changed.start()
    }

    FileView {
        id: initial
        path: Quickshell.shellPath("../../config/keybinds.json")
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

    // Only reads.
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
            // Came from outside.
            goodText = text;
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

    // Call "sync" first: what is written replaces the whole file.
    function write(text, parsed) {
        if (!keepOld())
            return false;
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

    // Before the first write that converts the old format, keeps the old file.
    function keepOld() {
        if (JSON.parse(goodText).version >= 2)
            return true;
        const name = keep(directory, "keybinds.json.old-format", ".", goodText);
        if (name === "") {
            saveError = "Couldn't keep a copy of keybinds.json, which is in an old format, so it wasn't changed.";
            return false;
        }
        oldCopy = name;
        return true;
    }

    // Puts "text" in a file of "folder" named "name", or "name" with a number if
    // that one holds something else: a copy is never overwritten. Returns the
    // name, or ""; "copied" says whether it is new.
    function keep(folder, name, separator, text) {
        copied = false;
        for (let number = 1; number < 100; number++) {
            const candidate = name + (number > 1 ? separator + number : "");
            copyError = -1;
            copy.path = folder + "/" + candidate;
            copy.reload();
            const there = copy.text();
            if (copyError !== FileViewError.FileNotFound) {
                if (copyError === -1 && there === text)
                    return candidate; // already kept
                continue;
            }
            writeFailed = false;
            copy.setText(text);
            copied = !writeFailed;
            return copied ? candidate : "";
        }
        return "";
    }

    // Generates keybinds.lua. Without the integration, creates nothing.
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
        generated();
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
        const name = keep(hyprDirectory, "keybinds.lua.bak", "", text);
        if (name === "") {
            applyError = "Couldn't keep a copy of the current keybinds.lua, so it wasn't replaced.";
            return false;
        }
        // One already kept isn't announced again.
        if (copied)
            luaCopy = name;
        return true;
    }
}
