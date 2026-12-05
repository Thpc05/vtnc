import QtQuick
import "../../modules/pages-editor"

// O último centímetro da 0.535: configurar a ação de um widget pela
// página Pages chega ao config.json pelo cli/vtnc real.
//
// Dois caminhos, porque são dois controles diferentes (3b.2): o chip de
// uma ação que o module oferece, e o campo de comando livre. Um
// funcionar não diz nada sobre o outro.
Item {
    id: harness

    PagesEditor {
        id: editor
        width: 700
        height: 600
        widgetConfig: ({})
    }

    function isMouseArea(obj) {
        return obj && obj.toString().indexOf("QQuickMouseArea") === 0;
    }

    function isTextInput(obj) {
        return obj && obj.toString().indexOf("QQuickTextInput") === 0;
    }

    function labelOf(chip) {
        for (let i = 0; i < chip.children.length; i++) {
            const child = chip.children[i];
            if (child && child.text !== undefined) return "" + child.text;
        }
        return "";
    }

    function findChipMouseArea(item, wanted) {
        if (!item || !item.children) return null;
        for (let i = 0; i < item.children.length; i++) {
            const child = item.children[i];
            if (harness.isMouseArea(child) && harness.labelOf(item) === wanted) return child;
            const found = harness.findChipMouseArea(child, wanted);
            if (found) return found;
        }
        return null;
    }

    // Os campos de comando, na ordem em que aparecem. O primeiro é o do
    // Click do primeiro widget — procurar pelo conteúdo não serviria,
    // porque um campo vazio é justamente o caso interessante.
    function collectTextInputs(item, out) {
        if (!item || !item.children) return out;
        for (let i = 0; i < item.children.length; i++) {
            const child = item.children[i];
            if (harness.isTextInput(child)) out.push(child);
            harness.collectTextInputs(child, out);
        }
        return out;
    }

    Timer {
        running: true
        interval: 600
        onTriggered: {
            const fields = harness.collectTextInputs(editor, []);
            console.info("ACTIONCLICKPATH: campos=" + fields.length);

            // O campo do Click do relógio. Os de antes dele são os da
            // própria página (nome de page nova), então procura-se o
            // primeiro vazio depois do cabeçalho pelo texto conhecido.
            let commandField = null;
            for (const field of fields) {
                if (("" + field.text).indexOf("page outra call") === 0) { commandField = field; break; }
            }
            if (!commandField) {
                console.warn("ACTIONCLICKPATH: nenhum campo de comando foi achado");
                Qt.exit(2);
                return;
            }

            console.info("ACTIONCLICKPATH: campo achado com [" + commandField.text + "]");
            commandField.text = "island vinda-do-campo create";
            commandField.accepted();
            console.info("ACTIONCLICKPATH: campo confirmado");

            chipTimer.start();
        }
    }

    Timer {
        id: chipTimer
        interval: 900
        onTriggered: {
            const area = harness.findChipMouseArea(editor, "Mute");
            if (!area) {
                console.warn("ACTIONCLICKPATH: nenhum chip Mute foi achado");
                Qt.exit(2);
                return;
            }
            console.info("ACTIONCLICKPATH: clicando o chip Mute");
            area.clicked(null);
            exitTimer.start();
        }
    }

    Timer {
        id: exitTimer
        interval: 1200
        onTriggered: Qt.exit(0)
    }
}
