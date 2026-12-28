import QtQuick
import Quickshell
import Quickshell.Io

// Lê a descrição e a lê de novo quando o arquivo muda. Só entrega o que ficou
// diferente; um arquivo com erro mantém a última versão boa.
Scope {
    id: root

    readonly property string directory: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/vtnc"
    readonly property string path: directory + "/vtnc.json"

    // islands: uma entrada por island válida, { name, options };
    // groups: os groups da descrição, por nome.
    property var config: ({ islands: [], groups: ({}) })

    property string applied: "" // a versão boa em uso, para comparar
    property var lastText: null
    property var warned: [] // avisos da última versão boa
    property string failure: "" // erro da leitura anterior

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

    // O FileView do arquivo deixa de ver um link trocado por um arquivo, ou a
    // pasta apagada e recriada. Vigiar a pasta cobre esses casos.
    // "preload: false": só vigia, não há o que ler.
    FileView {
        path: root.directory
        preload: false
        printErrors: false
        watchChanges: true
        onFileChanged: delay.start()
    }

    // Junta os avisos de uma gravação. "start", e não "restart": gravações sem
    // parar não adiam a leitura, e a que vier depois agenda outra.
    Timer {
        id: delay
        interval: 100
        onTriggered: file.reload() // também refaz a vigia do arquivo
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
        // Arquivo que não serve: avisa o erro sem esquecer o que já foi avisado
        // sobre a última versão boa, que continua valendo.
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

    // Devolve { islands, groups }, ou null se o arquivo não serve.
    function parse(text, warnings) {
        if (!text) {
            warnings.push("descrição ausente ou vazia: " + path);
            return null;
        }
        let data;
        try {
            // Chaves em ordem: assim a ordem no arquivo não conta como mudança.
            data = JSON.parse(text, (key, value) => isObject(value)
                ? Object.keys(value).sort().reduce((sorted, name) => {
                    sorted[name] = value[name];
                    return sorted;
                }, {})
                : value);
        } catch (error) {
            warnings.push("JSON inválido em " + path + ": " + error.message);
            return null;
        }
        if (!isObject(data) || !isObject(data.islands) || !isObject(data.groups)) {
            warnings.push("a descrição precisa dos objetos \"islands\" e \"groups\": " + path);
            return null;
        }
        const islands = [];
        for (const name in data.islands) {
            const options = data.islands[name];
            if (!isObject(options)) {
                warnings.push("island \"" + name + "\" ignorada: não é um objeto.");
                continue;
            }
            const groupName = options.defaultGroup;
            const group = Object.prototype.hasOwnProperty.call(data.groups, groupName) ? data.groups[groupName] : null;
            if (!isObject(group) || !Array.isArray(group.widgets)) {
                warnings.push("island \"" + name + "\" ignorada: group \"" + groupName + "\" não existe ou não tem a lista \"widgets\".");
                continue;
            }
            islands.push({ name: name, options: options });
        }
        if (Object.prototype.hasOwnProperty.call(data.groups, "settings"))
            warnings.push("group \"settings\": o nome é reservado para a janela de settings; os comandos não abrem este group.");
        for (const name in data.groups) {
            const onClose = data.groups[name]?.onClose;
            if (onClose !== undefined && onClose !== "default" && onClose !== "previous")
                warnings.push("group \"" + name + "\": \"onClose\" deve ser \"default\" ou \"previous\", usando \"default\".");
            const autoOpen = data.groups[name]?.autoOpen;
            if (autoOpen !== undefined && typeof autoOpen !== "boolean")
                warnings.push("group \"" + name + "\": \"autoOpen\" deve ser true ou false, usando false.");
            if (autoOpen === true && islands.some(island => island.options.defaultGroup === name))
                warnings.push("group \"" + name + "\": o group padrão não pode ser \"autoOpen\"; ignorado.");
        }
        return { islands: islands, groups: data.groups };
    }
}
