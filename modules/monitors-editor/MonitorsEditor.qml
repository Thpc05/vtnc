import QtQuick
import Quickshell
import "../../core"
import "../../core/config-shape.mjs" as Shape
import "../../core/grid.mjs" as Grid

// O module: vtnc.monitors-editor (0.523). A pagina Monitors, que a 10.1
// pediu e que nunca existiu.
//
// Dois assuntos decididos ha tempo e que ninguem podia escrever: o fator
// de celula por tela (2c.1), lido por core/grid.mjs desde a 0.501 e
// escrito por nada, e a politica de islands por tela (1c.4).
//
// Como o resto da Settings, nao faz nada sozinho: tudo vira CliRunner.
Item {
    id: root

    property var widgetConfig: ({})

    readonly property string faceName: widgetConfig.face ?? PluginRegistry.defaultFaceOf("vtnc.monitors-editor")

    // A lista junta o que esta LIGADO com o que esta CONFIGURADO. Um
    // monitor configurado e desligado continua aparecendo, em vez de
    // sumir: configurar a tela de casa estando no escritorio tem de
    // funcionar, e uma configuracao que some da tela parece perdida.
    // As telas ligadas vem do Quickshell, nao da config: so ele sabe o
    // que esta plugado agora.
    readonly property var liveNames: Quickshell.screens.map((screen) => screen.name)
    readonly property var monitors: {
        const configured = Object.keys(Config.data.monitors ?? {});
        const names = root.liveNames.slice();
        for (const name of configured)
            if (!names.includes(name)) names.push(name);
        return names.map(function (name) {
            const entry = Shape.monitorEntry(Config.data, name);
            return {
                name: name,
                connected: root.liveNames.includes(name),
                factor: entry.factor,
                policy: entry.policy,
                listed: entry.islands,
                islands: Shape.islandsForMonitor(Config.data, name).map((i) => i.name),
                cellPx: Grid.cellSizePx(Config.data, name),
            };
        });
    }

    readonly property var islandNames: (Config.data.islands ?? []).map((i) => i.name)
    readonly property var policies: Shape.MONITOR_POLICIES
    readonly property int baseCell: Config.data.cell ? (Config.data.cell.base ?? 8) : 8

    // Passo de 0.05: o fator e "ajuste fino em cima da escala do
    // Hyprland" (2c.1), e um passo grosso passaria direto pelo ponto
    // certo. Os limites sao os mesmos que a CLI recusa, para o botao
    // nunca pedir o que seria rejeitado.
    function nudgeFactor(monitorName, delta) {
        const current = Shape.monitorEntry(Config.data, monitorName).factor;
        const next = Math.round(Math.min(4, Math.max(0.05, current + delta)) * 100) / 100;
        CliRunner.run(["monitor", monitorName, "set", "factor", String(next)]);
    }

    function setPolicy(monitorName, policy) {
        CliRunner.run(["monitor", monitorName, "set", "policy", policy]);
    }

    function toggleIsland(monitorName, islandName) {
        const listed = Shape.monitorEntry(Config.data, monitorName).islands ?? [];
        const next = listed.includes(islandName)
            ? listed.filter((name) => name !== islandName)
            : listed.concat([islandName]);
        CliRunner.run(["monitor", monitorName, "set", "islands", JSON.stringify(next)]);
    }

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
        faceLoader.setSource(PluginRegistry.resolvedFaceUrl("vtnc.monitors-editor", root.faceName), {
            palette: Qt.binding(() => Theme.colors),
            monitors: Qt.binding(() => root.monitors),
            islandNames: Qt.binding(() => root.islandNames),
            policies: Qt.binding(() => root.policies),
            baseCell: Qt.binding(() => root.baseCell),
            nudgeFactor: Qt.binding(() => root.nudgeFactor),
            setPolicy: Qt.binding(() => root.setPolicy),
            toggleIsland: Qt.binding(() => root.toggleIsland),
        });
    }

    Loader {
        id: faceLoader
        anchors.fill: parent
        Component.onCompleted: root.loadFace()
    }
}
