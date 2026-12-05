import QtQuick
import "../../core"

// O module: vtnc.about-view. A unica pagina que e so texto.
//
// O que ela mostra nao e enfeite: sao os CAMINHOS. A 6.5 separa config
// (o que o usuario pode abrir e editar) de estado (o que a shell opera),
// e quem for mexer a mao precisa saber qual pasta e qual. Sem isto, a
// unica forma de descobrir e ler o codigo.
//
// A versao vem do manifesto da propria shell, e nao de uma constante
// escrita aqui: duas fontes para o mesmo numero divergem na primeira vez
// que alguem esquece de atualizar uma delas.
Item {
    id: root

    property var widgetConfig: ({})

    readonly property string faceName: widgetConfig.face ?? PluginRegistry.defaultFaceOf("vtnc.about-view")

    readonly property var _self: (PluginRegistry.catalog?.plugins ?? []).find((p) => p.id === "vtnc") ?? null
    readonly property string version: root._self ? root._self.version : "?"
    readonly property int pluginApi: root._self ? root._self.pluginApi : 0

    readonly property var paths: ({
        config: Paths.configFile,
        state: Paths.stateDir,
        plugins: Paths.pluginDir
    })

    onFaceNameChanged: root.loadFace()

    function loadFace() {
        faceLoader.setSource(PluginRegistry.resolvedFaceUrl("vtnc.about-view", root.faceName), {
            palette: Qt.binding(() => Theme.colors),
            version: Qt.binding(() => root.version),
            pluginApi: Qt.binding(() => root.pluginApi),
            paths: Qt.binding(() => root.paths)
        });
    }

    Loader {
        id: faceLoader
        anchors.fill: parent
        Component.onCompleted: root.loadFace()
    }
}
