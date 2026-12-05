import QtQuick
import Quickshell
import "../core"
import "../services"
import "../core/shell-url.mjs" as ShellUrl
import "../core/widget-inputs.mjs" as Inputs

// A page: a reusable group of widget instances with its own grid (decision
// 1b.0 / 1b.3 / 6.1). The page owns the widget instances — swap which page
// an island wears and its widgets go with it.
//
// 0.512: this file no longer knows a single module by name. Until now it
// held a `switch` over every module the shell shipped, which is precisely
// why nothing outside the shell folder could ever be drawn. Now it asks
// the registry where the module's QML is and loads it from there.
//
// 0.513: e ela tambem liga e desliga os services. A decisao 5.2b sempre
// disse que "quem mantem a contagem de quem esta usando e a shell, nao o
// widget", mas o widget ainda chamava `acquire` por conta propria — o que
// so funcionava para os modules do vtnc, carregados por caminho relativo.
// Um module de terceiro que chame `acquire` liga um service numa COPIA do
// registro (decisao 4.14), e a shell nunca sabe. Entao a Page le o
// `services` do meta do module, liga o que ele pediu, e entrega as
// instancias por propriedade injetada — o unico canal que atravessa a
// fronteira do plugin.
Item {
    id: root

    required property var pageConfig // { grid: {cols, rows}, widgets: [{module, face, cell:{x,y,w,h}}] }
    required property real cellPx

    // 0.532: so para a pagina Services poder dizer QUEM segura cada
    // service. Nao participa de decisao nenhuma, e por isso tem padrao:
    // uma Page sem nome continua ligando e desligando services igual.
    property string pageName: ""

    // 0.534: em que island esta page esta vestida AGORA, para os
    // marcadores de contexto de uma acao. Vazio quando nao ha island —
    // a Settings e o caso —, e ai um comando que pede {island} se recusa
    // a disparar, em vez de mandar "{island}" cru para a CLI.
    property string islandName: ""

    readonly property var actionContext: ({ island: root.islandName, page: root.pageName })

    Repeater {
        model: root.pageConfig.widgets ?? []

        // 0.533: o widget passou a ter uma CASCA, e nao e arrumacao.
        // A acao de clique (3b.1) tem de viver fora da face: uma face
        // importa so QtQuick e nao alcanca o CliRunner (3.5b), e uma
        // face de terceiro que alcancasse estaria rodando comando da CLI
        // por conta propria. Entao quem ouve o toque e a Page, e a face
        // continua sendo so desenho.
        delegate: Item {
            id: widgetSlot
            required property var modelData

            x: (modelData.cell?.x ?? 0) * root.cellPx
            y: (modelData.cell?.y ?? 0) * root.cellPx
            width: (modelData.cell?.w ?? 1) * root.cellPx
            height: (modelData.cell?.h ?? 1) * root.cellPx

            readonly property var moduleMeta:
                PluginRegistry.catalog ? PluginRegistry.moduleMeta(modelData.module) : null

            function inputFor(kind) {
                return Inputs.resolveInput(widgetSlot.moduleMeta, widgetSlot.modelData, kind);
            }

            function fire(kind) {
                const input = widgetSlot.inputFor(kind);
                if (input.problem) {
                    // Um aviso por DISPARO, e nao por quadro: a config
                    // esta errada e o usuario acabou de descobrir que o
                    // clique nao faz nada — e esta e a unica linha que
                    // vai dizer por que.
                    console.warn("vtnc:", modelData.module, kind, "—", input.problem);
                    return;
                }
                if (!input.command || input.command.length === 0) return;
                const ready = Inputs.commandToRun(input, root.actionContext);
                if (ready.problem) {
                    console.warn("vtnc:", modelData.module, kind, "—", ready.problem);
                    return;
                }
                CliRunner.run(ready.args);
            }

            // ATRAS da face, de proposito. Um botao dentro da face
            // continua recebendo o clique dele; a acao do widget pega o
            // que sobrar. O contrario — a casca na frente — faria toda
            // face interativa parar de funcionar no dia em que alguem
            // configurasse um clique.
            MouseArea {
                anchors.fill: parent
                z: -1
                enabled: Inputs.wouldAct(widgetSlot.inputFor("click"))
                         || Inputs.wouldAct(widgetSlot.inputFor("rightClick"))
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                // `mouse` pode vir nulo quando o sinal e emitido de um
                // teste, que nao consegue construir um QQuickMouseEvent.
                // Sem botao, e o esquerdo — e o mapeamento em si vive em
                // kindOfButton, onde da para prova-lo.
                onClicked: (mouse) => widgetSlot.fire(
                    Inputs.kindOfButton(mouse ? mouse.button : Qt.LeftButton, Qt.RightButton))
            }

            // Scroll e hover vao como Handler, e nao como MouseArea: um
            // MouseArea com hover ligado ja captura o mouse e cobriria a
            // face inteira, que e exatamente o que a casca nao pode
            // fazer.
            WheelHandler {
                enabled: Inputs.wouldAct(widgetSlot.inputFor("scroll"))
                onWheel: widgetSlot.fire("scroll")
            }

            HoverHandler {
                enabled: Inputs.wouldAct(widgetSlot.inputFor("hover"))
                onHoveredChanged: if (hovered) widgetSlot.fire("hover")
            }

        Loader {
            id: widgetLoader
            anchors.fill: parent

            readonly property var modelData: widgetSlot.modelData

            // The registry is rebuilt whenever a plugin folder is scanned,
            // so this is a binding on the catalog, not a one-off read: a
            // module that was missing a moment ago starts drawing by
            // itself once its plugin loads.
            readonly property string moduleUrl:
                PluginRegistry.catalog ? PluginRegistry.moduleUrl(modelData.module) : ""

            // O que o meta do module declara que ele usa. Lista vazia
            // enquanto o module nao esta no catalogo, que e o mesmo quadro
            // em que ele nao desenha.
            //
            // Existe como FUNCAO alem de binding, e isso custou um render:
            // `onModuleUrlChanged` dispara antes de o QML reavaliar o
            // binding abaixo, e ler a propriedade dentro do handler NAO
            // forca a reavaliacao - vem o valor velho. O `load()` leu `[]`,
            // nao injetou `services`, e o widget de terceiro desenhou
            // dizendo "SEM SERVICE" sem uma linha de erro em lugar nenhum.
            // Quem decide no momento do load pergunta ao registro; quem so
            // reage a mudanca usa o binding.
            function wantedNow() {
                return PluginRegistry.catalog ? PluginRegistry.servicesOf(modelData.module) : [];
            }

            readonly property var wantedServices: widgetLoader.wantedNow()

            // O que este widget de fato ligou. Guardado separado do que ele
            // QUER porque o release tem de desfazer exatamente o que o
            // acquire fez: se a lista mudar (o module mudou, ou o plugin
            // dele acabou de carregar), largar a lista nova deixaria o
            // service antigo ligado para sempre.
            property var heldServices: []

            // As instancias, pelo nome completo com que o meta as pediu:
            // services["<plugin>.<service>"]. (Sem exemplo real de
            // proposito: ha um teste de camada 1 que reprova este arquivo
            // se ele nomear um module ou service que existe — foi uma
            // lista escrita a mao aqui dentro que impediu qualquer plugin
            // de desenhar ate a 0.512.)
            // Le `ServiceRegistry.instances` dentro do get(), e e isso que
            // faz o binding reagir quando o service liga — o widget que
            // pediu nao precisa esperar nada.
            readonly property var services: {
                const out = {};
                for (const name of widgetLoader.wantedServices)
                    out[name] = ServiceRegistry.get(name);
                return out;
            }

            function syncServices() {
                const wanted = widgetLoader.wantedNow();
                const held = widgetLoader.heldServices;
                const holder = (root.pageName === "" ? "?" : root.pageName)
                    + " · " + modelData.module;
                for (const name of held)
                    if (!wanted.includes(name)) ServiceRegistry.release(name, holder);
                for (const name of wanted)
                    if (!held.includes(name)) ServiceRegistry.acquire(name, holder);
                widgetLoader.heldServices = wanted.slice();
            }

            function dropServices() {
                const holder = (root.pageName === "" ? "?" : root.pageName)
                    + " · " + modelData.module;
                for (const name of widgetLoader.heldServices) ServiceRegistry.release(name, holder);
                widgetLoader.heldServices = [];
            }

            onWantedServicesChanged: widgetLoader.syncServices()
            onModuleUrlChanged: widgetLoader.load()

            Component.onCompleted: {
                widgetLoader.syncServices();
                widgetLoader.load();
            }

            // Sai de cena, desliga: e aqui que "ligado so enquanto algum
            // widget visivel precisa" (5.2) se cumpre de verdade.
            Component.onDestruction: widgetLoader.dropServices()

            function load() {
                if (widgetLoader.moduleUrl === "") {
                    widgetLoader.source = "";
                    return;
                }
                const props = { widgetConfig: Qt.binding(() => widgetLoader.modelData) };
                // `services` so e injetado em quem declarou algum: injetar
                // numa propriedade que o module nao tem e um aviso do QML
                // por widget na tela, e obrigaria todo module sem service
                // (a Settings inteira) a declarar uma propriedade que nao
                // usa. Quem declara service no meta declara a propriedade.
                if (widgetLoader.wantedNow().length > 0)
                    props.services = Qt.binding(() => widgetLoader.services);
                widgetLoader.setSource(
                    ShellUrl.loadableUrl(widgetLoader.moduleUrl, Quickshell.shellDir, "../"), props);
            }
        }
        }
    }
}
