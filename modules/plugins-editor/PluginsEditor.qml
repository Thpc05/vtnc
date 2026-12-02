import QtQuick
import "../../core"

// A página Plugins (0.517): o que está instalado, e o que o banco oferece.
//
// Esta tela é MERAMENTE VISUAL — pedido do Theo, e o cumprimento literal
// da 6.3. Nenhuma ação aqui faz alguma coisa por conta própria: habilitar,
// remover, buscar o banco e instalar são quatro chamadas à CLI, as mesmas
// quatro que alguém digitaria no terminal. Se a CLI não soubesse fazer,
// esta tela não poderia.
//
// E a invariante da 0.517: a shell não abre socket. O que esta tela mostra
// do banco vem da cópia local que `vtnc bank refresh` deixou em disco. O
// botão de atualizar não baixa nada — ele pede à CLI que baixe.
Item {
    id: root

    property var widgetConfig: ({})

    readonly property string faceName: widgetConfig.face ?? PluginRegistry.defaultFaceOf("vtnc.plugins-editor")
    readonly property string builtinId: "vtnc"

    // ------------------------------------------------- o que está instalado
    readonly property var installed: PluginRegistry.catalog ? PluginRegistry.plugins() : []

    function isInstalled(id) {
        return root.installed.some((plugin) => plugin.id === id);
    }

    // ------------------------------------------------- o que o banco oferece
    readonly property var offered: BankIndex.entries
    readonly property var bankProblems: BankIndex.problems
    readonly property bool bankDownloaded: BankIndex.downloaded

    function previewUrlOf(entry) {
        return BankIndex.previewUrl(entry);
    }

    // ------------------------------------------------------------ as ações
    //
    // `install` passa `--yes` porque a tela JÁ mostrou o que o plugin
    // declara (4.5): as capacidades estão no cartão, acima do botão. A
    // CLI exige que alguém tenha perguntado; aqui quem perguntou foi a
    // tela.
    function refreshBank() { CliRunner.run(["bank", "refresh"]); }
    function install(id) { CliRunner.run(["bank", id, "install", "--yes"]); }

    function setEnabled(id, enabled) {
        if (id === root.builtinId) return;
        CliRunner.run(["plugin", id, "set", "enabled", enabled ? "true" : "false"]);
    }

    function remove(id) {
        if (id === root.builtinId) return;
        CliRunner.run(["plugin", id, "delete"]);
    }

    readonly property string faceUrl:
        PluginRegistry.catalog ? PluginRegistry.resolvedFaceUrl("vtnc.plugins-editor", root.faceName) : ""

    onFaceUrlChanged: root.loadFace()
    Component.onCompleted: root.loadFace()

    function loadFace() {
        if (root.faceUrl === "") return;
        faceLoader.setSource(root.faceUrl, {
            // O canal `palette` (0.526) — ver o comentario igual nos
            // outros modules. Injetado, nunca importado.
            palette: Qt.binding(() => Theme.colors),
            installed: Qt.binding(() => root.installed),
            offered: Qt.binding(() => root.offered),
            bankProblems: Qt.binding(() => root.bankProblems),
            bankDownloaded: Qt.binding(() => root.bankDownloaded),
            previewUrlOf: Qt.binding(() => root.previewUrlOf),
            isInstalled: Qt.binding(() => root.isInstalled),
            refreshBank: Qt.binding(() => root.refreshBank),
            install: Qt.binding(() => root.install),
            setEnabled: Qt.binding(() => root.setEnabled),
            remove: Qt.binding(() => root.remove),
            builtinId: Qt.binding(() => root.builtinId),
        });
    }

    Loader { id: faceLoader; anchors.fill: parent }
}
