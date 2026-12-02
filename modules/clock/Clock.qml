import QtQuick
import "../../core"
import "../../core/face-schema.mjs" as FaceSchema

// The module: vtnc.clock. Consumes the clock service (decision 5.2b) and
// wears one of its faces, chosen only by config (decision 3.1/3.5).
//
// 0.509: which faces exist is no longer written here. The module asks the
// registry for the QML path of the face it was asked to wear, and the
// registry derives that from each face's own meta.json — so adding a face
// to this module is adding a folder with a meta, and this file never
// changes. The one thing the module still owns is what it hands the face,
// and that is published in meta.json's `provides` (decision 3.5b).
//
// 0.513: e ele nao liga mais o service. Este arquivo importava
// ../../services e chamava acquire/release; agora ele declara "vtnc.clock"
// no meta e RECEBE a instancia pronta em `services`, que a Page injeta.
// A diferenca nao e de gosto: por este caminho um module de terceiro faz
// exatamente o mesmo, e por aquele nao fazia (decisao 4.14).
Item {
    id: root

    // Set by Page.qml's Loader once instantiated.
    property var widgetConfig: ({})

    // Injetado pela Page: { "<plugin>.<service>": instancia }, com o que o
    // meta deste module declarou em `services`. Pode chegar vazio por um
    // quadro, antes do service ligar — e por isso que tudo que depende
    // dele e binding, nao leitura em onCompleted.
    property var services: ({})

    readonly property string faceName: widgetConfig.face ?? PluginRegistry.defaultFaceOf("vtnc.clock")
    readonly property string time: {
        const clock = root.services["vtnc.clock"];
        return clock ? clock.time : "";
    }

    // O canal `options` (decisao 3.4): os valores que ESTE face declarou,
    // resolvidos contra os padroes dele e com os papeis de cor ja virados
    // cor. O module nao sabe o que sao essas opcoes nem as interpreta — ele
    // so entrega. Nao entra no `provides` do meta porque e canal do vtnc,
    // dado a toda face, e nao algo que este module inventou.
    readonly property var faceOptions: FaceSchema.resolveFaceOptions(
        PluginRegistry.optionSchemaOf("vtnc.clock", root.faceName),
        FaceSchema.storedOptionsFor(root.widgetConfig, root.faceName),
        Theme.colors)

    onFaceNameChanged: root.loadFace()

    // Qt.binding, and not the plain value: setSource's initial properties
    // are assignments, so `time: root.time` would freeze the clock at
    // whatever second the face happened to load. Everything the module
    // publishes travels this way.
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
        faceLoader.setSource(PluginRegistry.resolvedFaceUrl("vtnc.clock", root.faceName), {
            palette: Qt.binding(() => Theme.colors),
            time: Qt.binding(() => root.time),
            options: Qt.binding(() => root.faceOptions)
        });
    }

    Loader {
        id: faceLoader
        anchors.fill: parent
        Component.onCompleted: root.loadFace()
    }
}
