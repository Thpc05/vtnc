import QtQuick
import "../../core"
import "../../core/config-shape.mjs" as Shape

// O module: vtnc.island-creator (0.521). O botao que faltava.
//
// Ate aqui a pagina Islands so sabia EDITAR islands que ja existiam, e com
// "islands": [] ela mostrava apenas o botao global de autohide. Criar uma
// island exigia abrir o config.json - a shell funcionava e nao se usava.
//
// Como todo o resto desta tela, ele nao cria nada por conta propria: chama
// a CLI, que e quem sabe (6.3).
Item {
    id: root

    property var widgetConfig: ({})

    readonly property string faceName: widgetConfig.face ?? PluginRegistry.defaultFaceOf("vtnc.island-creator")
    readonly property var islands: Config.data.islands ?? []
    readonly property int count: islands.length

    // Mostrado antes de criar, de proposito: o nome e endereco - e por ele
    // que a CLI e os keybinds do usuario chamam esta island depois.
    readonly property string nextName: Shape.nextIslandName(Config.data)

    function create() { CliRunner.run(["island", "create"]); }

    onFaceNameChanged: root.loadFace()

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
        faceLoader.setSource(PluginRegistry.resolvedFaceUrl("vtnc.island-creator", root.faceName), {
            palette: Qt.binding(() => Theme.colors),
            count: Qt.binding(() => root.count),
            nextName: Qt.binding(() => root.nextName),
            create: Qt.binding(() => root.create),
        });
    }

    Loader {
        id: faceLoader
        anchors.fill: parent
        Component.onCompleted: root.loadFace()
    }
}
