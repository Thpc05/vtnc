import QtQuick
import Quickshell
import Quickshell.Io
import "Values.js" as Values
import "common"

// Reads the options.json files: what each island, group and widget lets you
// configure. A missing or wrong file only leaves the item without options.
Scope {
    id: root

    property var widgets: ({}) // type -> options, already read
    required property string userDirectory // the user's widgets

    WidgetFiles {
        id: files
        userDirectory: root.userDirectory
    }

    FileView {
        id: file
        blockAllReads: true
        printErrors: false
    }

    function load(path) {
        file.path = path;
        const text = file.text();
        if (!text)
            return null;
        try {
            return JSON.parse(text);
        } catch (error) {
            console.warn("vtnc: invalid " + path + ": " + error.message);
            return null;
        }
    }

    function isValid(option) {
        return Values.isObject(option) && typeof option.name === "string"
            && typeof option.key === "string" && /^[A-Za-z0-9]+(\.[A-Za-z0-9]+)*$/.test(option.key) && option.key !== "type"
            && (option.type !== "choice" || (Array.isArray(option.choices) && option.choices.every(c => Values.isObject(c) && typeof c.name === "string")))
            && Values.valid(option, option.default); // also rejects an unknown type
    }

    function clean(list) {
        return Array.isArray(list) ? list.filter(option => isValid(option)) : [];
    }

    function core() {
        const data = load(Quickshell.shellPath("../vtnc.island/core/options.json"));
        const pages = Array.isArray(data?.island) ? data.island.filter(page => typeof page?.id === "string" && typeof page.name === "string") : [];
        return {
            island: pages.map(page => ({ id: page.id, name: page.name, options: clean(page.options) })),
            group: clean(data?.group?.options)
        };
    }

    // The options.json of the widget the shell uses: the user's one, if it compiles.
    function optionsFile(type) {
        const own = files.userFolder(type);
        if (own !== "" && Qt.createComponent(files.url(own + "/" + files.fileName(type))).status === Component.Ready)
            return own + "/options.json";
        return Quickshell.shellPath("../vtnc.island/widgets/" + type + "/options.json");
    }

    function widget(type) {
        if (!files.isType(type))
            return [];
        if (!Object.prototype.hasOwnProperty.call(widgets, type))
            widgets[type] = clean(load(optionsFile(type))?.options);
        return widgets[type];
    }
}
