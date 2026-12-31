import QtQuick
import Quickshell
import Quickshell.Io
import "Values.js" as Values

// Reads the options.json files: what each island, group and widget lets you
// configure. A missing or wrong file only leaves the item without options.
Scope {
    id: root

    property var widgets: ({}) // name -> options, already read
    property var warnings: [] // the files that couldn't be read, for "vtnc get"
    required property string userDirectory // the user's widgets

    WidgetFiles {
        id: files
        baseDirectory: Quickshell.shellPath("../vtnc/widgets")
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
            warnings.push("vtnc: invalid " + path + ": " + error.message);
            console.warn(warnings[warnings.length - 1]);
            return null;
        }
    }

    function isValid(option) {
        return Values.isObject(option) && typeof option.name === "string"
            && typeof option.key === "string" && /^[A-Za-z0-9]+(\.[A-Za-z0-9]+)*$/.test(option.key) && !option.key.split(".").includes("type") // "type" names the widget
            && (option.type !== "choice" || (Array.isArray(option.choices) && option.choices.every(c => Values.isObject(c) && typeof c.name === "string")))
            && Values.valid(option, option.default); // also rejects an unknown type
    }

    function clean(list) {
        return Array.isArray(list) ? list.filter(option => isValid(option)) : [];
    }

    function core() {
        const data = load(Quickshell.shellPath("../vtnc/core/options.json"));
        const pages = Array.isArray(data?.island) ? data.island.filter(page => typeof page?.id === "string" && typeof page.name === "string") : [];
        return {
            island: pages.map(page => ({ id: page.id, name: page.name, options: clean(page.options) })),
            group: clean(data?.group?.options)
        };
    }

    // The options.json of the piece the shell uses: the one asked for or, if it
    // can't be used, the nearest parent that compiles. "" if there is none.
    function optionsFile(type) {
        const piece = files.resolve(type).candidates.find(candidate =>
            Qt.createComponent(files.url(candidate.folder + "/" + files.fileName)).status === Component.Ready);
        return piece ? piece.folder + "/options.json" : "";
    }

    function widget(type) {
        if (typeof type !== "string" || type === "")
            return [];
        if (!Object.prototype.hasOwnProperty.call(widgets, type)) {
            const path = optionsFile(type);
            widgets[type] = path === "" ? [] : clean(load(path)?.options);
        }
        return widgets[type];
    }
}
