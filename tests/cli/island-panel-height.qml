import QtQuick
import Quickshell
import "../../core"
import "../../core/settings-layout.mjs" as SettingsLayout

// 0.527: a pagina reserva a altura fechada e recalcula quando a linha de
// renomear abre.
//
// O que esta aqui para ser provado NAO e a aritmetica — essa esta nos
// testes de unidade do settings-layout. E a REATIVIDADE: a pagina e um
// binding que chama uma funcao, e a funcao le um singleton atraves de
// outra funcao (`EditorState.isRenamingIsland`). Se o QML nao registrar
// essa leitura como dependencia, o painel abre a linha e a pagina nunca
// recalcula — o controle volta a ser cortado, exatamente como na 0.522.
ShellRoot {
    Item {
        id: probe

        readonly property var islands: [{ name: "alpha" }, { name: "beta" }]

        function growFor(name) {
            return EditorState.isRenamingIsland(name) ? 4 : 0;
        }

        // A MESMA forma do settings/Settings.qml: binding -> funcao ->
        // singleton lido dentro de outra funcao. `rows` fixo e `grow`
        // variavel desde a 0.528 — e o que mantem a coluna parada.
        readonly property var packed: SettingsLayout.packColumns(
            probe.islands.map((island) => ({ widget: { islandName: island.name }, rows: 12, grow: probe.growFor(island.name) })),
            2, 7, 60)

        function report(tag) {
            const heights = {};
            const cols = {};
            for (const w of probe.packed.widgets) {
                heights[w.islandName] = w.cell.h;
                cols[w.islandName] = w.cell.x;
            }
            console.log("PROBE " + tag
                + " renaming=" + JSON.stringify(EditorState.renamingIsland)
                + " rows=" + probe.packed.rows
                + " alpha=" + heights["alpha"] + " beta=" + heights["beta"]
                + " colunas=" + cols["alpha"] + "/" + cols["beta"]);
        }

        Component.onCompleted: {
            probe.report("fechados");

            EditorState.setRenamingIsland("alpha", true);
            probe.report("alpha-aberta");

            // Um por vez: abrir beta fecha alpha sozinho.
            EditorState.setRenamingIsland("beta", true);
            probe.report("beta-aberta");

            // Fechar uma que nao esta aberta nao mexe na que esta.
            EditorState.setRenamingIsland("alpha", false);
            probe.report("alpha-fechada-sem-efeito");

            EditorState.setRenamingIsland("beta", false);
            probe.report("tudo-fechado");

            Qt.callLater(() => Qt.exit(0));
        }
    }
}
