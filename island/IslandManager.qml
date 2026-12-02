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
                model: ConfigShape.enabledIslands(root.configRef.data)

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
