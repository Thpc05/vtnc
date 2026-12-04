import QtQuick
import "../../modules/presets-editor"

// O ultimo centimetro da 0.529: clicar na pagina de Presets chega ao
// disco pela CLI de verdade.
//
// O que presets.sh NAO alcanca. La os comandos sao digitados; aqui o
// caminho e botao -> module -> CliRunner -> cli/vtnc -> arquivo. Sem
// isto, a unica prova de que a tela chama o comando certo e eu ter
// escrito que chama.
//
// Mesma tecnica de sempre: sem injecao de input, emitindo o `clicked` do
// MouseArea real.
Item {
    id: harness

    PresetsEditor {
        id: editor
        width: 900
        height: 700
    }

    function isMouseArea(obj) {
        return obj && obj.toString().indexOf("QQuickMouseArea") === 0;
    }

    function labelOf(item) {
        for (let i = 0; i < item.children.length; i++) {
            const child = item.children[i];
            if (child && child.text !== undefined) return "" + child.text;
        }
        return "";
    }

    function findArea(item, wanted) {
        if (!item || !item.children) return null;
        for (let i = 0; i < item.children.length; i++) {
            const child = item.children[i];
            if (harness.isMouseArea(child) && harness.labelOf(item) === wanted) return child;
            const found = harness.findArea(child, wanted);
            if (found) return found;
        }
        return null;
    }

    function findInput(item) {
        if (!item || !item.children) return null;
        for (let i = 0; i < item.children.length; i++) {
            const child = item.children[i];
            if (child && child.toString().indexOf("QQuickTextInput") === 0) return child;
            const found = harness.findInput(child);
            if (found) return found;
        }
        return null;
    }

    function clickNamed(wanted, what) {
        const area = harness.findArea(editor, wanted);
        if (!area) {
            console.warn("CLICKPATH: no control labelled " + wanted + " was found");
            Qt.exit(2);
            return false;
        }
        console.info("CLICKPATH: " + what);
        area.clicked(null);
        return true;
    }

    // 1. Nomear, desmarcar uma parte, salvar.
    Timer {
        running: true
        interval: 700
        onTriggered: {
            const field = harness.findInput(editor);
            if (!field) {
                console.warn("CLICKPATH: no name field was found");
                Qt.exit(2);
                return;
            }
            field.text = "Clicado";
            console.info("CLICKPATH: named it");

            // Desmarcar UMA parte prova que a caixa tem consequencia: o
            // preset salvo nao pode conter `pages`.
            if (!harness.clickNamed("Pages", "unticking the Pages part")) return;
            step2.start();
        }
    }

    Timer {
        id: step2
        interval: 500
        onTriggered: {
            if (!harness.clickNamed("save", "clicking save")) return;
            step3.start();
        }
    }

    // 2. Esperar a lista recarregar e aplicar o que acabou de ser salvo.
    //    Isto prova tambem que a tela VE o que a CLI escreveu: o botao
    //    `apply` so existe depois de o preset aparecer na lista.
    Timer {
        id: step3
        interval: 1500
        onTriggered: {
            if (!harness.clickNamed("apply", "clicking apply on the saved preset")) return;
            exitTimer.start();
        }
    }

    Timer {
        id: exitTimer
        interval: 1500
        onTriggered: Qt.exit(0)
    }
}
