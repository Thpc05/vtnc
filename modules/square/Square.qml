import QtQuick
import "../../core"
import "../../core/face-schema.mjs" as FaceSchema

// The module: vtnc.square. A dumb widget — a square with text — that exists
// to prove the module/face split (decision 3.1/3.5) with the least possible
// code. No services: it names none because it needs none.
Item {
    id: root

    // Set by Page.qml's Loader once instantiated.
    property var widgetConfig: ({})

    readonly property string faceName: widgetConfig.face ?? PluginRegistry.defaultFaceOf("vtnc.square")
    readonly property string text: widgetConfig.text ?? "square"

    // Ver o comentario igual em widgets/clock/Clock.qml: o canal `options`
    // da decisao 3.4, entregue sem o module olhar o conteudo.
    readonly property var faceOptions: FaceSchema.resolveFaceOptions(
        PluginRegistry.optionSchemaOf("vtnc.square", root.faceName),
        FaceSchema.storedOptionsFor(root.widgetConfig, root.faceName),
        Theme.colors)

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
        faceLoader.setSource(PluginRegistry.resolvedFaceUrl("vtnc.square", root.faceName), {
            palette: Qt.binding(() => Theme.colors),
            text: Qt.binding(() => root.text),
            options: Qt.binding(() => root.faceOptions)
        });
    }

    Loader {
        id: faceLoader
        anchors.fill: parent
        Component.onCompleted: root.loadFace()
    }
}
