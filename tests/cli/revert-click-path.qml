import QtQuick
import "../../modules/page-revert"

// A outra metade do ultimo centimetro da 0.529: clicar o REVERT desfaz
// de verdade.
//
// O harness monta o botao de duas paginas ao mesmo tempo, porque o ponto
// nao e so que ele funciona — e que ele funciona numa e se RECUSA na
// outra, e que a recusa e visivel antes do clique.
Item {
    id: harness

    // A pagina que o preset aplicado trazia: aqui o Revert vale.
    PageRevert {
        id: works
        widgetConfig: ({ pageName: "Islands" })
        width: 700
        height: 60
    }

    // A pagina que o preset NAO trazia: aqui ele tem de estar desligado,
    // e clicar nao pode fazer nada.
    PageRevert {
        id: refuses
        y: 80
        widgetConfig: ({ pageName: "Pages" })
        width: 700
        height: 60
    }

    function isMouseArea(obj) {
        return obj && obj.toString().indexOf("QQuickMouseArea") === 0;
    }

    function findArea(item) {
        if (!item || !item.children) return null;
        for (let i = 0; i < item.children.length; i++) {
            const child = item.children[i];
            if (harness.isMouseArea(child)) return child;
            const found = harness.findArea(child);
            if (found) return found;
        }
        return null;
    }

    Timer {
        running: true
        interval: 1200
        onTriggered: {
            // O estado de cada botao, ANTES de clicar: e isto que o
            // usuario ve, e e o que a 6.2 torna comum.
            console.info("CLICKPATH: islands problem=" + JSON.stringify(works.problem));
            console.info("CLICKPATH: pages problem=" + JSON.stringify(refuses.problem));

            const no = harness.findArea(refuses);
            if (no) {
                console.info("CLICKPATH: clicking the disabled one");
                no.clicked(null);
            }
            step2.start();
        }
    }

    Timer {
        id: step2
        interval: 900
        onTriggered: {
            const yes = harness.findArea(works);
            if (!yes) {
                console.warn("CLICKPATH: no revert button on the Islands one");
                Qt.exit(2);
                return;
            }
            console.info("CLICKPATH: clicking the live one");
            yes.clicked(null);
            exitTimer.start();
        }
    }

    Timer {
        id: exitTimer
        interval: 1500
        onTriggered: Qt.exit(0)
    }
}
