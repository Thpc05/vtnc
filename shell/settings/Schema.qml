import QtQuick
import Quickshell
import Quickshell.Io
import "Values.js" as Values

// Lê os options.json: o que cada island, group e widget deixa configurar. Um
// arquivo ausente ou errado só deixa o item sem opções.
Scope {
    id: root

    property var widgets: ({}) // tipo -> opções, já lidas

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
            console.warn("vtnc: " + relative + " inválido: " + error.message);
            return null;
        }
    }

    function isValid(option) {
        return Values.isObject(option) && typeof option.name === "string"
            && typeof option.key === "string" && /^[A-Za-z0-9]+(\.[A-Za-z0-9]+)*$/.test(option.key) && option.key !== "type"
            && (option.type !== "choice" || (Array.isArray(option.choices) && option.choices.every(c => Values.isObject(c) && typeof c.name === "string")))
            && Values.valid(option, option.default); // recusa também um tipo desconhecido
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
        // A mesma regra de nome do Group: o tipo vira o nome de uma pasta.
        if (typeof type !== "string" || !/^[a-z][a-z0-9]*$/.test(type))
            return [];
        if (!Object.prototype.hasOwnProperty.call(widgets, type))
            widgets[type] = clean(load("widgets/" + type + "/options.json")?.options);
        return widgets[type];
    }
}
