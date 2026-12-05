// Os imports "../../x" deste arquivo sao reescritos para "./x" pelos
// scripts que o usam, porque o harness tem de morar na raiz do
// repositorio: fora da raiz da config o Quickshell blackholeia o import.
// O sed e generico, entao um import novo aqui nao exige mexer neles.
import QtQuick
import Quickshell
import "../../settings"
import "../../core"
import "../../services"

// 0.503 acceptance criterion 6: render the Settings window open on the
// Islands page, for a human to look at — not Settings.qml's default
// pageConfig isn't touched, this just screenshots it as it opens. Needs a
// real compositor: grabToImage never calls back under
// QT_QPA_PLATFORM=offscreen (tests/README.md).
Settings {
    id: root

    // 0.507: qual página abrir, para a camada 4 poder olhar mais de uma.
    // Vazio (ou ausente) mantém o padrão da própria Settings, que é Islands —
    // é assim que a chamada da 0.503 segue funcionando sem mudar nada.
    currentPage: Quickshell.env("VTNC_RENDER_PAGE") || "Islands"

    // 0.527: abrir a linha de renomear de uma island, para a camada 4
    // poder olhar o painel ABERTO — que e o caso que a pagina reservava
    // sempre e agora reserva so quando acontece.
    //
    // Mexe no EditorState e nao finge um clique: um render nao clica, e
    // inventar um caminho de clique falso aqui provaria menos do que o
    // click-path de verdade que a camada 3 ja faz.
    Component.onCompleted: {
        const renaming = Quickshell.env("VTNC_RENDER_RENAMING");
        if (renaming) EditorState.renamingIsland = renaming;

        // 0.531: o mesmo para o item aberto da pagina Dependencies.
        // Nao chega junto com o render: a lista vem da CLI, entao o
        // pedido fica guardado e e aplicado quando a resposta chega.
        const expand = Quickshell.env("VTNC_RENDER_EXPAND");
        if (expand) root.wantExpanded = expand;

        // 0.532: encena um dono para o service, para a linha "held by"
        // poder ser OLHADA. Encenado de proposito e dito em voz alta:
        // aqui so a Settings e montada, entao nao ha island nem page
        // para segurar coisa nenhuma, e um render que so mostrasse "off"
        // deixaria a metade interessante da tela sem revisao.
        const hold = Quickshell.env("VTNC_RENDER_HOLD");
        if (hold) ServiceRegistry.acquire(hold, "Top bar · vtnc.clock");
    }

    // O fundo da JANELA, repintado dentro do contentItem.
    //
    // MEDIDO em 2026-12-04: `grabToImage(contentItem)` nao inclui o
    // `color` da Window, entao tudo o que nenhum widget cobria saia com
    // alpha 0 — e um visualizador mostra transparencia como BRANCO. Todo
    // render ate aqui tinha essa faixa, e eu a li como fundo. Nunca me
    // levou a uma conclusao errada, mas podia: um fundo claro numa shell
    // escura e exatamente o tipo de coisa que a camada 4 existe para
    // pegar.
    //
    // Nao e maquiagem: a janela de verdade PINTA esta cor. O render e
    // que nao a estava capturando.
    Rectangle {
        anchors.fill: parent
        z: -1
        color: Theme.color("background")
    }

    property string wantExpanded: ""

    Connections {
        target: Dependencies
        function onLoadedChanged() {
            if (root.wantExpanded !== "") Dependencies.expanded = root.wantExpanded;
        }
    }

    Timer {
        running: true
        interval: 500
        onTriggered: {
            // `qs` doesn't forward trailing CLI args the way `qml6 -- ...`
            // does, so the output path travels as an env var instead —
            // the same pattern core/Paths.qml already uses for VTNC_CONFIG_DIR.
            const out = Quickshell.env("VTNC_RENDER_OUT");
            root.contentItem.grabToImage(function (result) {
                const ok = result.saveToFile(out);
                if (!ok)
                    console.warn("settings-render.qml: saveToFile failed for", out);
                Qt.exit(ok ? 0 : 1);
            });
        }
    }
}
