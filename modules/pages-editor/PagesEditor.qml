import QtQuick
import "../../core"
import "../../core/face-schema.mjs" as FaceSchema
import "../../core/widget-inputs.mjs" as Inputs

// O module: vtnc.pages-editor. A pagina Pages da Settings (0.508).
//
// Decisao 8.2: o widget so existe dentro de uma page, e e aqui que ele se
// edita. Decisao 6.1: as instancias pertencem a page, entao mexer numa page
// muda TODAS as islands que a usam, ao vivo - isso e intencional, nao efeito
// colateral, e e por isso que nao ha nada aqui tentando isolar uma island da
// outra.
//
// Le Config diretamente e nao escreve nada por conta propria: toda edicao
// vira uma chamada da CLI por CliRunner (decisao 6.3).
Item {
    id: root

    property var widgetConfig: ({})

    readonly property string faceName: widgetConfig.face ?? PluginRegistry.defaultFaceOf("vtnc.pages-editor")
    readonly property var pages: Config.data.pages ?? ({})
    readonly property var pageNames: Object.keys(root.pages).sort()

    // A escolha EXPLICITA do usuario, e so ela. Vazio quer dizer "nao
    // escolhi nada ainda", nao "nenhuma page".
    property string chosenPage: ""

    // A page que o editor esta de fato mostrando. E uma ligacao, nao estado
    // montado no Component.onCompleted: quando o editor nasce, o Config
    // ainda pode nao ter lido o arquivo, e qualquer inicializacao imperativa
    // aqui corre cedo demais e deixa o editor preso no vazio (foi o que o
    // settings-pages-click-path.sh pegou). Como ligacao, ela tambem resolve
    // de graca o caso da page aberta ser apagada: some da config, e o editor
    // cai na primeira que sobrou no mesmo quadro.
    readonly property string selectedPage: (root.chosenPage !== "" && root.pages[root.chosenPage])
        ? root.chosenPage
        : (root.pageNames.length > 0 ? root.pageNames[0] : "")

    readonly property var selected: root.pages[root.selectedPage] ?? null
    // A lista de widgets que as mutacoes enxergam. Normalmente e a do
    // arquivo; enquanto uma escrita esta a caminho, e a que acabou de ser
    // escrita.
    //
    // ISTO CONSERTA UM DEFEITO ANTERIOR A 0.516, que a tela propria de uma
    // face tornou comum. Toda mutacao daqui (acrescentar, remover, trocar
    // face, mexer celula, mudar opcao) le a lista, muda um item e reescreve
    // a lista INTEIRA pela CLI. A volta pelo arquivo nao e instantanea - a
    // CLI grava e o FileView da shell avisa depois - entao duas mutacoes
    // dentro desse intervalo liam o mesmo retrato velho e a segunda
    // apagava a primeira.
    //
    // Clicando a mao isso quase nunca aparece: ninguem clica mais rapido
    // que a ida e volta. Uma tela propria, sim: um botao dela pode mexer em
    // duas opcoes de uma vez, e e perfeitamente normal que mexa.
    readonly property var liveWidgets: (root.selected ? root.selected.widgets : []) ?? []
    readonly property var selectedWidgets: root.pendingWidgets ?? root.liveWidgets
    property var pendingWidgets: null
    // O que da para acrescentar vem do catalogo varrido (0.512): cada
    // module diz de si mesmo se e placeable e com que celula padrao,
    // entao um module de plugin de terceiro aparece aqui sozinho.
    readonly property var catalog:
        PluginRegistry.catalog ? PluginRegistry.placeableModules() : []

    function selectPage(name) {
        root.chosenPage = name;
    }

    function createPage(name) {
        const trimmed = (name ?? "").trim();
        if (trimmed === "") return;
        CliRunner.run(["page", trimmed, "create"]);
        root.chosenPage = trimmed;
    }

    function deletePage(name) {
        CliRunner.run(["page", name, "delete"]);
    }

    function writeWidgets(nextWidgets) {
        if (root.selectedPage === "") return;
        root.pendingWidgets = nextWidgets;
        pendingGuard.restart();
        CliRunner.run(["page", root.selectedPage, "set", "widgets", JSON.stringify(nextWidgets)]);
    }

    // O pendente so sai quando o arquivo concorda com ele - e nao a cada
    // mudanca da config, porque uma mudanca vinda de outra fonte chegaria
    // antes da nossa e nos devolveria ao retrato velho.
    Connections {
        target: Config
        function onDataChanged() {
            if (root.pendingWidgets === null) return;
            if (JSON.stringify(root.liveWidgets) === JSON.stringify(root.pendingWidgets))
                root.pendingWidgets = null;
        }
    }

    // E a rede de seguranca: se a escrita falhar, o pendente ficaria para
    // sempre mostrando uma mudanca que nao esta no disco. Depois deste
    // tempo o editor volta a mostrar a verdade, qualquer que ela seja.
    Timer {
        id: pendingGuard
        interval: 2000
        onTriggered: root.pendingWidgets = null
    }

    onSelectedPageChanged: root.pendingWidgets = null

    function setGrid(cols, rows) {
        if (root.selectedPage === "") return;
        CliRunner.run(["page", root.selectedPage, "set", "grid",
                       JSON.stringify({ cols: Math.max(1, cols), rows: Math.max(1, rows) })]);
    }

    function nudgeGrid(axis, delta) {
        const grid = (root.selected ? root.selected.grid : null) ?? { cols: 10, rows: 4 };
        const cols = axis === "cols" ? (grid.cols ?? 10) + delta : (grid.cols ?? 10);
        const rows = axis === "rows" ? (grid.rows ?? 4) + delta : (grid.rows ?? 4);
        root.setGrid(cols, rows);
    }

    // O module novo nasce no canto com o tamanho que o catalogo sugere. Sem um
    // padrao o widget nasceria 0x0, invisivel, e o usuario acharia que o
    // botao nao fez nada.
    function addWidget(module) {
        const entry = root.catalog.find((candidate) => candidate.module === module);
        if (!entry) return;
        const next = root.selectedWidgets.slice();
        next.push({
            module: module,
            cell: { x: 0, y: 0, w: entry.defaultCell.w, h: entry.defaultCell.h },
        });
        root.writeWidgets(next);
    }

    function removeWidget(index) {
        const next = root.selectedWidgets.slice();
        next.splice(index, 1);
        root.writeWidgets(next);
    }

    // As faces que aquele module tem, do registro (0.509). O editor nao
    // conhece face nenhum pelo nome: ele pergunta.
    function facesOf(module) {
        return PluginRegistry.facesOf(module);
    }

    // Qual face uma instancia esta vestindo de fato. Sem `face` na
    // config ela veste o padrao do module, e e esse que o chip tem de
    // mostrar aceso - senao o usuario ve "nenhum selecionado" vestindo um.
    function faceOfWidget(widget) {
        return widget.face ?? PluginRegistry.defaultFaceOf(widget.module);
    }

    // --- as opcoes da face (0.510, decisao 3.4) -------------------------
    //
    // O editor nao conhece opcao nenhuma pelo nome: ele pede o schema ao
    // registro e desenha os controles a partir dele. Acrescentar uma opcao
    // a uma face nao encosta neste arquivo nem no painel.

    // So as declaracoes que passaram pela validacao da shell. Uma
    // declaracao ruim some daqui (3.4d) em vez de derrubar a tela.
    function optionSchemaOf(widget) {
        return FaceSchema.usableSchema(
            PluginRegistry.optionSchemaOf(widget.module, root.faceOfWidget(widget)));
    }

    // O que mostrar em cada controle: o guardado quando serve, o default
    // quando nao. Sem traduzir papel em cor - aqui o usuario escolhe o
    // PAPEL, e e a shell que resolve a cor na hora de desenhar o widget.
    function optionValuesOf(widget) {
        return FaceSchema.resolveOptions(
            PluginRegistry.optionSchemaOf(widget.module, root.faceOfWidget(widget)),
            FaceSchema.storedOptionsFor(widget, root.faceOfWidget(widget)));
    }

    // As declaracoes que a shell recusou, para a tela poder DIZER que
    // recusou em vez de simplesmente nao desenhar nada (3.4d).
    function optionProblemsOf(widget) {
        return FaceSchema.partitionSchema(
            PluginRegistry.optionSchemaOf(widget.module, root.faceOfWidget(widget))).rejected;
    }

    // Guardadas por nome de face, e por isso trocar de face e voltar nao
    // perde nada (decisao 4.4): as opcoes da face antigo continuam ali,
    // debaixo do nome dele.
    // LIMITE 3 da 0.516, e o que faz o escape da 3.4 nao virar escrita
    // livre: a shell valida AQUI, no caminho unico de escrita, venha o
    // pedido de um controle gerado ou da tela propria de uma face.
    //
    // Um controle gerado so consegue produzir valor valido por construcao.
    // Uma tela propria consegue pedir qualquer coisa - e se a escrita nao
    // fosse conferida, seria ELA decidindo o que cabe na configuracao, em
    // vez de so desenhar o que o schema ja declarou. A recusa fica visivel
    // em vez de silenciosa, porque quem escreveu a tela precisa saber.
    property string lastOptionRefusal: ""

    function setOption(index, key, value) {
        const widget = root.selectedWidgets[index];
        const face = root.faceOfWidget(widget);
        const schema = root.optionSchemaOf(widget);
        const problem = FaceSchema.optionWriteProblem(schema, key, value);
        if (problem) {
            root.lastOptionRefusal = key + ": " + problem;
            console.warn("vtnc: escrita de opcao recusada —", root.lastOptionRefusal);
            return false;
        }
        root.lastOptionRefusal = "";
        const next = root.selectedWidgets.map(function (w, i) {
            return i !== index ? w : FaceSchema.withOption(w, face, key, value);
        });
        root.writeWidgets(next);
        return true;
    }

    // 0.535: a acao de cada entrada do widget (3b.2).
    //
    // Mora AQUI, na pagina Pages, e nao numa tela propria: e o mesmo
    // objeto que ja tem face e opcoes sendo editado, e separar faria o
    // usuario procurar o mesmo widget em dois lugares.

    // Uma linha por entrada que o module declara — inclusive as
    // reservadas, que aparecem travadas e COM o motivo (3b.3). Esconder
    // uma entrada reservada faria o usuario procurar para sempre por uma
    // configuracao que nunca vai existir.
    function inputsOf(widget) {
        const meta = PluginRegistry.moduleMeta(widget.module);
        if (!meta) return [];
        return Inputs.resolveAll(meta, widget).map(function (entry) {
            return Object.assign({}, entry, {
                title: Inputs.inputTitle(entry.kind),
                // O comando COMO ESCRITO, com os marcadores a vista: e a
                // 20.16, e e por isso que a expansao so acontece no
                // disparo.
                commandText: Array.isArray(entry.command) ? entry.command.join(" ") : "",
                chosen: (widget.inputs ?? {})[entry.kind] ?? null,
            });
        });
    }

    // As acoes que o module oferece, para o dropdown (3b.2). Vazia e um
    // estado normal: nenhum module do vtnc declara acao hoje, porque uma
    // acao util precisa de um alvo que so o usuario sabe.
    function actionsOf(widget) {
        return Inputs.moduleActions(PluginRegistry.moduleMeta(widget.module));
    }

    // Os marcadores que o campo livre aceita, para a tela poder
    // mostra-los em vez de o usuario ter de adivinhar.
    readonly property var placeholders: Inputs.PLACEHOLDERS

    property string lastInputRefusal: ""

    // `choice` e null (limpar), { action } ou { command }.
    function setInput(index, kind, choice) {
        const widget = root.selectedWidgets[index];
        const meta = PluginRegistry.moduleMeta(widget.module);
        const nextInputs = Object.assign({}, widget.inputs ?? {});
        if (choice === null) delete nextInputs[kind];
        else nextInputs[kind] = choice;

        // Recusa ANTES de escrever, com a mesma funcao que a CLI usa na
        // escrita: duas validacoes divergem, e divergir aqui quer dizer
        // a tela aceitar o que a CLI vai rejeitar.
        const problems = Inputs.validateWidgetInputs({ inputs: nextInputs }, meta);
        if (problems.length > 0) {
            root.lastInputRefusal = problems[0];
            console.warn("vtnc: acao recusada —", root.lastInputRefusal);
            return false;
        }
        root.lastInputRefusal = "";

        const next = root.selectedWidgets.map(function (w, i) {
            if (i !== index) return w;
            const copy = Object.assign({}, w);
            if (Object.keys(nextInputs).length === 0) delete copy.inputs;
            else copy.inputs = nextInputs;
            return copy;
        });
        root.writeWidgets(next);
        return true;
    }

    // A tela propria da face vestida por um widget (0.516), ou url vazia
    // quando ela nao traz nenhuma.
    function optionsScreenOf(widget) {
        return PluginRegistry.optionsScreenOf(widget.module, root.faceOfWidget(widget));
    }

    // Trocar a face de um widget (decisao 3.3, a escala de widget). As
    // outras duas escalas - por page e por island, um for-each disto - sao
    // de outro passo.
    function setFace(index, face) {
        const next = root.selectedWidgets.map(function (widget, i) {
            return i !== index ? widget : Object.assign({}, widget, { face: face });
        });
        root.writeWidgets(next);
    }

    // Object.assign, nao spread de objeto: nem o motor de JS do QML nem o
    // que carrega os .mjs aceitam `{ ...obj }` (ver core/grid.mjs).
    function nudgeCell(index, field, delta) {
        const next = root.selectedWidgets.map(function (widget, i) {
            if (i !== index) return widget;
            const cell = widget.cell ?? { x: 0, y: 0, w: 1, h: 1 };
            const floor = (field === "w" || field === "h") ? 1 : 0;
            const patch = {};
            patch[field] = Math.max(floor, (cell[field] ?? floor) + delta);
            return Object.assign({}, widget, { cell: Object.assign({}, cell, patch) });
        });
        root.writeWidgets(next);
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
        faceLoader.setSource(PluginRegistry.resolvedFaceUrl("vtnc.pages-editor", root.faceName), {
            palette: Qt.binding(() => Theme.colors),
            pageNames: Qt.binding(() => root.pageNames),
            selectedPage: Qt.binding(() => root.selectedPage),
            selectedGrid: Qt.binding(() => (root.selected ? root.selected.grid : null) ?? ({ cols: 10, rows: 4 })),
            widgets: Qt.binding(() => root.selectedWidgets),
            catalog: Qt.binding(() => root.catalog),
            facesOf: Qt.binding(() => root.facesOf),
            faceOfWidget: Qt.binding(() => root.faceOfWidget),
            selectPage: Qt.binding(() => root.selectPage),
            createPage: Qt.binding(() => root.createPage),
            deletePage: Qt.binding(() => root.deletePage),
            nudgeGrid: Qt.binding(() => root.nudgeGrid),
            addWidget: Qt.binding(() => root.addWidget),
            removeWidget: Qt.binding(() => root.removeWidget),
            nudgeCell: Qt.binding(() => root.nudgeCell),
            setFace: Qt.binding(() => root.setFace),
            optionSchemaOf: Qt.binding(() => root.optionSchemaOf),
            optionValuesOf: Qt.binding(() => root.optionValuesOf),
            optionProblemsOf: Qt.binding(() => root.optionProblemsOf),
            setOption: Qt.binding(() => root.setOption),
            optionsScreenOf: Qt.binding(() => root.optionsScreenOf),
            lastOptionRefusal: Qt.binding(() => root.lastOptionRefusal),
            colorRoles: Qt.binding(() => FaceSchema.COLOR_TOKENS),
            inputsOf: Qt.binding(() => root.inputsOf),
            actionsOf: Qt.binding(() => root.actionsOf),
            setInput: Qt.binding(() => root.setInput),
            placeholders: Qt.binding(() => root.placeholders),
            lastInputRefusal: Qt.binding(() => root.lastInputRefusal)
        });
    }

    Loader {
        id: faceLoader
        anchors.fill: parent
        Component.onCompleted: root.loadFace()
    }
}
