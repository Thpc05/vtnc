import QtQuick
import "../../core"

// O module: vtnc.dependencies-view. A pagina Dependencies (5.4).
//
// LEMBRETE, nao portao. A 5.4 original mandava recusar a config quando
// faltasse algo; o Theo substituiu isso em 2026-12-04 — faltar
// dependencia nao impede nada, e a pagina diz isso em voz alta, para
// ninguem ler um "missing" vermelho e achar que a shell parou.
//
// Nao escreve nada, nunca: e a unica pagina da Settings que so le.
Item {
    id: root

    property var widgetConfig: ({})

    readonly property string faceName: widgetConfig.face ?? PluginRegistry.defaultFaceOf("vtnc.dependencies-view")

    // Tudo vem do singleton `Dependencies`, e nao daqui: a ALTURA da
    // pagina depende de quantos itens ha e de qual esta aberto, e a
    // pagina precisa saber disso antes de montar o widget (20.6).
    readonly property var dependencies: Dependencies.items
    readonly property string summary: Dependencies.summary
    readonly property bool loaded: Dependencies.loaded
    readonly property string expanded: Dependencies.expanded

    function toggle(name) {
        Dependencies.toggle(name);
    }

    function recheck() {
        Dependencies.refresh();
    }

    onFaceNameChanged: root.loadFace()

    function loadFace() {
        faceLoader.setSource(PluginRegistry.resolvedFaceUrl("vtnc.dependencies-view", root.faceName), {
            palette: Qt.binding(() => Theme.colors),
            dependencies: Qt.binding(() => root.dependencies),
            summary: Qt.binding(() => root.summary),
            loaded: Qt.binding(() => root.loaded),
            expanded: Qt.binding(() => root.expanded),
            toggle: Qt.binding(() => root.toggle),
            recheck: Qt.binding(() => root.recheck)
        });
    }

    Loader {
        id: faceLoader
        anchors.fill: parent
        Component.onCompleted: root.loadFace()
    }

}
