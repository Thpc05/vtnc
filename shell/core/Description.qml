import QtQuick
import Quickshell
import Quickshell.Io

// Lê a descrição uma vez, ao iniciar. Não há recarga automática.
Scope {
    id: root

    readonly property string path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/vtnc/vtnc.json"

    // Uma entrada por island válida: { name, options, group }.
    property var islands: []
    // Os groups da descrição, por nome.
    property var groups: ({})

    FileView {
        id: file
        path: root.path
        blockLoading: true
        printErrors: false
    }

    Component.onCompleted: root.islands = root.parse(file.text())

    function isObject(value) {
        return typeof value === "object" && value !== null && !Array.isArray(value);
    }

    function parse(text) {
        if (!text) {
            console.warn("vtnc: descrição ausente ou vazia: " + path);
            return [];
        }
        let data;
        try {
            data = JSON.parse(text);
        } catch (error) {
            console.warn("vtnc: JSON inválido em " + path + ": " + error.message);
            return [];
        }
        if (!isObject(data) || !isObject(data.islands) || !isObject(data.groups)) {
            console.warn("vtnc: a descrição precisa dos objetos \"islands\" e \"groups\": " + path);
            return [];
        }
        root.groups = data.groups;
        const result = [];
        for (const name in data.islands) {
            const options = data.islands[name];
            if (!isObject(options)) {
                console.warn("vtnc: island \"" + name + "\" ignorada: não é um objeto.");
                continue;
            }
            const groupName = options.defaultGroup;
            const group = Object.prototype.hasOwnProperty.call(data.groups, groupName) ? data.groups[groupName] : null;
            if (!isObject(group) || !Array.isArray(group.widgets)) {
                console.warn("vtnc: island \"" + name + "\" ignorada: group \"" + groupName + "\" não existe ou não tem a lista \"widgets\".");
                continue;
            }
            result.push({ name: name, options: options, group: group });
        }
        return result;
    }
}
