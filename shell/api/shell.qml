import QtQuick
import Quickshell
import Quickshell.Io
import "common"
import "common/Values.js" as Values

// The vtnc API: answers "vtnc get", "set", "reset", "add" and "remove", one
// request at a time, with no window. The rules are those of the settings window
// (Schema, Store and Values; for keybinds, KeybindCommands). It is run with no
// screen, and only bin/vtnc talks to it: by a Varlink socket or, without
// "varlinkctl", by "quickshell ipc". It quits when unused, unless asked to stay.
ShellRoot {
    id: root

    // "vtnc start" asks it to stay; otherwise it quits after a minute unused.
    property bool kept: Quickshell.env("VTNC_API_KEEP") === "1"
    // VTNC_API_IDLE is for tests: a shorter time, in ms.
    readonly property int idleTime: Number(Quickshell.env("VTNC_API_IDLE")) || 60000 // ms

    // The request being answered; the files are read again for each one.
    property string verb: ""
    property int count: 0 // arguments after the verb
    property string item: ""
    property string key: ""
    property string text: ""
    property string fileName: "" // the vtnc.json, for messages
    property var monitors: [] // the connected ones
    property string note: "" // what to say besides the answer
    property bool restoring: false // "set --restore": putting back what was in the file
    property Store store: null
    property Schema schema: null

    KeybindCommands {
        id: keybinds
    }

    Component {
        id: storeType
        Store {}
    }

    Component {
        id: schemaType
        Schema {}
    }

    function refuse(message) {
        throw { refusal: message };
    }

    function islandNames() {
        return Object.keys(store.data.islands).filter(name => Values.isObject(store.data.islands[name]));
    }

    function widgetsOf(group) {
        const list = store.data.groups[group]?.widgets;
        return Array.isArray(list) ? list : [];
    }

    function typeOf(widget) {
        return typeof widget?.type === "string" ? widget.type : "";
    }

    // Every item, as the commands take it: [{ path, type }]; "type" only in widgets.
    function items() {
        const list = islandNames().map(name => ({ path: "island/" + name, type: "" }));
        for (const group of Object.keys(store.data.groups)) {
            list.push({ path: "group/" + group, type: "" });
            widgetsOf(group).forEach((widget, position) => list.push({
                path: "group/" + group + "/" + position,
                type: typeOf(widget) || "widget without type"
            }));
        }
        return list;
    }

    // What an item is to the Store, with its options: { anchor, type, options }.
    function find() {
        const slash = item.indexOf("/");
        const kind = item.slice(0, Math.max(slash, 0));
        const name = item.slice(slash + 1);
        if (kind === "island" && islandNames().includes(name))
            return { anchor: ["islands", name], type: "", options: [].concat(...schema.core().island.map(page => page.options)) };
        if (kind === "group") {
            const groups = Object.keys(store.data.groups);
            if (groups.includes(name)) {
                if (!Values.isObject(store.data.groups[name]))
                    refuse(item + " isn't an object in the file.");
                return { anchor: ["groups", name], type: "", options: schema.core().group };
            }
            const cut = name.lastIndexOf("/");
            if (cut >= 0 && groups.includes(name.slice(0, cut)))
                return findWidget(name.slice(0, cut), name.slice(cut + 1));
        }
        refuse("there is no item \"" + item + "\". Items: " + items().map(entry => entry.path).join(", "));
    }

    // "which": the position, from 0, or the name of the only one with it.
    function findWidget(group, which) {
        const list = widgetsOf(group);
        const path = "group/" + group;
        let position = /^(0|[1-9][0-9]*)$/.test(which) ? Number(which) : -1;
        if (position < 0 && which !== "") {
            const named = list.map((widget, i) => typeOf(widget) === which ? i : -1).filter(i => i >= 0);
            if (named.length > 1)
                refuse(path + " has " + named.length + " widgets named \"" + which + "\"; use the position: "
                    + named.map(i => path + "/" + i).join(", "));
            position = named.length === 1 ? named[0] : -1;
        }
        if (position < 0 || position >= list.length)
            refuse("there is no widget \"" + which + "\" in " + path + ". " + (list.length === 0 ? "It has no widgets."
                : "Widgets: " + list.map((widget, i) => path + "/" + i + " (" + (typeOf(widget) || "without type") + ")").join(", ")));
        const type = typeOf(list[position]);
        return { anchor: ["groups", group, "widgets", position], type: type, options: schema.widget(type) };
    }

    function findOption(target) {
        if (target.options.length === 0)
            refuse(item + " has no options.");
        const option = target.options.find(entry => entry.key === key);
        if (!option)
            refuse(item + " has no option \"" + key + "\". Options: " + target.options.map(entry => entry.key).join(", "));
        return option;
    }

    // The file's value ("stored") and the one in use, which is the default if the
    // file has none or has something invalid.
    function state(target, option) {
        const stored = store.value(target.anchor, target.type, option.key);
        const invalid = stored !== undefined && !Values.valid(option, stored);
        const unset = stored === undefined || stored === null || (option.type === "color" && stored === "");
        return { stored: stored, invalid: invalid, used: unset || invalid ? option.default : stored };
    }

    // A value in a line of text: quoted if it wouldn't be seen as it is.
    function show(value) {
        const text = Values.format(value);
        return text === "" || text !== text.trim() || /[\x00-\x1f\x7f]/.test(text) ? JSON.stringify(text) : text;
    }

    function before(current) {
        if (!current.invalid)
            return show(current.used);
        // null: what is in the way of the option can't be shown.
        return (current.stored === null ? "" : JSON.stringify(current.stored) + " ") + "(invalid)";
    }

    // What was in the file before, which may be more than can be typed: anything
    // the shell takes. Or undefined.
    function restored(option) {
        let value = text;
        if (option.type === "number") {
            value = text.trim() === "" ? undefined : Number(text);
        } else if (option.type === "command" && text.charAt(0) === "[") {
            try {
                value = JSON.parse(text);
            } catch (error) {
            }
        }
        return Values.valid(option, value) ? value : undefined;
    }

    // The typed value, or undefined if the option doesn't take it. What the window
    // picks from a list is checked here; what it types, by Values. "base" is the
    // value in use, which may already be beyond what can be typed.
    function typed(option, base) {
        if (restoring && ["number", "color", "text", "command"].includes(option.type))
            return restored(option);
        switch (option.type) {
        case "boolean":
            return text === "true" ? true : text === "false" ? false : undefined;
        case "choice":
            return option.choices.find(choice => Values.format(choice.value) === text)?.value;
        case "monitor": // any name: with no screen they aren't known
            return text;
        }
        return Values.parse(option, text, base);
    }

    function accepted(option) {
        switch (option.type) {
        case "boolean":
            return "must be true or false";
        case "choice":
            return "must be one of: " + option.choices.map(choice => Values.format(choice.value)).join(", ");
        case "number": {
            const low = option.typeMin ?? option.min;
            const high = option.typeMax ?? option.max;
            if (low !== undefined && high !== undefined)
                return "must be a number from " + Values.limits(option);
            return "must be a " + (option.integer ? "whole number" : "number")
                + (low !== undefined ? ", at least " + low : high !== undefined ? ", at most " + high : "");
        }
        case "color":
            return "must be a color: #rgb, #rrggbb, #aarrggbb or a name such as red";
        case "command":
            return "must be a program, such as kitty, or a list such as [\"alacritty\",\"-e\"]";
        }
        return "can't be empty";
    }

    // Writes one option; "value" undefined takes it out of the file.
    function change(target, option, value) {
        store.save(target.anchor, target.type, option.key, value, option.default);
        if (store.saveError !== "")
            refuse("couldn't save " + fileName + ". " + [store.saveError, store.error].filter(part => part !== "").join(" "));
        // The file may have changed in the meantime: the item gone, nothing written.
        if (!store.locate(store.data, target.anchor, target.type)
                || JSON.stringify(store.value(target.anchor, target.type, option.key)) !== JSON.stringify(value))
            refuse("\"" + option.key + "\" wasn't saved: " + fileName + " changed at the same time. Try again.");
    }

    function list() {
        const all = items();
        const width = Math.max(0, ...all.map(entry => entry.path.length));
        all.push({ path: "keybind", type: "the keybinds: vtnc get keybind" });
        all.push({ path: "ready-keybinds", type: "ready-made sets of them: vtnc get ready-keybinds" });
        all.push({ path: "base", type: "what draws the desktop: vtnc get base" });
        const wide = Math.max(width, "ready-keybinds".length);
        return all.map(entry => entry.type === "" ? entry.path : entry.path.padEnd(wide) + "  " + entry.type).join("\n");
    }

    function describe(target) {
        if (target.options.length === 0)
            return item + " has no options.";
        const rows = target.options.map(option => {
            const current = state(target, option);
            const mark = current.invalid ? " (default; invalid in the file)" : current.stored === undefined ? " (default)" : "";
            // A widget of the user's may have anything as "help".
            const help = typeof option.help === "string" && option.help !== "" ? option.help : option.name;
            return [option.key, show(current.used) + mark, help.replace(/\s+/g, " ")];
        });
        const widths = [0, 1].map(column => Math.max(...rows.map(row => row[column].length)));
        return rows.map(row => row[0].padEnd(widths[0]) + "  " + row[1].padEnd(widths[1]) + "  " + row[2]).join("\n");
    }

    function run() {
        if (store.error !== "")
            refuse("there is a problem in " + fileName + ", nothing was changed. " + store.error);
        if (count === 0)
            return list();
        const target = find();
        if (count === 1)
            return describe(target);
        const option = findOption(target);
        const current = state(target, option);
        const name = item + " " + key + ": ";

        if (verb === "get") {
            if (current.invalid)
                note = "\"" + key + "\" in " + fileName + " is invalid; showing the default.";
            return Values.format(current.used);
        }
        if (verb === "reset") {
            if (current.stored === undefined)
                return name + "already the default (" + show(option.default) + ")";
            change(target, option, undefined);
            if (!current.invalid && JSON.stringify(current.used) === JSON.stringify(option.default))
                return name + "now follows the default (" + show(option.default) + ")";
            return name + before(current) + " -> " + show(option.default);
        }
        const value = typed(option, current.used);
        // What "get" answers is taken back, even beyond what can be typed.
        if (value === undefined && (current.invalid || text !== Values.format(current.used)))
            refuse("\"" + key + "\" " + accepted(option) + ".");
        if (option.type === "monitor")
            warnMonitor(text);
        // With the type: the text of a list isn't the list. A null or an empty color
        // in the file is replaced even by the default it stands for.
        const written = current.stored === undefined ? option.default : current.stored;
        if (value === undefined || (!current.invalid && JSON.stringify(value) === JSON.stringify(written)))
            return name + "already " + show(current.used);
        change(target, option, value);
        return name + before(current) + " -> " + show(value);
    }

    // Any name is taken, as a screen may be off; one not connected is pointed out.
    function warnMonitor(monitor) {
        if (monitor !== "" && monitors.length > 0 && !monitors.includes(monitor))
            note = "\"" + monitor + "\" isn't a connected monitor. Connected: " + monitors.join(", ") + ".";
    }

    FileView {
        id: probe
        blockAllReads: true
        printErrors: false
    }

    // Whether the file must be created or converted first, which bin/vtnc does.
    function needsPreparing(path) {
        probe.path = path;
        probe.reload();
        const content = probe.text();
        return content === "" || /"type"\s*:\s*"(clock|workspaces|launcher|osd|battery|network|sound|bluetooth)"/.test(content);
    }

    // What goes to stdout ("out") and stderr ("err"), and the code: 0 answered,
    // 1 refused, 3 failed, 4 the file needs preparing, 5 ask again in a moment.
    // Keybinds also say what Hyprland needs ("hypr").
    function answer(request) {
        const keybind = /^(keybind|ready-keybinds)(\/|$)/.test(request.args[0] ?? "");
        if (!keybind && !request.prepared && needsPreparing(request.file))
            return { code: 4, out: "", err: "" };
        verb = request.verb;
        count = request.args.length;
        item = request.args[0] ?? "";
        try {
            if (keybind) {
                const result = keybinds.run(request);
                const err = result.notes.map(line => "vtnc: " + line + "\n").join("");
                if (result.failed !== "")
                    return { code: 1, out: "", err: err + "vtnc: " + result.failed + "\n" };
                return { code: 0, out: result.out + "\n", err: err, hypr: result.hypr };
            }
            key = request.args[1] ?? "";
            text = request.args[2] ?? "";
            restoring = request.restore === true;
            fileName = request.name;
            monitors = request.monitors.split(" ").filter(part => part !== "");
            note = "";
            store = storeType.createObject(root, { path: request.file });
            schema = schemaType.createObject(root, { userDirectory: request.widgets });
            const out = run() + "\n";
            const messages = schema.warnings.concat(note === "" ? [] : ["vtnc: " + note]);
            return { code: 0, out: out, err: messages.map(line => line + "\n").join("") };
        } catch (error) {
            if (error.wait)
                return { code: 5, out: "", err: "" };
            if (error.refusal !== undefined)
                return { code: 1, out: "", err: "vtnc: " + error.refusal.replace(/\n+$/, "") + "\n" };
            console.error("vtnc: " + error + "\n" + error.stack);
            return { code: 3, out: "", err: "vtnc: " + error + "\nvtnc: couldn't " + verb + ": see the messages above.\n" };
        } finally {
            store?.destroy();
            schema?.destroy();
            store = null;
            schema = null;
        }
    }

    // Percent-encoded, so bin/vtnc can read it without a JSON parser.
    function encode(value) {
        // A lone half of a pair can't be encoded: it is left out.
        return encodeURIComponent(value.replace(/[\ud800-\udbff][\udc00-\udfff]|[\ud800-\udfff]/g, part => part.length === 2 ? part : ""));
    }

    // A request, as an object, to a reply. "keep": stay open; "quit": leave;
    // "ping": only answer.
    function serve(request) {
        quiet.restart();
        let reply = { code: 0, out: "", err: "" };
        if (request.verb === "keep") {
            kept = true;
        } else if (request.verb === "quit") {
            leave.start();
        } else if (request.verb !== "ping") {
            reply = answer(request);
        }
        return { code: reply.code, out: encode(reply.out), err: encode(reply.err), hypr: reply.hypr ?? "" };
    }

    // Replies first, quits afterwards.
    Timer {
        id: leave
        interval: 0
        onTriggered: Qt.quit()
    }

    Timer {
        id: quiet
        interval: root.idleTime
        running: true
        onTriggered: {
            if (!root.kept)
                Qt.quit();
        }
    }

    // Varlink: each message is JSON ended by a NUL.
    SocketServer {
        active: path !== ""
        path: Quickshell.env("VTNC_API_SOCKET") ?? ""
        handler: Socket {
            id: peer
            parser: SplitParser {
                splitMarker: "\0"
                onRead: message => {
                    peer.write(JSON.stringify({ parameters: root.serve(JSON.parse(message).parameters) }) + "\0");
                    peer.flush();
                }
            }
        }
    }

    IpcHandler {
        target: "api"
        function call(request: string): string {
            return JSON.stringify(root.serve(JSON.parse(request)));
        }
    }

    // The code is checked by bin/vtnc, which opens the API again when it changes.
    Component.onCompleted: Quickshell.watchFiles = false
}
