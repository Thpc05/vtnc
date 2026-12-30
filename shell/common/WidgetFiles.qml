import QtQuick
import Quickshell
import Quickshell.Io

// The names of the pieces and where their files are. A name is the tree of what
// the piece needs: "vtnc.launcher.mini" needs "vtnc.launcher", which needs the
// base, "vtnc". A name without its last part is the parent's.
Scope {
    id: root

    required property string baseDirectory // vtnc's widgets
    required property string userDirectory // the user's widgets
    readonly property string base: "vtnc"
    readonly property string fileName: "Widget.qml"
    property bool missing: false

    // Only reading tells whether a file exists.
    FileView {
        id: probe
        blockAllReads: true
        printErrors: false
        onLoadFailed: failure => root.missing = failure === FileViewError.FileNotFound
    }

    // The name becomes a folder name.
    function isName(name) {
        return typeof name === "string" && /^[a-z][a-z0-9]*(\.[a-z0-9]+)+$/.test(name);
    }

    // The nearest first, without the base.
    function parents(name) {
        const parts = name.split(".");
        const list = [];
        for (let size = parts.length - 1; size > 1; size--)
            list.push(parts.slice(0, size).join("."));
        return list;
    }

    function exists(path) {
        missing = false;
        probe.path = path;
        probe.reload();
        probe.text();
        return !missing;
    }

    // Where a piece is: { name, folder }, or null. vtnc's names are taken: one of
    // the user's with the same name is never used.
    function installed(name) {
        for (const directory of [baseDirectory, userDirectory]) {
            const folder = directory + "/" + name;
            if (exists(folder + "/" + fileName))
                return { name: name, folder: folder, own: directory === userDirectory };
        }
        return null;
    }

    // What may show for a name: "candidates", the piece and its parents, the
    // nearest first, each with all of its own parents installed; and "problems",
    // what the log should say.
    function resolve(name) {
        const candidates = [];
        const problems = [];
        const result = { candidates: candidates, problems: problems };
        if (!isName(name)) {
            if (name === base)
                problems.push("widget \"" + name + "\" is the base itself, not a widget.");
            else if (/^[a-z][a-z0-9]*$/.test(name))
                problems.push("widget \"" + name + "\": the name is missing the base; write \"" + base + "." + name + "\".");
            else
                problems.push("widget \"" + name + "\" isn't a valid name: two or more parts of lowercase letters and digits, separated by dots, such as \"" + base + ".clock\".");
            return result;
        }
        const own = name.split(".")[0];
        if (own !== base) {
            problems.push("widget \"" + name + "\" is from another base (\"" + own + "\"); this one only loads \"" + base + ".\" widgets.");
            return result;
        }
        for (const piece of [name].concat(parents(name))) {
            const found = installed(piece);
            if (found && !found.own && exists(userDirectory + "/" + piece + "/" + fileName))
                problems.push(userDirectory + "/" + piece + " has the name of one of vtnc's widgets, so it is ignored: give your copy another name, such as \"" + piece + "2\".");
            const absent = parents(piece).filter(parent => !installed(parent)).reverse();
            if (found && absent.length === 0)
                candidates.push(found);
            else if (piece === name && found)
                problems.push("widget \"" + name + "\" needs \"" + absent.join("\" and \"") + "\", which " + (absent.length > 1 ? "aren't" : "isn't") + " installed.");
            else if (piece === name)
                problems.push("widget \"" + name + "\" isn't installed.");
        }
        return result;
    }

    // A path as a URL: "#" and "?" would cut it.
    function url(path) {
        return "file://" + encodeURI(path).replace(/#/g, "%23").replace(/\?/g, "%3F");
    }
}
