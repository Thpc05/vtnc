import QtQuick
import Quickshell
import Quickshell.Io
import "Values.js" as Values

// O vtnc.json visto pela janela: lê, acompanha edições de fora e grava. Só muda
// a chave pedida, sempre sobre o conteúdo atual do arquivo.
Scope {
    id: root

    required property string path

    property var data: null // a última versão boa, com o que falta gravar
    property string error: "" // arquivo ausente ou com erro: nada é gravado
    property string saveError: ""
    readonly property bool canUndo: error === "" && original !== "" && (pending.length > 0 || goodText !== original)

    property string original: "" // para onde o "desfazer" volta
    property string goodText: "" // o último conteúdo bom do arquivo
    property var fileData: null // goodText já lido
    property var pending: [] // [{ id, anchor, widgetType, key, value, fallback }]
    property bool writeFailed: false
    // Uma edição de fora passou a valer; "data" ainda é a anterior.
    signal replaced(var before, var after)

    // Leituras e gravações na hora: a gravação sempre parte do que está no
    // disco, e a última termina antes de a janela sumir. "atomicWrites" troca o
    // arquivo de uma vez e, num link, troca o destino e mantém o link.
    FileView {
        id: file
        path: root.path
        blockAllReads: true
        blockWrites: true
        atomicWrites: true
        printErrors: false
        watchChanges: true
        onFileChanged: changed.start()
        onSaveFailed: root.writeFailed = true
    }

    // A pasta cobre um link trocado ou a pasta recriada, como na Description.
    FileView {
        path: root.path.substring(0, root.path.lastIndexOf("/"))
        preload: false
        printErrors: false
        watchChanges: true
        onFileChanged: changed.start()
    }

    Timer {
        id: changed
        interval: 100
        onTriggered: root.sync()
    }

    // Junta as mudanças de um controle arrastado ou de uma digitação.
    Timer {
        id: save
        onTriggered: root.flush()
    }

    Component.onCompleted: sync()
    // A janela fechou antes de o tempo acabar: grava o que falta.
    Component.onDestruction: flush()

    // Lê o arquivo. Um texto bom diferente do último só pode ter vindo de fora.
    function sync() {
        file.reload();
        const text = file.text();
        let parsed = null;
        try {
            parsed = JSON.parse(text);
        } catch (failure) {
            error = text ? "JSON inválido: " + failure.message : "O arquivo está ausente ou vazio.";
            return;
        }
        if (!Values.isObject(parsed) || !Values.isObject(parsed.islands) || !Values.isObject(parsed.groups)) {
            error = "A descrição precisa dos objetos \"islands\" e \"groups\".";
            return;
        }
        // Corrigido: o aviso da mudança perdida já não serve.
        if (error !== "")
            saveError = "";
        error = "";
        if (text === goodText)
            return;
        const before = fileData;
        goodText = text;
        original = text;
        fileData = parsed;
        saveError = "";
        if (before) {
            const kept = pending.filter(patch => patch.widgetType === "" || samePlace(before, parsed, patch.anchor));
            if (kept.length < pending.length) {
                pending = kept;
                saveError = "A mudança em andamento foi descartada: a lista de widgets do group mudou no arquivo.";
            }
            replaced(before, parsed);
        }
        refresh();
    }

    // Se o widget em "anchor" (["groups", nome, "widgets", posição]) com certeza
    // ainda é o mesmo: nada mudou até ele, ou os tipos seguem nos mesmos lugares
    // e ele está igual ou foi o único do seu tipo a mudar.
    function samePlace(before, after, anchor) {
        const position = anchor[3];
        const old = before.groups[anchor[1]]?.widgets;
        const now = after.groups[anchor[1]]?.widgets;
        if (!Array.isArray(old) || !Array.isArray(now) || position >= now.length)
            return false;
        const same = i => JSON.stringify(old[i]) === JSON.stringify(now[i]);
        if (old.slice(0, position + 1).every((widget, i) => same(i)))
            return true;
        return old.length === now.length && old.every((widget, i) => widget?.type === now[i]?.type)
            && (same(position) || old.every((widget, i) => i === position || widget?.type !== old[position]?.type || same(i)));
    }

    // O objeto em "anchor" (ex.: ["groups", "clock", "widgets", 1]), ou null. O
    // tipo confere que o widget naquela posição ainda é o mesmo.
    function locate(object, anchor, widgetType) {
        for (const part of anchor) {
            if (typeof object !== "object" || object === null || !Object.prototype.hasOwnProperty.call(object, part))
                return null;
            object = object[part];
        }
        if (!Values.isObject(object) || (widgetType !== "" && object.type !== widgetType))
            return null;
        return object;
    }

    // Aplica uma mudança; devolve se algo mudou. Uma opção ausente só entra no
    // arquivo se o valor for diferente do padrão.
    function apply(target, patch) {
        const object = locate(target, patch.anchor, patch.widgetType);
        if (!object)
            return false;
        const current = Values.read(object, patch.key);
        const next = current === undefined ? patch.fallback : current;
        if (JSON.stringify(next) === JSON.stringify(patch.value))
            return false;
        const parts = patch.key.split(".");
        let parent = object;
        for (const part of parts.slice(0, -1)) {
            if (!Values.isObject(parent[part]))
                parent[part] = {};
            parent = parent[part];
        }
        parent[parts[parts.length - 1]] = patch.value;
        return true;
    }

    function refresh() {
        if (!fileData)
            return;
        const next = JSON.parse(JSON.stringify(fileData));
        for (const patch of pending)
            apply(next, patch);
        data = next;
    }

    function value(anchor, widgetType, key) {
        const object = data ? locate(data, anchor, widgetType) : null;
        return object ? Values.read(object, key) : undefined;
    }

    function patchId(anchor, key) {
        return JSON.stringify([anchor, key]);
    }

    // "delay": 0 grava já; senão espera. A digitação recomeça a contagem; o
    // arraste não, para a tela acompanhar.
    function set(anchor, widgetType, key, value, fallback, delay, typing) {
        if (error !== "")
            return;
        const id = patchId(anchor, key);
        pending = pending.filter(patch => patch.id !== id)
            .concat([{ id: id, anchor: anchor, widgetType: widgetType, key: key, value: value, fallback: fallback }]);
        refresh();
        if (delay === 0) {
            flush();
        } else if (typing || !save.running || delay < save.interval) {
            save.interval = delay;
            save.restart();
        }
    }

    // Desiste de uma mudança ainda não gravada (o texto ficou inválido).
    function cancel(anchor, key) {
        const id = patchId(anchor, key);
        if (pending.some(patch => patch.id === id)) {
            pending = pending.filter(patch => patch.id !== id);
            refresh();
        }
    }

    function flush() {
        save.stop();
        if (pending.length === 0)
            return;
        sync();
        const patches = pending;
        pending = [];
        if (error !== "") {
            saveError = "A última mudança não foi gravada.";
            refresh();
            return;
        }
        const next = JSON.parse(JSON.stringify(fileData));
        let differs = false;
        for (const patch of patches)
            differs = apply(next, patch) || differs;
        if (differs)
            write(JSON.stringify(next, null, 2) + "\n", next);
        else
            refresh();
    }

    function write(text, parsed) {
        writeFailed = false;
        file.setText(text); // bloqueia: a falha já é conhecida na linha seguinte
        if (writeFailed) {
            saveError = "Não foi possível gravar o arquivo. Verifique a permissão dele e da pasta.";
        } else {
            saveError = "";
            goodText = text;
            fileData = parsed;
        }
        refresh();
    }

    function undo() {
        save.stop();
        pending = [];
        // Uma edição de fora ainda não vista passa a ser a referência.
        sync();
        if (error === "" && goodText !== original)
            write(original, JSON.parse(original));
        else
            refresh();
    }
}
