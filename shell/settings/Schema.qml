import QtQuick
import Quickshell
import Quickshell.Io
import "Values.js" as Values

// Reads the options.json files: what each island, group and widget lets you
// configure. A missing or wrong file only leaves the item without options.
Scope {
    id: root

    property var widgets: ({}) // type -> options, already read

    FileView {
        id: file
        blockAllReads: true
        printErrors: false
    }

    function load(relative) {
        file.path = Quickshell.shellPath(relative);
        const text = file.text();
        if (!text)
            return null;
        try {
            return JSON.parse(text);
        } catch (error) {
            console.warn("vtnc: invalid " + relative + ": " + error.message);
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
        const data = load("core/options.json");
        const pages = Array.isArray(data?.island) ? data.island.filter(page => typeof page?.id === "string" && typeof page.name === "string") : [];
        return {
            island: pages.map(page => ({ id: page.id, name: page.name, options: clean(page.options) })),
            group: clean(data?.group?.options)
        };
    }

    function widget(type) {
        // Same name rule as Group: the type becomes a folder name.
        if (typeof type !== "string" || !/^[a-z][a-z0-9]*$/.test(type))
            return [];
        if (!Object.prototype.hasOwnProperty.call(widgets, type))
            widgets[type] = clean(load("widgets/" + type + "/options.json")?.options);
        return widgets[type];
    }
}
