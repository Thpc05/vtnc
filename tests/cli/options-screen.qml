import QtQuick
import "../../modules/pages-editor"

// O caminho de clique da 0.516: a tela PRÓPRIA de uma face de terceiro,
// carregada pela Settings, chega ao config.json — e não consegue sair do
// schema.
//
// Como os outros click-paths desta série, nada aqui é escrito à mão: os
// botões que o teste procura existem dentro do QML do plugin, que a
// Settings carregou por URL absoluta. Se o Loader não carregar a tela, não
// há botão para clicar e o teste reprova por não achá-lo — que é
// exatamente o que se quer saber.
//
// São três cliques, em três widgets, medindo três coisas diferentes:
//
//   "flip"  na tela própria do plugin bom    → escreve no config.json
//   "cheat" na mesma tela                    → é RECUSADO pela shell
//   "on"    na linha gerada do plugin quebrado → a queda aconteceu
Item {
    id: harness

    PagesEditor {
        id: editor
        width: 900
        height: 600
        widgetConfig: ({})
    }

    function isMouseArea(obj) {
        return obj && obj.toString().indexOf("QQuickMouseArea") === 0;
    }

    function labelOf(item) {
        for (let i = 0; i < item.children.length; i++) {
            const child = item.children[i];
            if (child && child.text !== undefined)
                return "" + child.text;
        }
        return "";
    }

    function findArea(item, wanted) {
        if (!item || !item.children) return null;
        for (let i = 0; i < item.children.length; i++) {
            const child = item.children[i];
            if (harness.isMouseArea(child) && harness.labelOf(item) === wanted)
                return child;
            const found = harness.findArea(child, wanted);
            if (found) return found;
        }
        return null;
    }

    function click(wanted, why) {
        const area = harness.findArea(editor, wanted);
        if (!area) {
            console.warn("OPTIONSCREEN: nao achei nada clicavel rotulado \"" + wanted + "\" — " + why);
            Qt.exit(2);
            return false;
        }
        console.info("OPTIONSCREEN: clicando \"" + wanted + "\" — " + why);
        area.clicked(null);
        return true;
    }

    Timer {
        running: true
        interval: 600
        onTriggered: {
            console.info("OPTIONSCREEN: page=[" + editor.selectedPage + "]");

            // 1. a tela do plugin escreve. O botao esta DENTRO do QML do
            //    plugin: se o Loader nao o carregou, nao existe.
            if (!harness.click("flip", "a tela propria do plugin pedindo uma escrita legitima")) return;

            // 2. a mesma tela pedindo o que o schema nao declara.
            if (!harness.click("cheat", "a mesma tela tentando escrever fora do schema")) return;
            console.info("OPTIONSCREEN: recusa=[" + editor.lastOptionRefusal + "]");

            // 3. o plugin cuja tela nao compila: os controles gerados
            //    voltaram, entao existe um chip de toggle para clicar.
            if (!harness.click("on", "o controle GERADO do plugin cuja tela propria falhou")) return;

            exitTimer.start();
        }
    }

    Timer {
        id: exitTimer
        interval: 900
        onTriggered: Qt.exit(0)
    }
}
