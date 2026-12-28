import QtQuick
import Quickshell
import Quickshell.Hyprland

// Workspaces em uso: os que têm janelas e o atual. Os números vêm primeiro, em
// ordem, e depois os de nome próprio. Clicar vai para o workspace. Sem opções.
Row {
    id: root

    required property var options
    required property color foreground

    // Vem do group: ao mudar a lista, os números deslizam (0 = sem deslize).
    property int slideDuration: 0

    move: Transition {
        enabled: root.slideDuration > 0
        NumberAnimation {
            properties: "x"
            duration: root.slideDuration
            easing.type: Easing.OutQuart
        }
        // Termina o aparecer que o movimento tenha interrompido.
        NumberAnimation {
            property: "opacity"
            to: 1
            duration: root.slideDuration
        }
    }
    // O número novo surge enquanto os vizinhos abrem lugar.
    add: Transition {
        enabled: root.slideDuration > 0
        NumberAnimation {
            property: "opacity"
            from: 0
            to: 1
            duration: root.slideDuration
        }
    }

    // Cor de um workspace com uma janela que pede atenção.
    readonly property color urgentColor: "#ff9e64"

    // A lista deste instante, só com os nomes. O Quickshell a atualiza pelos
    // eventos do Hyprland.
    readonly property var current: Hyprland.workspaces.values
        .filter(ws => ws.name !== "special" && !ws.name.startsWith("special:") && (ws.focused || ws.toplevels.values.length > 0))
        .sort(root.compare)
        .map(ws => ws.name)

    // A lista desenhada. Uma troca chega em vários eventos; a pequena espera
    // junta todos em uma só mudança de largura.
    property var shown: []

    onCurrentChanged: settle.start()

    Component.onCompleted: {
        shown = current;
        forceLayout();
    }

    // Os numéricos (id positivo) em ordem, depois os de nome próprio.
    function compare(a, b) {
        if (a.id > 0 && b.id > 0)
            return a.id - b.id;
        if (a.id > 0 || b.id > 0)
            return a.id > 0 ? -1 : 1;
        return a.name.localeCompare(b.name);
    }

    // Só começa se não estiver contando: eventos seguidos não adiam a lista.
    Timer {
        id: settle
        interval: 20
        onTriggered: root.shown = root.current
    }

    // Dá a altura de uma linha, igual à do relógio. Invisível, o Row o ignora.
    Text {
        id: line
        visible: false
        text: "0"
        font.pixelSize: 15
    }

    Repeater {
        // ScriptModel: quem continua na lista não é recriado.
        model: ScriptModel {
            values: root.shown
        }

        Rectangle {
            id: cell

            required property string modelData
            readonly property var workspace: Hyprland.workspaces.values.find(ws => ws.name === modelData) ?? null
            readonly property bool focused: workspace?.focused === true
            readonly property bool urgent: workspace?.urgent === true

            // Sem espaço entre um e outro: toda a fileira é clicável.
            width: Math.max(height, Math.ceil(label.implicitWidth) + 10)
            height: line.implicitHeight
            radius: 6
            color: Qt.alpha(root.foreground, focused ? 0.16 : 0)

            Behavior on color {
                ColorAnimation {
                    duration: 120
                }
            }

            Text {
                id: label

                anchors.centerIn: parent
                // Vem da chave: não muda se o workspace sumir antes da lista.
                text: cell.modelData
                textFormat: Text.PlainText
                color: cell.urgent ? root.urgentColor : Qt.alpha(root.foreground, cell.focused ? 1 : 0.6)
                font.pixelSize: 15
                font.features: ({
                        "tnum": 1
                    })

                Behavior on color {
                    ColorAnimation {
                        duration: 120
                    }
                }
            }

            // A área de clique passa um pouco acima e abaixo do destaque.
            MouseArea {
                anchors.fill: parent
                anchors.topMargin: -6
                anchors.bottomMargin: -6
                onClicked: {
                    if (cell.workspace && !cell.focused)
                        cell.workspace.activate();
                }
            }
        }
    }
}
