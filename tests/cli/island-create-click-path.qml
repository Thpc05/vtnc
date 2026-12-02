import QtQuick
import "../../modules/island-creator"
import "../../modules/island-editor"

// O último centímetro da 0.521: o botão "new island" chama mesmo a CLI, e
// o "remove" do editor só apaga no SEGUNDO clique.
//
// Sem injeção de input, pelo mesmo motivo de sempre: ydotool passa pelo
// uinput do kernel, que não é escopado a um compositor e vazaria para a
// sessão real do Theo. Em vez disso, caminha a árvore construída e emite
// o clicked do MouseArea de verdade — o que cobre a cadeia inteira,
// MouseArea -> create()/remove() -> CliRunner -> cli/vtnc -> config.json.
Item {
    id: harness

    IslandCreator {
        id: creator
        width: 600
        height: 60
    }

    IslandEditor {
        id: editor
        y: 80
        width: 600
        height: 300
        widgetConfig: ({ islandName: "bar" })
    }

    // A island que NÃO é apagada: é nela que os botões da 0.522 são
    // clicados, depois que a "bar" já sumiu.
    IslandEditor {
        id: editor2
        y: 400
        width: 600
        height: 300
        widgetConfig: ({ islandName: "fica" })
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
            const found = findArea(child, wanted);
            if (found)
                return found;
        }
        return null;
    }

    function clickNamed(root, wanted, what) {
        const area = harness.findArea(root, wanted);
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
        interval: 400
        onTriggered: {
            if (!harness.clickNamed(creator, "new island", "clicking new island"))
                return;
            step2.start();
        }
    }

    // O primeiro clique em "remove" só ARMA. Se ele apagasse aqui, o
    // segundo clique abaixo não teria o que apagar, e o teste passaria
    // por um motivo errado.
    Timer {
        id: step2
        interval: 600
        onTriggered: {
            if (!harness.clickNamed(editor, "remove", "arming remove"))
                return;
            step3.start();
        }
    }

    Timer {
        id: step3
        interval: 400
        onTriggered: {
            // Armado, o rótulo mudou: é por ele que o segundo clique acha
            // o mesmo botão, e é a prova de que o aviso apareceu.
            if (!harness.clickNamed(editor, "really remove?", "confirming remove"))
                return;
            step4.start();
        }
    }

    // 0.522: os três botões do bloco 14, no editor da island que sobrou.
    // "duplicate" é o que prova a cadeia inteira de uma vez — ele escreve
    // uma island nova no config.json, que é visível de fora.
    Timer {
        id: step4
        interval: 600
        onTriggered: {
            if (!harness.clickNamed(editor2, "duplicate", "clicking duplicate"))
                return;
            step5.start();
        }
    }

    Timer {
        id: step5
        interval: 600
        onTriggered: {
            if (!harness.clickNamed(editor2, "on", "clicking the on/off toggle"))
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
