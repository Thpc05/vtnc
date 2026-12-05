import Quickshell
import QtQuick
import QtQuick.Window
import "../core"
import "../core/widget-inputs.mjs" as Inputs
import "../core/presets.mjs" as PresetsJs
import "../page"
import "../core/settings-layout.mjs" as SettingsLayout

// The Settings: a plain Hyprland window, not a layer-shell surface
// (decision 1d.6) — it follows normal app placement and dies on
// super+q, unlike an island. Verifiable: it shows up in `hyprctl clients`,
// never in `hyprctl layers`.
//
// The "casca" here is this file: the window frame and the sidebar
// (decision 8.4 — navigation only, no search). The content for each page
// is a real Page with real widgets (decision 8.3); Islands is the one
// built end to end for 0.503, the other nine say so.
Window {
    id: root

    // O titulo NAO e enfeite: e a metade util da regra de janela que o
    // vtnc escreve para o Hyprland. Toda janela do Quickshell se
    // apresenta como `org.quickshell` — a do vtnc, a de outra
    // configuracao qualquer, a da 0.4 — entao a regra casa classe E
    // titulo, e mudar esta linha solta a regra sem aviso nenhum.
    // Ver SETTINGS_WINDOW_TITLE em core/hyprland-lua.mjs.
    title: "vtnc Settings"

    // Metade da tela, e nao 720x480 cravado. O numero antigo nunca
    // valeu: a Settings e janela comum e nao camada (1d.6), entao o
    // Hyprland a AZULEJAVA em tela cheia e o tamanho pedido era
    // ignorado — medido em 1878x1038 numa tela de 1920x1080. Agora a
    // regra de janela a faz flutuar, e so por isso este numero passa a
    // significar alguma coisa.
    //
    // 0.7 de cada lado da ~metade da AREA, que foi o pedido. Os tetos
    // existem porque numa ultrawide 70% da largura e uma janela
    // inutilizavel. Tudo isto e para regular depois: ate a estilizacao
    // existir, nao da para saber quanto espaco a Settings realmente
    // precisa.
    readonly property real screenW: root.screen ? root.screen.width : 1920
    readonly property real screenH: root.screen ? root.screen.height : 1080
    width: Math.round(Math.max(720, Math.min(root.screenW * 0.7, 1280)))
    height: Math.round(Math.max(480, Math.min(root.screenH * 0.7, 900)))

    visible: true
    color: Theme.color("background")

    // As dez paginas da Settings (8.1). Desde a 0.532 as dez existem:
    // Islands (0.503), Keybinds (0.507), Pages (0.508), Plugins (0.517),
    // Monitors (0.523), Appearance (0.525), Presets (0.529),
    // Dependencies (0.531), Services e About (0.532).
    //
    // O `vtnc.not-built` continua ali embaixo como ultimo caso, e hoje
    // nao ha nome que chegue nele. Fica porque e a resposta para um nome
    // de pagina que nao existe, e uma pagina em branco sem explicacao
    // seria pior do que uma que diz o que houve.
    readonly property var pageNames: [
        "Appearance", "Islands", "Pages", "Monitors", "Keybinds",
        "Services", "Plugins", "Dependencies", "Presets", "About",
    ]
    property string currentPage: "Islands"

    // A fixed cell size for the Settings content — it isn't anchored to any
    // monitor, so the screen grid's base-cell-times-factor math (core/grid.mjs)
    // doesn't apply here; this is just a convenient unit for laying out
    // fixed-size panels inside an ordinary window.
    readonly property real cellPx: 20

    // A grade de conteudo SEGUE a janela, em vez de ser 28 cravado.
    //
    // Era esse o buraco que aparecia como "sobra um espacao a direita":
    // 28 celulas x 20 px dao 560 px fixos, e com a janela esticada pelo
    // tiler o painel continuava com 560 e o resto ficava vazio. Agora o
    // painel ocupa a janela em qualquer tamanho.
    readonly property int contentCols:
        Math.max(20, Math.floor((root.width - sidebar.width) / root.cellPx))

    // Quais paginas pedem duas colunas: as que tem MUITOS paineis
    // independentes. Numa pagina de painel unico, duas colunas nao fazem
    // nada — o painel teria de se dividir por dentro, que e outro
    // assunto.
    function panelColumnsFor(name) {
        const wanted = name === "Islands" ? SettingsLayout.MAX_PANEL_COLUMNS : 1;
        return SettingsLayout.panelColumns(root.contentCols, wanted);
    }

    function pageConfigFor(name) {
        if (name === "Islands") {
            const islands = Config.data.islands ?? [];
            // 12 linhas para um painel fechado, 16 para o que esta
            // renomeando.
            //
            // A linha de renomear acrescenta o campo, o aviso dos
            // keybinds (que quebra em duas linhas) e o nome da proxima
            // copia — com 12, aberta, ela cortava "page" e "autohide",
            // medido num render na 0.522. A saida de entao foi reservar
            // sempre o pior caso, porque abrir era estado interno do
            // widget e daqui nao havia como saber. Custava 4 linhas
            // vazias em CADA painel enquanto ninguem renomeia, e as duas
            // colunas da 0.525 dobraram esse vazio na tela.
            //
            // Na 0.527 o estado subiu para o EditorState, que e onde
            // esta pagina ja olha, e so a island aberta paga as 4 linhas.
            // E uma por vez, entao a pagina cresce de 4 linhas no
            // maximo, nunca de 4 por island.
            //
            // 0.528: as 4 linhas viajam como `grow`, e nao somadas em
            // `rows`. A colocacao em colunas usa so `rows`, entao abrir a
            // linha de renomear nao faz mais um painel VIZINHO pular de
            // coluna — ele so empurra para baixo quem esta abaixo dele.
            const closedRows = 12;
            const renamingGrow = 4;
            // 0.521: o criador entrou acima do botao global. Com zero
            // islands ele e a unica coisa na pagina, e e exatamente por
            // isso que ele existe - antes, "islands": [] deixava aqui so
            // o botao de autohide e a pagina parecia quebrada.
            const creatorRows = 4;
            const globalRows = 3;
            // O criador e o botao global ficam de LARGURA INTEIRA, acima
            // das colunas: os dois valem para a pagina toda, e um deles
            // numa coluna pareceria pertencer as islands daquele lado.
            const header = creatorRows + globalRows;
            const packed = SettingsLayout.packColumns(
                islands.map((island) => ({
                    widget: { module: "vtnc.island-editor", islandName: island.name },
                    rows: closedRows,
                    grow: EditorState.isRenamingIsland(island.name) ? renamingGrow : 0,
                })),
                root.panelColumnsFor("Islands"),
                header,
                root.contentCols);
            return {
                grid: { cols: root.contentCols, rows: packed.rows },
                widgets: [
                    { module: "vtnc.island-creator", cell: { x: 0, y: 0, w: root.contentCols, h: creatorRows - 1 } },
                    // The one autohide knob that isn't per-island (decision
                    // 12.4): shown once, above every island's own editor.
                    { module: "vtnc.autohide-settings", cell: { x: 0, y: creatorRows, w: root.contentCols, h: globalRows - 1 } },
                    ...packed.widgets,
                ],
            };
        }
        if (name === "Pages") {
            // Altura: um cabecalho fixo (a lista de pages, criar/apagar, a
            // grade e o menu de acrescentar) mais o custo de cada widget da
            // page aberta. Como a page aberta e estado interno do widget, e
            // nao da config, aqui nao da para saber qual e — usa-se a page
            // mais cara, que e o pior caso e nunca fica curto.
            //
            // 0.510: um widget nao ocupa mais uma linha so. Ele tem a linha
            // das celulas, a linha das faces e UMA LINHA POR OPCAO da face
            // vestido — e, como a face vestido tambem e escolha do momento,
            // conta-se a face mais cheio daquele module. Sem isto a lista
            // vaza para fora do painel, que foi o defeito que a camada 4
            // pegou duas vezes, na 0.508 e na 0.507.
            const pages = Config.data.pages ?? {};
            let widest = 0;
            for (const key of Object.keys(pages)) {
                let cost = 0;
                for (const widget of (pages[key].widgets ?? [])) {
                    // Uma linha por opcao, e ROLE_ROWS por opcao de cor.
                    //
                    // Eram sete papeis, que o Flow quebrava em duas
                    // linhas. Desde a 0.524 sao 38 TOKENS, e o Flow os
                    // quebra em dez — com duas, a ultima fileira de
                    // fichas saia para fora do painel, medido num render.
                    //
                    // Trinta e oito fichas em fila e um controle ruim, e
                    // isto so impede que ele CORTE. A pagina de
                    // Appearance (0.525) tem o mesmo problema em maior
                    // escala e e la que ele se resolve de verdade.
                    // 0.516: uma face pode trazer tela propria, e aí o
                    // custo dela é o que ela declarou — limitado pelo
                    // manifesto, não pelo que ela pedir aqui. Conta-se o
                    // MAIOR dos dois, porque a tela própria pode falhar
                    // e cair nos controles gerados, e aí o painel volta a
                    // precisar do espaço deles.
                    let options = 0;
                    for (const face of PluginRegistry.facesOf(widget.module)) {
                        const declared = face.options ?? [];
                        const roles = declared.filter((option) => option.kind === "role").length;
                        const screen = PluginRegistry.optionsScreenOf(widget.module, face.face);
                        const ROLE_ROWS = 11;
                        options = Math.max(options,
                                           declared.length + roles * ROLE_ROWS,
                                           screen.rows);
                    }
                    // 0.535: a acao de cada entrada que o module
                    // aceita custa duas linhas — a do dropdown e a do
                    // campo livre —, mais uma para a dica dos
                    // marcadores. Uma entrada RESERVADA custa so a
                    // primeira, porque nao tem campo.
                    //
                    // Conta-se a partir do meta do module, e nao do que
                    // o widget configurou: a linha existe pelo fato de
                    // o module aceitar a entrada, configurada ou nao.
                    const meta = PluginRegistry.moduleMeta(widget.module);
                    const declared = Inputs.resolveAll(meta, widget);
                    let inputRows = 0;
                    for (const entry of declared) inputRows += entry.locked ? 1 : 2;
                    if (declared.some((entry) => !entry.locked)) inputRows += 1;

                    cost += 4 + options + inputRows;
                }
                widest = Math.max(widest, cost);
            }
            const rows = 12 + widest;
            return {
                grid: { cols: root.contentCols, rows: rows },
                widgets: [
                    { module: "vtnc.pages-editor", cell: { x: 0, y: 0, w: root.contentCols, h: rows } },
                ],
            };
        }
        if (name === "Plugins") {
            // Altura: o cabeçalho das duas metades, mais o custo de cada
            // plugin instalado e de cada oferta do banco. Uma oferta é um
            // cartão com preview, e custa mais que uma linha — sem isto a
            // lista vaza para fora do painel, que foi o defeito que a
            // camada 4 pegou na 0.507 e na 0.508.
            const installed = PluginRegistry.catalog ? PluginRegistry.plugins() : [];
            let problems = 0;
            for (const plugin of installed) problems += (plugin.problems ?? []).length;
            const offered = BankIndex.entries.length + BankIndex.problems.length;
            const rows = 8 + installed.length * 2 + problems + offered * 4;
            return {
                grid: { cols: root.contentCols, rows: rows },
                widgets: [
                    { module: "vtnc.plugins-editor", cell: { x: 0, y: 0, w: root.contentCols, h: rows } },
                ],
            };
        }
        if (name === "Monitors") {
            // Altura: um cabecalho por tela, mais a lista de islands
            // quando a politica a usa. A lista e um Flow, entao ela
            // quebra em mais linhas conforme as islands crescem — tres
            // por linha e o pior caso com os nomes automaticos.
            const live = Quickshell.screens.length;
            const configured = Object.keys(Config.data.monitors ?? {}).length;
            const screens = Math.max(1, Math.max(live, configured));
            const islandRows = Math.ceil(((Config.data.islands ?? []).length) / 3);
            const rows = screens * (8 + islandRows);
            return {
                grid: { cols: root.contentCols, rows: rows },
                widgets: [
                    { module: "vtnc.monitors-editor", cell: { x: 0, y: 0, w: root.contentCols, h: rows } },
                ],
            };
        }
        if (name === "Keybinds") {
            const keybindRows = ((Config.data.hyprland ?? {}).keybinds ?? []).length;
            // 8 células pagam o cabeçalho fixo (consentimento, as duas linhas
            // da instrução do `require`, os rótulos das colunas e o botão de
            // acrescentar); cada keybind come 2, que é a linha de 28 px mais o
            // espaçamento. Com menos que isso o painel fica curto e as linhas
            // vazam para fora dele — foi o que a camada 4 pegou.
            const rows = 8 + 2 * keybindRows;
            return {
                grid: { cols: root.contentCols, rows: rows },
                widgets: [
                    { module: "vtnc.keybinds-editor", cell: { x: 0, y: 0, w: root.contentCols, h: rows } },
                ],
            };
        }
        if (name === "Services") {
            // 7 de cabecalho (contagem, botao, a frase de que "off" e
            // normal) e 4 por service: nome e linha de quem segura.
            // O catalogo, e nao o que esta ligado: a altura nao pode
            // mudar quando um service liga, ou a pagina pularia sozinha.
            const rows = 7 + 4 * (PluginRegistry.catalog ? PluginRegistry.serviceIds().length : 0);
            return {
                grid: { cols: root.contentCols, rows: rows },
                widgets: [
                    { module: "vtnc.services-view", cell: { x: 0, y: 0, w: root.contentCols, h: rows } },
                ],
            };
        }
        if (name === "About") {
            // Altura fixa: e a unica pagina cujo conteudo nao depende de
            // nada que o usuario possa fazer crescer.
            return {
                grid: { cols: root.contentCols, rows: 26 },
                widgets: [
                    { module: "vtnc.about-view", cell: { x: 0, y: 0, w: root.contentCols, h: 26 } },
                ],
            };
        }
        if (name === "Dependencies") {
            // 6 linhas pagam o cabecalho (resumo, botao, a frase de que
            // nada disto bloqueia) e 3 por item fechado. O aberto
            // acrescenta 6 pelas quatro linhas que ele revela — e vai
            // como `grow`, nao somado em `rows`, senao abrir um item
            // mandaria outro de coluna (20.7).
            const deps = Dependencies.items;
            const rows = 7 + 3 * deps.length + (Dependencies.expanded === "" ? 0 : 6);
            return {
                grid: { cols: root.contentCols, rows: rows },
                widgets: [
                    { module: "vtnc.dependencies-view", cell: { x: 0, y: 0, w: root.contentCols, h: rows } },
                ],
            };
        }
        if (name === "Presets") {
            // 14 linhas pagam o cabecalho de salvar (titulo, campo, as
            // fichas de parte, a linha do aplicado) e 4 por preset: o
            // nome com os botoes, mais a linha do que ele contem.
            const rows = 14 + 4 * Presets.presets.length;
            return {
                grid: { cols: root.contentCols, rows: rows },
                widgets: [
                    { module: "vtnc.presets-editor", cell: { x: 0, y: 0, w: root.contentCols, h: rows } },
                ],
            };
        }
        return {
            grid: { cols: root.contentCols, rows: 6 },
            widgets: [
                { module: "vtnc.not-built", pageName: name, cell: { x: 0, y: 0, w: root.contentCols, h: 6 } },
            ],
        };
    }

    // O Revert que a 6.3 pede em TODA pagina que edita config, posto num
    // lugar so em vez de repetido em cada ramo acima.
    //
    // Ele entra no TOPO e empurra o resto para baixo, porque voltar atras
    // e sobre a pagina inteira e nao sobre o controle que estiver mais
    // perto; e na pagina de Presets ele nao existe, porque la o botao e
    // o de salvar (6.3).
    readonly property int revertRows: 4

    function withRevert(name, built) {
        if (!PresetsJs.sliceOfPage(name)) return built;
        return {
            grid: { cols: built.grid.cols, rows: built.grid.rows + root.revertRows },
            widgets: [
                {
                    module: "vtnc.page-revert", pageName: name,
                    cell: { x: 0, y: 0, w: built.grid.cols, h: root.revertRows - 1 },
                },
                ...built.widgets.map((w) => Object.assign({}, w, {
                    cell: Object.assign({}, w.cell, { y: w.cell.y + root.revertRows }),
                })),
            ],
        };
    }

    Row {
        anchors.fill: parent

        Rectangle {
            id: sidebar
            width: 160
            height: parent.height
            color: Theme.color("surfaceContainerLowest")

            Column {
                anchors.fill: parent

                Repeater {
                    model: root.pageNames

                    delegate: Rectangle {
                        id: entry
                        required property string modelData

                        width: sidebar.width
                        height: 36
                        color: modelData === root.currentPage ? Theme.color("primary") : "transparent"

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            text: entry.modelData
                            color: Theme.color("overSurface")
                            font.pixelSize: 13
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.currentPage = entry.modelData
                        }
                    }
                }
            }
        }

        Page {
            pageName: root.currentPage
            width: root.width - sidebar.width
            height: root.height
            cellPx: root.cellPx
            pageConfig: root.withRevert(root.currentPage, root.pageConfigFor(root.currentPage))
        }
    }
}
