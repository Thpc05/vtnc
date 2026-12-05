import QtQuick
import "../../core"
import "../../services"

// O module: vtnc.services-view. A pagina Services (bloco 5).
//
// Le o ServiceRegistry DIRETO, e nao pela CLI.
//
// A 6.3 manda a Settings nao ter logica propria e chamar a CLI, e isso
// vale para ESCREVER config. Aqui nao ha config nenhuma: quem esta
// ligado e estado vivo da shell, e a propria shell e a fonte. O
// `vtnc service list` existe para um TERMINAL perguntar, e por baixo ele
// pergunta a shell por IPC — entao esta tela, que roda dentro da shell,
// pedir a CLI seria a shell perguntando a si mesma pela rua.
//
// Isto so e possivel porque este module e do vtnc e carrega por caminho
// relativo. Um module de terceiro veria uma COPIA do registro, com a
// propria contagem (4.14), e para ele a CLI seria mesmo o unico caminho.
//
// Ler direto tem um ganho que a volta pela CLI nao dava: a lista e um
// BINDING, entao ela acompanha sozinha. Trocar a page de uma island
// desliga services, e esta tela mostra isso acontecendo, sem retrato
// nem botao de atualizar.
Item {
    id: root

    property var widgetConfig: ({})

    readonly property string faceName: widgetConfig.face ?? PluginRegistry.defaultFaceOf("vtnc.services-view")

    // Depende de `instances` e `heldBy` para o QML saber que esta lista
    // precisa ser refeita quando um service liga ou troca de dono:
    // `list()` le os dois por dentro, mas uma chamada de funcao nao
    // registra dependencia nenhuma — foi exatamente assim que o widget
    // de terceiro desenhou "SEM SERVICE" na 0.513.
    readonly property var services: (ServiceRegistry.instances, ServiceRegistry.heldBy,
                                     PluginRegistry.catalog ? ServiceRegistry.list() : [])

    onFaceNameChanged: root.loadFace()

    function loadFace() {
        faceLoader.setSource(PluginRegistry.resolvedFaceUrl("vtnc.services-view", root.faceName), {
            palette: Qt.binding(() => Theme.colors),
            services: Qt.binding(() => root.services)
        });
    }

    Loader {
        id: faceLoader
        anchors.fill: parent
        Component.onCompleted: root.loadFace()
    }
}
