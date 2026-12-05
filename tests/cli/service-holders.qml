import QtQuick
import Quickshell
import "../../services"

// 0.532: o registro guarda QUEM segura cada service, nao so quantos.
//
// O que esta aqui para ser provado e a contabilidade, que e a parte
// perigosa da mudanca. Ela sustenta a 5.2 inteira: um service vive
// enquanto alguem o segura, e um acquire que nao e desfeito o deixa
// ligado para sempre — um vazamento que nenhuma tela mostraria antes
// desta pagina existir.
//
// Nao ha service de verdade aqui: `_create` devolve null para um nome
// que o catalogo nao conhece, e a contagem e independente disso. E
// proposital — misturar a vida da instancia com a contabilidade e o que
// tornaria este teste fragil.
ShellRoot {
    Item {
        id: probe

        function report(tag) {
            console.log("PROBE " + tag
                + " n=" + ServiceRegistry.holders("x.svc")
                + " quem=" + JSON.stringify(ServiceRegistry.holdersOf("x.svc")));
        }

        Component.onCompleted: {
            report("vazio");

            ServiceRegistry.acquire("x.svc", "Clock · vtnc.clock");
            report("um");

            ServiceRegistry.acquire("x.svc", "Media · vtnc.player");
            report("dois");

            // Largar um nao pode derrubar o outro, e tem de largar o
            // CERTO: se o release tirasse o primeiro da fila sempre, a
            // tela passaria a mentir sobre quem segura.
            ServiceRegistry.release("x.svc", "Clock · vtnc.clock");
            report("sobra-o-outro");

            // Dois pedidos com a MESMA etiqueta sao dois pedidos: dois
            // widgets do mesmo module na mesma page.
            ServiceRegistry.acquire("x.svc", "Media · vtnc.player");
            report("duplicado");

            ServiceRegistry.release("x.svc", "Media · vtnc.player");
            report("duplicado-um-largou");

            ServiceRegistry.release("x.svc", "Media · vtnc.player");
            report("tudo-largado");

            // Uma etiqueta errada no release ainda desfaz um acquire,
            // em vez de vazar o service para sempre. Entre perder a
            // etiqueta e vazar, perde-se a etiqueta.
            ServiceRegistry.acquire("y.svc", "quem sou eu");
            ServiceRegistry.release("y.svc", "etiqueta errada");
            console.log("PROBE etiqueta-errada n=" + ServiceRegistry.holders("y.svc")
                + " quem=" + JSON.stringify(ServiceRegistry.holdersOf("y.svc")));

            // Quem nunca foi pedido responde zero, e nao quebra.
            console.log("PROBE nunca-pedido n=" + ServiceRegistry.holders("z.svc")
                + " quem=" + JSON.stringify(ServiceRegistry.holdersOf("z.svc")));

            // E um acquire sem etiqueta nenhuma continua contando.
            ServiceRegistry.acquire("w.svc");
            console.log("PROBE sem-etiqueta n=" + ServiceRegistry.holders("w.svc")
                + " quem=" + JSON.stringify(ServiceRegistry.holdersOf("w.svc")));

            Qt.callLater(() => Qt.quit());
        }
    }
}
