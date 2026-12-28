import QtQuick
import Quickshell
import Quickshell.Widgets

// Busca e abre aplicativos. Opção: "terminal", que roda os aplicativos de
// terminal (ex.: "kitty" ou ["alacritty", "-e"]).
Item {
    id: root

    required property var options
    required property color foreground

    // Pedidos ao group que o contém.
    readonly property bool wantsKeyboard: true
    signal closeRequested

    readonly property int rowHeight: 40
    readonly property int visibleRows: 6

    // Os aplicativos de menu (o Quickshell já tira NoDisplay e Hidden), em
    // ordem alfabética, com o nome pronto para comparar.
    readonly property var apps: DesktopEntries.applications.values
        .filter(entry => entry.command.length > 0)
        .map(entry => ({ key: root.fold(entry.name), entry: entry }))
        .sort((a, b) => a.key.localeCompare(b.key))

    // Os que começam com o texto e depois os que só o contêm.
    readonly property var results: {
        const query = fold(input.text);
        const starts = apps.filter(app => app.key.startsWith(query));
        const contains = apps.filter(app => app.key.indexOf(query) > 0);
        return starts.concat(contains).map(app => app.entry);
    }

    property int selected: 0
    // Última posição do mouse na janela; nula até o primeiro evento.
    property var pointer: null

    // Tamanho fixo: não muda com o número de resultados.
    implicitWidth: 388
    implicitHeight: field.height + 8 + visibleRows * rowHeight

    // Ao deixar de ser "active", esquece o mouse: a posição guardada não vale
    // para quando o group voltar.
    onEnabledChanged: {
        if (!enabled)
            pointer = null;
    }

    onResultsChanged: {
        selected = 0;
        list.positionViewAtBeginning();
    }

    // Minúsculas e sem acentos.
    function fold(text) {
        return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    }

    function move(step) {
        selected = Math.max(0, Math.min(results.length - 1, selected + step));
        list.positionViewAtIndex(selected, ListView.Contain);
    }

    function terminalCommand() {
        const terminal = options.terminal;
        if (typeof terminal === "string" && terminal !== "")
            return [terminal];
        // Uma lista do JSON chega aqui como lista do Qt, que Array.isArray recusa.
        const parts = [];
        for (let i = 0; typeof terminal === "object" && i < (terminal?.length ?? 0); i++)
            parts.push(terminal[i]);
        if (parts.length > 0 && parts.every(part => typeof part === "string"))
            return parts;
        if (terminal !== undefined)
            console.warn("vtnc: launcher: \"terminal\" deve ser um texto ou uma lista de textos, usando \"kitty\".");
        return ["kitty"];
    }

    function launch(index) {
        const entry = results[index];
        if (!entry)
            return;
        // execDetached: o aplicativo continua aberto quando o vtnc fecha.
        Quickshell.execDetached({
            command: (entry.runInTerminal ? terminalCommand() : []).concat([...entry.command]),
            workingDirectory: entry.workingDirectory || Quickshell.env("HOME")
        });
        closeRequested();
    }

    Rectangle {
        id: field

        width: parent.width
        height: 36
        radius: 12
        color: Qt.alpha(root.foreground, 0.08)

        TextInput {
            id: input

            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            color: root.foreground
            selectionColor: Qt.alpha(root.foreground, 0.3)
            selectedTextColor: root.foreground
            font.pixelSize: 15

            // O foco volta quando um group invisible é mostrado de novo.
            Component.onCompleted: forceActiveFocus()
            onEnabledChanged: {
                if (enabled)
                    forceActiveFocus();
            }

            Keys.onUpPressed: root.move(-1)
            Keys.onDownPressed: root.move(1)
            Keys.onReturnPressed: root.launch(root.selected)
            Keys.onEnterPressed: root.launch(root.selected)
            Keys.onEscapePressed: root.closeRequested()

            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                visible: input.text === "" && input.preeditText === ""
                text: "Buscar aplicativos"
                color: Qt.alpha(root.foreground, 0.5)
                font: input.font
            }
        }
    }

    ListView {
        id: list

        anchors.top: field.bottom
        anchors.topMargin: 8
        width: parent.width
        height: root.visibleRows * root.rowHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.results

        // Só o movimento do mouse escolhe: uma lista que aparece ou rola
        // debaixo de um mouse parado mantém a posição na janela.
        HoverHandler {
            id: hover

            // O mouse saiu ou foi coberto: a posição guardada não vale mais.
            onHoveredChanged: {
                if (!hovered)
                    root.pointer = null;
            }

            onPointChanged: {
                // "enabled": ao ser coberto, o handler ainda pode mandar um evento.
                if (!hovered || !root.enabled)
                    return;
                const at = point.scenePosition;
                const last = root.pointer;
                root.pointer = Qt.point(at.x, at.y);
                if (!last || (last.x === at.x && last.y === at.y))
                    return;
                // Da cena para o conteúdo, onde quer que o Qt ponha o handler.
                const inContent = list.contentItem.mapFromItem(null, at.x, at.y);
                const index = list.indexAt(inContent.x, inContent.y);
                if (index >= 0)
                    root.selected = index;
            }
        }

        delegate: Rectangle {
            id: row

            required property var modelData
            required property int index
            readonly property string iconSource: {
                const icon = modelData.icon;
                return icon.startsWith("/") ? "file://" + icon : Quickshell.iconPath(icon, true);
            }

            width: ListView.view.width
            height: root.rowHeight
            radius: 12
            color: index === root.selected ? Qt.alpha(root.foreground, 0.14) : "transparent"

            IconImage {
                id: image

                x: 8
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: 24
                source: row.iconSource
                asynchronous: true
            }

            // Sem ícone: um quadrado com a inicial.
            Rectangle {
                anchors.fill: image
                visible: row.iconSource === "" || image.status === Image.Error
                radius: 6
                color: Qt.alpha(root.foreground, 0.14)

                Text {
                    anchors.centerIn: parent
                    text: row.modelData.name.charAt(0).toUpperCase()
                    color: root.foreground
                    font.pixelSize: 13
                }
            }

            Text {
                anchors.left: image.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.name
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: root.foreground
                font.pixelSize: 15
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.launch(row.index)
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 10
            visible: root.results.length === 0
            text: "Nenhum aplicativo encontrado"
            color: Qt.alpha(root.foreground, 0.6)
            font.pixelSize: 15
        }
    }
}
