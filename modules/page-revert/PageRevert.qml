import QtQuick
import "../../core"
import "../../core/presets.mjs" as PresetsJs

// O module: vtnc.page-revert. O Revert que a 6.3 pede em toda pagina que
// nao e a de Presets.
//
// Por que ele nao e um "desfazer": a Settings nao tem logica propria e a
// CLI escreve direto no config.json (4b.4), entao todo clique ja e
// permanente e nao existe edicao nao salva para descartar. Revert volta
// ao ULTIMO PRESET APLICADO, e so a fatia desta pagina.
Item {
    id: root

    property var widgetConfig: ({})

    readonly property string faceName: widgetConfig.face ?? PluginRegistry.defaultFaceOf("vtnc.page-revert")
    readonly property string pageName: widgetConfig.pageName ?? ""
    readonly property string slice: PresetsJs.sliceOfPage(root.pageName) ?? ""

    readonly property string presetName: Presets.applied.name ?? ""
    readonly property string problem: Presets.revertProblem(root.pageName)

    function revert() {
        if (root.problem !== "") return;
        CliRunner.run(["preset", "revert", root.slice]);
        reload.restart();
    }

    Timer {
        id: reload
        interval: 250
        onTriggered: Presets.refresh()
    }

    onFaceNameChanged: root.loadFace()

    function loadFace() {
        faceLoader.setSource(PluginRegistry.resolvedFaceUrl("vtnc.page-revert", root.faceName), {
            palette: Qt.binding(() => Theme.colors),
            pageName: Qt.binding(() => root.pageName),
            presetName: Qt.binding(() => root.presetName),
            problem: Qt.binding(() => root.problem),
            revert: Qt.binding(() => root.revert)
        });
    }

    Loader {
        id: faceLoader
        anchors.fill: parent
        Component.onCompleted: root.loadFace()
    }
}
