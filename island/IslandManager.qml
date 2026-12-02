import QtQuick
import Quickshell
import "../core/grid.mjs" as Grid
import "../core/config-shape.mjs" as ConfigShape

// Creates one Island per (screen, configured island) pair — by default an
// island appears on every monitor (decision 1c.4; picking a subset is a
// Monitors-page feature, out of scope for 0.51).
Item {
    id: root

    required property var configRef

    Variants {
        model: Quickshell.screens

        Item {
            id: screenRoot
            required property var modelData
            readonly property var screen: modelData
            readonly property real cellPx: Grid.cellSizePx(root.configRef.data, screen.name)

            Variants {
                // Desativada nao e criada (decisao 14.4): ela guarda tudo
                // na config e so sai de cena. Filtrar aqui, e nao esconder
                // a Island depois, e o que garante que ela tambem nao
                // reserve zona exclusiva nem segure service nenhum - uma
                // island invisivel que ainda empurra as janelas do usuario
                // seria pior do que nenhuma.
                // 0.523: a politica por monitor (1c.4) entra aqui, no
                // mesmo lugar em que a 0.522 pos o enabled, e pelo mesmo
                // motivo — uma island que nao deve estar nesta tela nao e
                // criada, entao tambem nao reserva espaco nela.
                model: ConfigShape.islandsForMonitor(root.configRef.data, screenRoot.screen.name)

                Island {
                    required property var modelData
                    islandConfig: modelData
                    configRef: root.configRef
                    cellPx: screenRoot.cellPx
                    screen: screenRoot.screen
                }
            }
        }
    }
}
