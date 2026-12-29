import QtQuick
import QtQuick.Controls.Basic
import "Keybinds.js" as Keybinds
import "Theme.js" as Theme

// A lista de atalhos (index -1) ou um atalho. Só mostra e pede: quem grava é o
// KeybindStore.
Flickable {
    id: root

    required property var store // o KeybindStore
    required property int index
    required property var groups // nomes dos groups que os comandos abrem
    signal picked(int index) // -1: a lista

    readonly property int margin: width < 500 ? 14 : 24
    readonly property bool wide: width - 2 * margin >= 560
    // Em texto: os controles só mudam se o atalho mudar.
    readonly property string entryText: index >= 0 && index < store.list.length ? JSON.stringify(store.list[index]) : ""
    readonly property var entry: entryText !== "" ? JSON.parse(entryText) : null
    readonly property var action: Keybinds.isObject(entry?.action) ? entry.action : ({})
    property var proposal: null // tecla capturada que espera confirmação
    property var draft: null // texto digitado ainda não gravado: { index, seen, key, value }
    // O tipo escolhido na tela; só vai para o arquivo junto com a ação.
    property var chosen: null // { entry, type }
    // Só de "entryText" e "chosen": um tipo de passagem refaria o campo em uso.
    readonly property string type: chosen && chosen.entry === entryText ? chosen.type
        : (entryText !== "" ? JSON.parse(entryText)?.action?.type : undefined) ?? "app"

    // A integração pode ter sido copiada depois de a janela abrir.
    Component.onCompleted: store.check()

    contentWidth: width
    contentHeight: content.implicitHeight + 2 * margin
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    acceptedButtons: Qt.NoButton
    ScrollBar.vertical: ScrollBar {}

    onIndexChanged: {
        contentY = 0;
        proposal = null;
        chosen = null;
        store.check();
    }
    onEntryTextChanged: proposal = null

    function copy() {
        const next = JSON.parse(entryText);
        return Keybinds.isObject(next) ? next : ({});
    }

    // Muda a ação; o que ela tiver de desconhecido fica.
    function setAction(changes) {
        const next = copy();
        next.action = Object.assign({}, action, changes);
        store.change(index, entryText, next);
    }

    function setKey(mods, key) {
        const next = copy();
        next.mods = Keybinds.combo({ mods: mods, key: key }).mods; // em ordem
        next.key = key;
        proposal = null;
        store.change(index, entryText, next);
    }

    // A tecla capturada: grava, ou avisa antes se já está em uso.
    function capture(mods, key) {
        const next = { mods: mods, key: key };
        const found = Keybinds.combo(next);
        if (!found)
            return;
        const now = Keybinds.combo(entry);
        if (now && now.mask === found.mask && now.key.toLowerCase() === found.key.toLowerCase()) {
            proposal = null;
            return;
        }
        const warnings = [];
        for (const other of store.repeated(next, index))
            warnings.push("Já é a tecla do atalho \"" + Keybinds.describe(other.action) + "\": os dois vão disparar juntos.");
        if (store.others(found).length > 0)
            warnings.push("Já está em uso no Hyprland: o vtnc vai ficar no lugar. " + (store.outdated
                ? "Se o atalho for do seu custom, os dois vão disparar, porque a integração está desatualizada."
                : "Se o atalho for do seu custom, é ele que continua valendo."));
        if (warnings.length > 0)
            proposal = { mods: mods, key: key, label: Keybinds.label(next), warnings: warnings };
        else
            setKey(mods, key);
    }

    // Grava o que foi digitado e ainda espera Enter.
    function commit() {
        const waiting = draft;
        draft = null;
        if (!waiting)
            return;
        const next = JSON.parse(waiting.seen);
        next.action = Object.assign({}, next.action, { type: waiting.type });
        next.action[waiting.key] = waiting.value;
        store.change(waiting.index, waiting.seen, next);
    }

    function typed(key, value) {
        draft = { index: index, seen: entryText, type: type, key: key, value: value };
    }

    function pickApp(app) {
        const changes = { type: "app", id: app.id, name: app.name, command: [...app.command], directory: app.workingDirectory };
        // Um app de terminal precisa de um: o mesmo padrão do lançador.
        changes.terminal = app.runInTerminal ? action.terminal || "kitty" : "";
        setAction(changes);
    }

    function reveal(item) {
        const top = item.mapToItem(content, 0, 0).y + margin;
        if (top - 8 < contentY)
            contentY = Math.max(0, top - 8);
        else if (top + item.height + 8 > contentY + height)
            contentY = Math.min(top - 8, top + item.height + 8 - height);
    }

    Column {
        id: content

        x: root.margin
        y: root.margin
        width: root.width - 2 * root.margin
        spacing: 12

        Column {
            width: parent.width
            spacing: 2

            Text {
                width: parent.width
                text: root.index < 0 ? "Keybinds" : "Keybinds / " + Keybinds.label(root.entry)
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.dim
                font.pixelSize: 12
            }
            Text {
                width: parent.width
                text: root.index < 0 ? "Keybinds" : Keybinds.label(root.entry)
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.text
                font.pixelSize: 22
                font.bold: true
            }
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: {
                const lines = [];
                if (root.store.error !== "")
                    lines.push("keybinds.json com problema, nada é gravado até ser corrigido. " + root.store.error);
                if (root.store.saveError !== "")
                    lines.push(root.store.saveError);
                if (root.store.applyError !== "")
                    lines.push(root.store.applyError);
                if (root.store.copyNotice !== "")
                    lines.push(root.store.copyNotice);
                if (root.store.outdated)
                    lines.push("A integração está desatualizada (~/.config/hypr/vtnc/hyprland.lua): o seu custom ainda não vence, e um atalho dele na mesma tecla dispara junto. Copie de novo o hypr/hyprland.lua do vtnc.");
                if (!root.store.installed)
                    lines.push("A integração com o Hyprland não está instalada (~/.config/hypr/vtnc/): a lista é salva, mas os atalhos não valem.");
                else if (root.store.binds === null)
                    lines.push("Não foi possível perguntar ao Hyprland quais teclas estão em uso.");
                return lines.join("\n");
            }
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: Theme.error
            font.pixelSize: 13
        }

        Column {
            width: parent.width
            visible: root.store.installed && root.store.error === "" && !root.store.applied
            spacing: 8

            Text {
                width: parent.width
                text: "O Hyprland ainda não está com esta lista."
                wrapMode: Text.Wrap
                color: Theme.error
                font.pixelSize: 13
            }
            ActionButton {
                text: "Aplicar agora"
                onClicked: root.store.applyNow()
            }
        }

        // A lista.
        Column {
            width: parent.width
            visible: root.index < 0
            enabled: root.store.error === ""
            opacity: enabled ? 1 : 0.5
            spacing: 8

            Text {
                width: parent.width
                text: "Os atalhos do vtnc. Cada um toma o lugar do que já existir na mesma tecla"
                    + (root.store.outdated ? "." : "; os do seu custom valem acima destes.")
                wrapMode: Text.Wrap
                color: Theme.dim
                font.pixelSize: 14
            }

            Repeater {
                model: root.index < 0 ? root.store.list.length : 0

                Button {
                    id: card

                    required property int index
                    readonly property var bind: root.store.list[index]
                    readonly property var problems: root.store.problems(index)

                    width: content.width
                    padding: 12
                    activeFocusOnTab: true
                    Keys.onReturnPressed: clicked()
                    Keys.onEnterPressed: clicked()
                    onClicked: root.picked(index)
                    onActiveFocusChanged: {
                        if (activeFocus)
                            root.reveal(this);
                    }

                    contentItem: Column {
                        spacing: 4

                        Text {
                            width: parent.width
                            text: Keybinds.label(card.bind)
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.accent
                            font.pixelSize: 14
                            font.bold: true
                        }
                        Text {
                            width: parent.width
                            text: Keybinds.describe(card.bind?.action)
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.text
                            font.pixelSize: 14
                        }
                        Text {
                            width: parent.width
                            visible: text !== ""
                            text: card.problems.join("\n")
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            color: Theme.error
                            font.pixelSize: 12
                        }
                    }
                    background: Rectangle {
                        radius: 12
                        color: card.hovered ? Theme.field : Theme.panel
                        border.width: card.activeFocus ? 2 : 1
                        border.color: card.activeFocus ? Theme.accent : Theme.border
                    }
                }
            }

            ActionButton {
                text: "Adicionar atalho"
                onClicked: {
                    const added = root.store.add();
                    if (added >= 0)
                        root.picked(added);
                }
            }
        }

        // Um atalho.
        Text {
            width: parent.width
            visible: text !== ""
            text: root.entry !== null ? root.store.problems(root.index).join("\n") : ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: Theme.error
            font.pixelSize: 13
        }

        Grid {
            width: parent.width
            visible: root.entry !== null
            enabled: root.store.error === ""
            opacity: enabled ? 1 : 0.5
            columns: root.wide ? 2 : 1
            spacing: 16

            Rectangle {
                width: root.wide ? (content.width - 16) / 2 : content.width
                height: keyColumn.implicitHeight + 28
                radius: 12
                color: Theme.panel
                border.color: Theme.border

                Column {
                    id: keyColumn

                    x: 14
                    y: 14
                    width: parent.width - 28
                    spacing: 12

                    Text {
                        text: "Tecla"
                        color: Theme.accent
                        font.pixelSize: 13
                        font.bold: true
                    }

                    // Uma por atalho: trocar de atalho encerra a captura.
                    Loader {
                        width: parent.width
                        active: root.entry !== null
                        sourceComponent: KeyCapture {
                            readonly property int owner: root.index
                            onOwnerChanged: stop()
                            text: Keybinds.label(root.entry)
                            onCaptureStarted: {
                                root.proposal = null;
                                root.store.refreshBinds();
                            }
                            onCaptured: (mods, key) => root.capture(mods, key)
                        }
                    }

                    Column {
                        width: parent.width
                        visible: root.proposal !== null
                        spacing: 8

                        Text {
                            width: parent.width
                            text: root.proposal ? root.proposal.label + ", ainda não gravada.\n" + root.proposal.warnings.join("\n") : ""
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            color: Theme.error
                            font.pixelSize: 13
                        }
                        Flow {
                            width: parent.width
                            spacing: 8

                            ActionButton {
                                text: "Usar mesmo assim"
                                onClicked: root.setKey(root.proposal.mods, root.proposal.key)
                            }
                            ActionButton {
                                text: "Manter a de antes"
                                onClicked: root.proposal = null
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: root.wide ? (content.width - 16) / 2 : content.width
                height: actionColumn.implicitHeight + 28
                radius: 12
                color: Theme.panel
                border.color: Theme.border

                Column {
                    id: actionColumn

                    x: 14
                    y: 14
                    width: parent.width - 28
                    spacing: 16

                    Text {
                        text: "Ação"
                        color: Theme.accent
                        font.pixelSize: 13
                        font.bold: true
                    }

                    Option {
                        width: parent.width
                        option: ({
                            name: "Tipo", type: "choice", default: "app", choices: [
                                { value: "app", name: "Abrir um app" },
                                { value: "vtnc", name: "Comando do vtnc" },
                                { value: "command", name: "Comando livre" }
                            ]
                        })
                        stored: root.type
                        onEdited: value => {
                            root.draft = null;
                            root.chosen = { entry: root.entryText, type: value };
                        }
                    }

                    Loader {
                        width: parent.width
                        active: root.entry !== null
                        sourceComponent: root.type === "app" ? appAction : root.type === "vtnc" ? vtncAction
                            : root.type === "command" ? commandAction : null
                    }
                }
            }
        }

        ActionButton {
            visible: root.entry !== null
            enabled: root.store.error === ""
            text: "Remover o atalho"
            onClicked: {
                root.draft = null;
                if (root.store.change(root.index, root.entryText, null))
                    root.picked(-1);
            }
        }
    }

    Component {
        id: appAction

        Column {
            spacing: 10

            Text {
                width: parent.width
                text: Keybinds.run(root.action) && root.action.type === "app" ? Keybinds.describe(root.action) : "Escolha um app."
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.text
                font.pixelSize: 14
            }

            AppPicker {
                width: parent.width
                current: root.action.type === "app" ? root.action.id ?? "" : ""
                onPicked: entry => root.pickApp(entry)
            }

            Option {
                width: parent.width
                visible: root.action.type === "app" && !!root.action.terminal
                option: ({ name: "Terminal", type: "text", default: "", help: "Este app roda num terminal. Enter grava." })
                stored: root.action.terminal
                onEdited: value => root.typed("terminal", value)
                onDropped: root.draft = null
                onCommitted: root.commit()
            }
        }
    }

    Component {
        id: vtncAction

        Column {
            spacing: 16

            Option {
                width: parent.width
                option: ({
                    name: "O que fazer", type: "choice", default: "toggle", choices: [
                        { value: "toggle", name: "Abrir ou fechar" },
                        { value: "open", name: "Abrir" },
                        { value: "close", name: "Fechar" }
                    ]
                })
                stored: root.action.verb
                onEdited: value => root.setAction({ type: "vtnc", verb: value })
            }

            Option {
                width: parent.width
                option: ({
                    name: "Qual", type: "choice", default: "",
                    choices: [{ value: "", name: "Escolha…" }, { value: "settings", name: "Os settings" }]
                        .concat(root.groups.map(name => ({ value: name, name: "Group " + name })))
                })
                stored: root.action.group
                onEdited: value => root.setAction({ type: "vtnc", verb: root.action.verb ?? "toggle", group: value })
            }
        }
    }

    Component {
        id: commandAction

        Option {
            option: ({ name: "Comando", type: "text", default: "", help: "Roda como no terminal. Enter grava." })
            stored: root.action.type === "command" ? root.action.command : undefined
            onEdited: value => root.typed("command", value)
            onDropped: root.draft = null
            onCommitted: root.commit()
        }
    }
}
