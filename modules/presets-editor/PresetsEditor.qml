import QtQuick
import "../../core"
import "../../core/presets.mjs" as PresetsJs

// O module: vtnc.presets-editor. A pagina de Presets — o UNICO lugar da
// shell com botao de salvar (6.3); em toda outra pagina ha Revert.
//
// Como todo editor, nao escreve nada: cada acao vira uma chamada ao
// cli/vtnc de verdade. Ele le do singleton `Presets`, que guarda a ultima
// resposta da CLI, e manda recarregar depois de cada mudanca.
Item {
    id: root

    property var widgetConfig: ({})

    readonly property string faceName: widgetConfig.face ?? PluginRegistry.defaultFaceOf("vtnc.presets-editor")

    readonly property var presets: Presets.presets
    readonly property var parts: Presets.parts
    readonly property var applied: Presets.applied
    readonly property bool loaded: Presets.loaded

    // Hoje isto e sempre verdadeiro, e a tela precisa dizer por que em
    // vez de so mostrar uma lista vazia: os presets de fabrica serao
    // criados pelo Theo depois que a shell estiver estilizada (20.9).
    readonly property bool factoryDirEmpty: {
        for (const entry of root.presets) if (entry.factory) return false;
        return true;
    }

    function nameProblem(name) {
        return PresetsJs.validatePresetName(name) ?? "";
    }

    function save(name, chosenParts) {
        CliRunner.run(["preset", name, "save", JSON.stringify(chosenParts)]);
        reload.restart();
    }

    function apply(name) {
        CliRunner.run(["preset", name, "apply"]);
        reload.restart();
    }

    function remove(name) {
        CliRunner.run(["preset", name, "delete"]);
        reload.restart();
    }

    // A CLI e outro processo: perguntar no mesmo instante em que se manda
    // leria o estado de ANTES. O atraso nao e cosmetico, e o que faz a
    // lista mostrar o que acabou de acontecer.
    Timer {
        id: reload
        interval: 250
        onTriggered: Presets.refresh()
    }

    onFaceNameChanged: root.loadFace()

    function loadFace() {
        faceLoader.setSource(PluginRegistry.resolvedFaceUrl("vtnc.presets-editor", root.faceName), {
            palette: Qt.binding(() => Theme.colors),
            presets: Qt.binding(() => root.presets),
            parts: Qt.binding(() => root.parts),
            applied: Qt.binding(() => root.applied),
            loaded: Qt.binding(() => root.loaded),
            factoryDirEmpty: Qt.binding(() => root.factoryDirEmpty),
            save: Qt.binding(() => root.save),
            apply: Qt.binding(() => root.apply),
            remove: Qt.binding(() => root.remove),
            nameProblem: Qt.binding(() => root.nameProblem)
        });
    }

    Loader {
        id: faceLoader
        anchors.fill: parent
        Component.onCompleted: root.loadFace()
    }
}
