import QtQuick
import Quickshell
import Quickshell.Io
import "Keybinds.js" as Keybinds

// Os atalhos vistos pela janela: a lista do usuário (keybinds.json, ou a inicial
// enquanto ele não existe), o keybinds.lua gerado dela e o que o Hyprland tem
// ligado. Campos que não conhece ficam como estão.
Scope {
    id: root

    required property string directory // a pasta do vtnc.json

    readonly property string path: directory + "/keybinds.json"
    // O Hyprland lê ao lado da pasta do vtnc, no mesmo XDG_CONFIG_HOME.
    readonly property string hyprDirectory: directory.substring(0, directory.lastIndexOf("/")) + "/hypr/vtnc"

    property var list: [] // a última versão boa
    property string error: "" // arquivo com erro: nada é gravado
    property string saveError: ""
    property string applyError: ""
    property bool installed: false // a integração com o Hyprland existe
    property var binds: null // do "hyprctl binds -j"; null se não deu para ler
    property bool applied: false // o keybinds.lua em disco é o desta lista
    property bool outdated: false // o hyprland.lua instalado não deixa o custom vencer
    property string copyNotice: "" // onde ficou o keybinds.lua que não era gerado
    readonly property bool canUndo: error === "" && original !== "" && goodText !== original

    property string original: "" // para onde o "desfazer" volta
    property string goodText: "" // o último conteúdo bom
    property var fileData: null // goodText já lido
    property bool writeFailed: false
    property int readError: -1
    property int luaError: -1
    property int copyError: -1

    FileView {
        id: file
        path: root.path
        blockAllReads: true
        blockWrites: true
        atomicWrites: true
        printErrors: false
        watchChanges: true
        onFileChanged: changed.start()
        onLoadFailed: failure => root.readError = failure
        onSaveFailed: root.writeFailed = true
    }

    FileView {
        path: root.directory
        preload: false
        printErrors: false
        watchChanges: true
        onFileChanged: changed.start()
    }

    FileView {
        id: initial
        path: Quickshell.shellPath("../config/keybinds.json")
        blockAllReads: true
        printErrors: false
    }

    FileView {
        id: integration
        path: root.hyprDirectory + "/hyprland.lua"
        blockAllReads: true
        printErrors: false
    }

    FileView {
        id: lua
        path: root.hyprDirectory + "/keybinds.lua"
        blockAllReads: true
        blockWrites: true
        atomicWrites: true
        printErrors: false
        onLoadFailed: failure => root.luaError = failure
        onSaveFailed: root.writeFailed = true
    }

    FileView {
        id: copy
        blockAllReads: true
        blockWrites: true
        atomicWrites: true
        printErrors: false
        onLoadFailed: failure => root.copyError = failure
        onSaveFailed: root.writeFailed = true
    }

    Timer {
        id: changed
        interval: 100
        onTriggered: root.sync()
    }

    Process {
        id: query
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let parsed = null;
                try {
                    parsed = JSON.parse(text);
                } catch (failure) {}
                root.binds = Array.isArray(parsed) ? parsed : null;
            }
        }
    }

    // O reload roda solto, para terminar mesmo se a janela fechar; pergunta de
    // novo um pouco depois.
    Timer {
        id: reloaded
        interval: 700
        onTriggered: root.refreshBinds()
    }

    Component.onCompleted: {
        sync();
        refreshBinds();
    }

    function refreshBinds() {
        query.running = true;
    }

    function sync() {
        readError = -1;
        file.reload();
        let text = file.text();
        if (readError === FileViewError.FileNotFound) {
            initial.reload();
            text = initial.text();
        }
        let parsed = null;
        try {
            parsed = JSON.parse(text);
        } catch (failure) {
            error = text ? "JSON inválido: " + failure.message : "O arquivo está vazio ou não pôde ser lido.";
            check();
            return;
        }
        if (!Keybinds.isObject(parsed) || !Array.isArray(parsed.binds)) {
            error = "O arquivo precisa da lista \"binds\".";
            check();
            return;
        }
        if (error !== "")
            saveError = "";
        error = "";
        if (text !== goodText) {
            // Veio de fora: passa a ser a referência do "desfazer".
            goodText = text;
            original = text;
            fileData = parsed;
            list = parsed.binds;
            saveError = "";
        }
        check();
    }

    function check() {
        integration.reload();
        const entry = integration.text();
        installed = entry !== "";
        // O nome que a parte do "custom" lê, fora de um comentário. O resto do
        // arquivo pode ter mudado.
        outdated = installed && !/^(?:(?!--).)*\bvtnc_binds\b/m.test(entry);
        luaError = -1;
        lua.reload();
        applied = installed && error === "" && lua.text() === Keybinds.generate(list);
    }

    function write(text, parsed) {
        writeFailed = false;
        file.setText(text);
        if (writeFailed) {
            saveError = "Não foi possível gravar o arquivo. Verifique a permissão dele e da pasta.";
            return false;
        }
        saveError = "";
        goodText = text;
        fileData = parsed;
        list = parsed.binds;
        apply();
        return true;
    }

    // Gera o keybinds.lua e manda o Hyprland ler. Sem a integração, não cria nada.
    function apply() {
        applyError = "";
        check();
        if (!installed || applied || error !== "")
            return;
        if (!keepCopy())
            return;
        writeFailed = false;
        lua.setText(Keybinds.generate(list));
        if (writeFailed) {
            applyError = "A lista foi salva, mas não foi possível gravar o keybinds.lua do Hyprland.";
            return;
        }
        check();
        Quickshell.execDetached(["hyprctl", "reload", "config-only"]);
        reloaded.restart();
    }

    // Antes de trocar um keybinds.lua que não foi gerado (ou que não dá para
    // ler), guarda uma cópia ao lado. Devolve se pode gravar.
    function keepCopy() {
        const text = lua.text();
        if (luaError === FileViewError.FileNotFound || text.includes("ARQUIVO GERADO"))
            return true;
        if (luaError !== -1) {
            applyError = "O keybinds.lua do Hyprland não pôde ser lido, então não foi trocado.";
            return false;
        }
        for (let number = 1; number < 100; number++) {
            const name = "keybinds.lua.bak" + (number > 1 ? number : "");
            copyError = -1;
            copy.path = hyprDirectory + "/" + name;
            copy.reload();
            const there = copy.text();
            if (copyError !== FileViewError.FileNotFound) {
                if (copyError === -1 && there === text)
                    return true; // já guardado
                continue; // nunca sobrescreve uma cópia
            }
            writeFailed = false;
            copy.setText(text);
            if (writeFailed)
                break;
            copyNotice = "O keybinds.lua que estava lá não tinha sido gerado por esta janela: uma cópia ficou ao lado, em " + name + ".";
            return true;
        }
        applyError = "Não foi possível guardar uma cópia do keybinds.lua atual, então ele não foi trocado.";
        return false;
    }

    // O botão "Aplicar agora".
    function applyNow() {
        sync();
        apply();
    }

    function label(entry) {
        return Keybinds.label(entry);
    }

    // Troca o atalho "index" por "entry" (null remove). "seen" é o atalho que a
    // pessoa via: se o arquivo mudou e já não é ele, nada é feito.
    function change(index, seen, entry) {
        sync();
        if (error !== "")
            return false;
        if (JSON.stringify(list[index]) !== seen) {
            saveError = "A mudança foi descartada: a lista de atalhos mudou no arquivo.";
            return false;
        }
        const next = JSON.parse(JSON.stringify(fileData));
        if (entry === null)
            next.binds.splice(index, 1);
        else
            next.binds[index] = entry;
        return write(JSON.stringify(next, null, 2) + "\n", next);
    }

    // Um atalho novo, ainda sem tecla. Devolve a posição, ou -1.
    function add() {
        sync();
        if (error !== "")
            return -1;
        const next = JSON.parse(JSON.stringify(fileData));
        next.binds.push({ mods: [], key: "", action: { type: "app" } });
        return write(JSON.stringify(next, null, 2) + "\n", next) ? next.binds.length - 1 : -1;
    }

    function undo() {
        sync();
        if (error === "" && goodText !== original)
            write(original, JSON.parse(original));
    }

    // Os binds de outros (não do vtnc) que disparam na mesma tecla; "bind" é
    // { mask, key }.
    function others(bind) {
        return matching(bind).filter(found => !String(found.description).startsWith("vtnc: "));
    }

    function matching(bind) {
        return (binds ?? []).filter(found => found && !found.submap && Keybinds.same(bind, {
            mask: found.modmask,
            key: found.keycode > 0 ? "code:" + found.keycode : String(found.key)
        }));
    }

    // Os outros atalhos da lista na mesma tecla de "entry".
    function repeated(entry, index) {
        const mine = Keybinds.combo(entry);
        return mine ? list.filter((other, i) => {
            const theirs = Keybinds.combo(other);
            return i !== index && theirs !== null && Keybinds.same(mine, theirs);
        }) : [];
    }

    // O que há de errado com o atalho "index", em frases.
    function problems(index) {
        const entry = list[index];
        const found = Keybinds.combo(entry);
        const out = [];
        if (!found)
            out.push(entry?.key ? "A tecla deste atalho é inválida: escolha outra." : "Falta escolher a tecla.");
        if (!Keybinds.run(entry?.action))
            out.push("Falta completar a ação.");
        if (!found || out.length > 0)
            return out;
        for (const other of repeated(entry, index))
            out.push("Tecla repetida: também é de \"" + Keybinds.describe(other.action) + "\".");
        // Só depois de aplicado dá para saber o que o Hyprland fez com ele.
        if (applied && binds !== null && !reloaded.running && !query.running
                && !matching(found).some(bind => String(bind.description).startsWith("vtnc: "))) {
            out.push(others(found).length > 0 ? "Substituído pelo custom: um atalho seu nesta tecla vale no lugar deste."
                : "O Hyprland não tem este atalho ligado: ele pode não aceitar a tecla ou ainda não ter relido o arquivo.");
        }
        return out;
    }
}
