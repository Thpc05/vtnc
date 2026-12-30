import QtQuick
import Quickshell
import Quickshell.Io
import "Values.js" as Values

// "vtnc get", "set" and "reset": answers one request and quits, with no window.
// The rules are those of the settings window (Schema, Store and Values). It is run
// with no screen; bin/vtnc passes the request in the environment and prints what
// is written here. Exit code: 0 answered, 1 refused, anything else is a failure.
ShellRoot {
    id: root

    readonly property string verb: env("VERB")
    readonly property int count: Number(env("COUNT")) // arguments after the verb
    readonly property string item: env("ITEM")
    readonly property string key: env("KEY")
    readonly property string text: env("VALUE")
    readonly property string fileName: env("NAME") // the vtnc.json, for messages

    function env(name) {
        return Quickshell.env("VTNC_EDIT_" + name) ?? "";
    }

    Store {
        id: store
        path: root.env("FILE") // "get" gets a copy
    }

    Schema {
        id: schema
        userDirectory: root.env("WIDGETS")
    }

    // The answer; for a refusal, why.
    FileView {
        id: answer
        path: root.env("ANSWER")
        blockWrites: true
        printErrors: false
    }

    // What to say besides the answer.
    FileView {
        id: note
        path: root.env("NOTE")
        blockWrites: true
        printErrors: false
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

    // The typed value, or undefined if the option doesn't take it. What the window
    // picks from a list is checked here; what it types, by Values.
    function typed(option) {
        switch (option.type) {
        case "boolean":
            return text === "true" ? true : text === "false" ? false : undefined;
        case "choice":
            return option.choices.find(choice => Values.format(choice.value) === text)?.value;
        case "monitor": // any name: with no screen they aren't known
            return text;
        }
        return Values.parse(option, text);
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
        store.set(target.anchor, target.type, option.key, value, option.default, 0, false);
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
        return all.map(entry => entry.type === "" ? entry.path : entry.path.padEnd(width) + "  " + entry.type).join("\n");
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
                note.setText("\"" + key + "\" in " + fileName + " is invalid; showing the default.\n");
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
        const value = typed(option);
        // What "get" answers is taken back, even beyond what can be typed.
        if (value === undefined && (current.invalid || text !== Values.format(current.used)))
            refuse("\"" + key + "\" " + accepted(option) + ".");
        if (option.type === "monitor")
            warnMonitor(text);
        // With the type: the text of a list isn't the list.
        if (value === undefined || (!current.invalid && JSON.stringify(value) === JSON.stringify(current.used)))
            return name + "already " + show(current.used);
        change(target, option, value);
        return name + before(current) + " -> " + show(value);
    }

    // Any name is taken, as a screen may be off; one not connected is pointed out.
    function warnMonitor(monitor) {
        const connected = env("MONITORS").split("\n").filter(part => part !== "");
        if (monitor !== "" && connected.length > 0 && !connected.includes(monitor))
            note.setText("\"" + monitor + "\" isn't a connected monitor. Connected: " + connected.join(", ") + ".\n");
    }

    // Not in Component.onCompleted: quitting from there is ignored.
    Timer {
        running: true
        interval: 0
        onTriggered: {
            let code = 0;
            try {
                answer.setText(root.run() + "\n");
            } catch (error) {
                if (error.refusal === undefined) {
                    console.error("vtnc: " + error + "\n" + error.stack);
                    code = 3;
                } else {
                    answer.setText(error.refusal + "\n");
                    code = 1;
                }
            }
            Qt.exit(code);
        }
    }
}
