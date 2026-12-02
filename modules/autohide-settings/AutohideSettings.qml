import QtQuick
import "../../core"

// The module: vtnc.autohide-settings. The one global autohide knob the
// Settings Islands page needs, besides what each island's own
// vtnc.island-editor already shows (decision 12.4 — trigger distance is
// global, not per-island). Reads core/Config.qml directly and writes
// nothing itself — every edit becomes a CliRunner.run() call, same
// boundary as vtnc.island-editor (decision 6.3's exception).
Item {
    id: root

    property var widgetConfig: ({})

    readonly property string faceName: widgetConfig.face ?? PluginRegistry.defaultFaceOf("vtnc.autohide-settings")
    readonly property var autohide: Config.data.autohide ?? ({ distance: 2 })
    readonly property int distance: autohide.distance ?? 2

    function nudgeDistance(delta) {
        CliRunner.run(["autohide", "set", "distance", String(Math.max(0, distance + delta))]);
    }

    onFaceNameChanged: root.loadFace()

    // Qt.binding, nao o valor cru: as propriedades iniciais do setSource sao
    // atribuicoes, entao um valor direto congelaria a face no primeiro
    // quadro. Tudo o que o module publica (meta.json, `provides`) viaja assim.
    // O canal `palette` (0.526): o mapa token->cor do modo atual,
    // entregue a TODA face, do mesmo jeito que o canal `options`.
    //
    // Injetado, nunca importado. Uma face importa so QtQuick (3.5b) e
    // recebe tudo por propriedade — e, para um plugin de terceiro, um
    // `import` por URL absoluta duplicaria os singletons em vez de
    // compartilha-los. Entao a cor atravessa a fronteira como dado.
    //
    // O mapa INTEIRO, e nao os tokens que a face declarar: assim um
    // plugin de fora se pinta no tema do usuario sem declarar nada, e
    // nao ha como uma face esquecer um token e ficar sem cor so quando
    // alguem abre aquela tela.
    function loadFace() {
        faceLoader.setSource(PluginRegistry.resolvedFaceUrl("vtnc.autohide-settings", root.faceName), {
            palette: Qt.binding(() => Theme.colors),
            distance: Qt.binding(() => root.distance),
            nudgeDistance: Qt.binding(() => root.nudgeDistance)
        });
    }

    Loader {
        id: faceLoader
        anchors.fill: parent
        Component.onCompleted: root.loadFace()
    }
}
