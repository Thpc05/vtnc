import QtQuick
import Quickshell
import Quickshell.Io

// Reads the description and reads it again when the file changes. Only hands over
// what came out different; a broken file keeps the last good version.
Scope {
    id: root

    readonly property string directory: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/vtnc"
    readonly property string path: directory + "/vtnc.json"

    // islands: one entry per valid island, { name, options };
    // groups: the groups of the description, by name.
    property var config: ({ islands: [], groups: ({}) })

    property string applied: "" // the good version in use, to compare
    property var lastText: null
    property var warned: [] // warnings of the last good version
    property string failure: "" // error of the previous read

    FileView {
        id: file
        path: root.path
        blockLoading: true
        printErrors: false
        watchChanges: true
        onFileChanged: delay.start()
        onLoaded: root.read(text())
        onLoadFailed: root.read("")
    }

    // The file's FileView stops seeing a link replaced by a file, or the folder
    // deleted and recreated. Watching the folder covers these cases.
    // "preload: false": it only watches, there is nothing to read.
    FileView {
        path: root.directory
        preload: false
        printErrors: false
        watchChanges: true
        onFileChanged: delay.start()
    }

    // Merges the notices of one save. "start", not "restart": nonstop saves don't
    // put off the read, and one that comes later schedules another.
    Timer {
        id: delay
        interval: 100
        onTriggered: file.reload() // also sets up the file watch again
    }

    Component.onCompleted: root.read(file.text())

    function isObject(value) {
        return typeof value === "object" && value !== null && !Array.isArray(value);
    }

    function read(text) {
        if (text === lastText)
            return;
        lastText = text;
        const warnings = [];
        const result = parse(text, warnings);
        // A file that won't do: warns about the error without forgetting what was
        // already warned about the last good version, which stays in effect.
        const known = result ? warned : [failure];
        for (const warning of warnings) {
            if (!known.includes(warning))
                console.warn("vtnc: " + warning);
        }
        failure = result ? "" : warnings[0];
        if (result)
            warned = warnings;
        const next = result ? JSON.stringify(result) : applied;
        if (next !== applied) {
            applied = next;
            config = result;
        }
    }

    // Returns { islands, groups }, or null if the file won't do.
    function parse(text, warnings) {
        if (!text) {
            warnings.push("description missing or empty: " + path);
            return null;
        }
        let data;
        try {
            // Keys in order: this way the order in the file doesn't count as a change.
            data = JSON.parse(text, (key, value) => isObject(value)
                ? Object.keys(value).sort().reduce((sorted, name) => {
                    sorted[name] = value[name];
                    return sorted;
                }, {})
                : value);
        } catch (error) {
            warnings.push("invalid JSON in " + path + ": " + error.message);
            return null;
        }
        if (!isObject(data) || !isObject(data.islands) || !isObject(data.groups)) {
            warnings.push("the description needs the \"islands\" and \"groups\" objects: " + path);
            return null;
        }
        const islands = [];
        for (const name in data.islands) {
            const options = data.islands[name];
            if (!isObject(options)) {
                warnings.push("island \"" + name + "\" ignored: not an object.");
                continue;
            }
            const groupName = options.defaultGroup;
            const group = Object.prototype.hasOwnProperty.call(data.groups, groupName) ? data.groups[groupName] : null;
            if (!isObject(group) || !Array.isArray(group.widgets)) {
                warnings.push("island \"" + name + "\" ignored: group \"" + groupName + "\" doesn't exist or has no \"widgets\" list.");
                continue;
            }
            islands.push({ name: name, options: options });
        }
        if (Object.prototype.hasOwnProperty.call(data.groups, "settings"))
            warnings.push("group \"settings\": the name is reserved for the settings window; commands don't open this group.");
        for (const name in data.groups) {
            const onClose = data.groups[name]?.onClose;
            if (onClose !== undefined && onClose !== "default" && onClose !== "previous")
                warnings.push("group \"" + name + "\": \"onClose\" must be \"default\" or \"previous\", using \"default\".");
            const autoOpen = data.groups[name]?.autoOpen;
            if (autoOpen !== undefined && typeof autoOpen !== "boolean")
                warnings.push("group \"" + name + "\": \"autoOpen\" must be true or false, using false.");
            if (autoOpen === true && islands.some(island => island.options.defaultGroup === name))
                warnings.push("group \"" + name + "\": the default group can't be \"autoOpen\"; ignored.");
        }
        return { islands: islands, groups: data.groups };
    }
}
