import QtQuick
import Quickshell
import "../../page"

// O último centímetro da 0.533: um clique no WIDGET chega ao
// config.json pela CLI de verdade.
//
// Monta uma Page inteira, como a island monta, e caminha a árvore até o
// MouseArea que a casca do widget pôs atrás da face — o mesmo caminho
// que o dedo do usuário faz. Sem injeção de input: o ydotool passa pelo
// uinput do kernel, que não é escopado a um compositor e vazaria para a
// sessão real do Theo.
//
// A cadeia coberta é inteira: MouseArea -> fire() -> resolveInput ->
// CliRunner -> cli/vtnc -> config.json.
Item {
    id: harness
    width: 800
    height: 400

    Page {
        id: page
        anchors.fill: parent
        pageName: "demo"
        // 0.534: a island em que esta page está vestida. É o que um
        // {island} no comando vira na hora do disparo.
        islandName: "a-island-de-teste"
        cellPx: 20
        pageConfig: ({
            grid: { cols: 40, rows: 20 },
            widgets: [
                // Um comando livre (3b.2): cria uma island chamada
                // "nascida-do-clique". Escolhido porque deixa marca no
                // config.json que nenhum outro caminho deixaria.
                { module: "vtnc.square", text: "A", cell: { x: 0, y: 0, w: 4, h: 4 },
                  inputs: { click: { command: "island nascida-do-clique create" } } },
                // Sem inputs: clicar nele não pode fazer nada.
                { module: "vtnc.square", text: "B", cell: { x: 6, y: 0, w: 4, h: 4 } },
                // Botão direito, para provar que os dois botões não se
                // confundem.
                { module: "vtnc.square", text: "C", cell: { x: 12, y: 0, w: 4, h: 4 },
                  inputs: { rightClick: { command: "island do-botao-direito create" } } },
                // 0.534: o marcador tem de virar o nome da island.
                { module: "vtnc.square", text: "D", cell: { x: 18, y: 0, w: 4, h: 4 },
                  inputs: { click: { command: "island {island} create" } } },
                // E um marcador que não existe não pode disparar nada.
                { module: "vtnc.square", text: "E", cell: { x: 24, y: 0, w: 4, h: 4 },
                  inputs: { click: { command: "island {monitor} create" } } },
            ],
        })
    }

    // A casca é um Item com um MouseArea em z:-1; a face vive num Loader
    // irmão. Procura pelo slot cujo widgetConfig tem o texto pedido.
    function slotWithText(node, text) {
        if (node.modelData !== undefined && node.modelData !== null
            && node.modelData.text === text && node.inputFor !== undefined)
            return node;
        for (const child of node.children ?? []) {
            const found = harness.slotWithText(child, text);
            if (found) return found;
        }
        return null;
    }

    function mouseAreaIn(node) {
        if (node.acceptedButtons !== undefined && node.onClicked !== undefined) return node;
        for (const child of node.children ?? []) {
            const found = harness.mouseAreaIn(child);
            if (found) return found;
        }
        return null;
    }

    function report(tag, value) {
        console.log("WIDGETCLICK: " + tag + " " + value);
    }

    Timer {
        id: esperaAEscrita
        interval: 2500
        onTriggered: Qt.quit()
    }

    Timer {
        running: true
        interval: 1200
        onTriggered: {
            const a = harness.slotWithText(page, "A");
            const b = harness.slotWithText(page, "B");
            const c = harness.slotWithText(page, "C");

            harness.report("achou-os-tres", (a !== null) + "/" + (b !== null) + "/" + (c !== null));
            if (!a || !b || !c) { Qt.callLater(() => Qt.quit()); return; }

            // O que a resolução diz ANTES de clicar, para o teste poder
            // separar "a casca não disparou" de "a CLI não escreveu".
            harness.report("A-resolve", a.inputFor("click").source
                + " " + JSON.stringify(a.inputFor("click").command));
            harness.report("B-resolve", b.inputFor("click").source
                + " disponivel=" + b.inputFor("click").available);

            const areaA = harness.mouseAreaIn(a);
            const areaB = harness.mouseAreaIn(b);
            const areaC = harness.mouseAreaIn(c);
            harness.report("A-tem-casca", areaA !== null);
            // B não configurou nada: a casca existe mas tem de estar
            // DESLIGADA, senão ela engoliria cliques da face à toa.
            harness.report("B-casca-ligada", areaB !== null ? areaB.enabled : "sem casca");
            harness.report("A-casca-ligada", areaA !== null ? areaA.enabled : "sem casca");

            // `clicked(null)`: um QQuickMouseEvent não se constrói em
            // QML, então o sinal não carrega botão. Sem botão a casca
            // trata como esquerdo — e o mapeamento esquerdo/direito é
            // provado no teste de unidade, em kindOfButton.
            areaA.clicked(null);
            harness.report("A-clicado", "sim");

            if (areaB) { areaB.clicked(null); }
            harness.report("B-clicado", "sim");

            // No C só o botão direito tem ação, então um clique sem
            // botão (= esquerdo) não pode disparar nada.
            areaC.clicked(null);
            harness.report("C-esquerdo", "sim");
            // E o caminho do direito, chamado pelo nome da entrada.
            c.fire("rightClick");
            harness.report("C-direito", "sim");

            const d = harness.slotWithText(page, "D");
            const e = harness.slotWithText(page, "E");
            // O comando resolvido guarda o marcador COMO ESCRITO: e o
            // que a Settings mostra. So o disparo expande.
            harness.report("D-resolve", JSON.stringify(d.inputFor("click").command));
            harness.mouseAreaIn(d).clicked(null);
            harness.mouseAreaIn(e).clicked(null);
            harness.report("D-e-E-clicados", "sim");

            // A CLI é um processo separado: sair agora mataria a
            // escrita antes de ela chegar ao disco, e o teste culparia
            // a casca por um erro de cronômetro.
            esperaAEscrita.start();
        }
    }
}
