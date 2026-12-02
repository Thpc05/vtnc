import QtQuick
import "../../modules/monitors-editor"

// O último centímetro da 0.523: clicar na página Monitors chega ao
// config.json pela CLI de verdade. Mesma técnica de sempre — sem injeção
// de input, emitindo o clicked do MouseArea real.
//
// Clica em "only chosen" e depois na island "dock": a segunda só existe
// na tela DEPOIS da primeira, porque a lista de islands fica escondida
// enquanto a política é "show all". Então os dois cliques juntos provam
// também que a tela reage ao que a CLI escreveu.
Item {
    id: harness

    MonitorsEditor {
        id: editor
        width: 700
        height: 500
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
        if (!item || !item.children)
            return null;
        for (let i = 0; i < item.children.length; i++) {
            const child = item.children[i];
            if (isMouseArea(child) && labelOf(item) === wanted)
                return child;
            const found = harness.findArea(child, wanted);
            if (found)
                return found;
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

    Timer {
        running: true
        interval: 500
        onTriggered: {
            if (!harness.clickNamed("only chosen", "clicking only chosen"))
                return;
            step2.start();
        }
    }

    Timer {
        id: step2
        interval: 900
        onTriggered: {
            // "dock" só aparece agora: com "show all" a lista estava
            // escondida, porque um controle que não faz nada ensina
            // errado.
            if (!harness.clickNamed("dock", "clicking the dock island"))
                return;
            step3.start();
        }
    }

    Timer {
        id: step3
        interval: 900
        onTriggered: {
            if (!harness.clickNamed("+", "nudging the cell factor"))
                return;
            exitTimer.start();
        }
    }

    Timer {
        id: exitTimer
        interval: 1000
        onTriggered: Qt.exit(0)
    }
}
