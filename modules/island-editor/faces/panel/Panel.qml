import QtQuick

// The only face for vtnc.island-editor. Everything the module hands it is
// listed here (decision 3.5b): the island's current anchor/offset/size/
// gap/layer/page/autohide/autohideMode, the closed lists of edges, layers
// and autohide modes, and the functions that are the only way this ever
// changes anything.
Rectangle {
    // As cores da shell (0.526), entregues pelo module. Uma face nao
    // importa o tema — ela importa so QtQuick (3.5b) e recebe tudo por
    // propriedade, que e tambem o unico canal que atravessa a fronteira
    // de um plugin de terceiro.
    required property var palette

    id: root

    required property string islandName
    required property var anchor
    required property var offset
    required property var size
    required property int gap
    required property string islandLayer
    required property string pageName
    required property var pageNames
    required property bool autohide
    required property string autohideMode
    required property var edges
    required property var layers
    required property var autohideModes
    required property bool renaming
    required property var setRenaming
    required property var setAnchorEdge
    required property var nudgeOffset
    required property var nudgeSize
    required property var nudgeGap
    required property var setLayer
    required property var setPage
    required property var setAutohide
    required property var setAutohideMode
    required property var remove
    required property bool islandEnabled
    required property var keybindsAtRisk
    required property string copyName
    required property var setEnabled
    required property var duplicate
    required property var rename
    required property var clearPage

    color: root.palette.surfaceContainer
    border.color: root.palette.surfaceContainerHighest
    border.width: 1
    radius: 4


    component Chip: Rectangle {
        id: chip
        property string label
        property bool active
        signal activated

        width: label.length * 8 + 20
        height: 24
        radius: 12
        color: active ? root.palette.primary : root.palette.surfaceContainerHighest

        Text {
            anchors.centerIn: parent
            text: chip.label
            color: active ? root.palette.overPrimary : root.palette.overSurface
            font.pixelSize: 12
        }

        MouseArea {
            anchors.fill: parent
            onClicked: chip.activated()
        }
    }

    component Stepper: Row {
        property string label
        property int value
        signal decremented
        signal incremented

        spacing: 4

        Text {
            text: label + ":"
            color: root.palette.overSurface
            font.pixelSize: 12
            anchors.verticalCenter: parent.verticalCenter
        }
        Rectangle {
            id: decrementButton
            width: 20; height: 20; radius: 3; color: root.palette.surfaceContainerHighest
            Text { anchors.centerIn: parent; text: "-"; color: root.palette.overSurface }
            MouseArea { anchors.fill: parent; onClicked: decrementButton.parent.decremented() }
        }
        Text {
            text: value
            color: root.palette.overSurface
            font.pixelSize: 12
            width: 24
            horizontalAlignment: Text.AlignHCenter
            anchors.verticalCenter: parent.verticalCenter
        }
        Rectangle {
            id: incrementButton
            width: 20; height: 20; radius: 3; color: root.palette.surfaceContainerHighest
            Text { anchors.centerIn: parent; text: "+"; color: root.palette.overSurface }
            MouseArea { anchors.fill: parent; onClicked: incrementButton.parent.incremented() }
        }
    }

    Column {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        // Desativada, o CONTEUDO apaga, e nao o painel: baixar a
        // opacidade do painel o mistura com o fundo claro da Settings e
        // clareia o texto ate ele quase sumir (medido na 0.523, no
        // render da pagina Monitors). A island continua editavel —
        // desativar guarda tudo (14.4) — mas tem de dar para ver de
        // relance qual esta fora da tela, sem ler rotulo nenhum.
        opacity: root.islandEnabled ? 1 : 0.55

        Row {
            spacing: 10

            Text {
                text: root.islandName
                color: root.palette.overSurface
                font.pixelSize: 14
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
            }

            // Apagar pede confirmacao, e a confirmacao e o proprio botao
            // trocando de rotulo. Um dialogo separado roubaria o foco de
            // uma janela que ja e um painel; aqui o segundo clique e no
            // mesmo lugar, e qualquer outro clique desiste.
            Chip {
                label: root.islandEnabled ? "on" : "off"
                active: root.islandEnabled
                anchors.verticalCenter: parent.verticalCenter
                onActivated: root.setEnabled(!root.islandEnabled)
            }

            Chip {
                label: "duplicate"
                anchors.verticalCenter: parent.verticalCenter
                onActivated: root.duplicate()
            }

            // Abrir e fechar nao e mais estado deste campo: e a altura do
            // painel, e a pagina precisa saber (0.527). Vem e vai pelo
            // par `renaming`/`setRenaming` que o module injeta.
            Chip {
                label: root.renaming ? "cancel" : "rename"
                active: root.renaming
                anchors.verticalCenter: parent.verticalCenter
                onActivated: root.setRenaming(!root.renaming)
            }

            Chip {
                id: removeChip
                property bool armed: false
                label: armed ? "really remove?" : "remove"
                active: armed
                anchors.verticalCenter: parent.verticalCenter
                onActivated: {
                    if (!armed) { armed = true; disarm.restart(); return; }
                    armed = false;
                    disarm.stop();
                    root.remove();
                }
            }

            // Sem isto, um "really remove?" esquecido na tela vira uma
            // armadilha: o proximo clique distraido apaga a island.
            Timer { id: disarm; interval: 4000; onTriggered: removeChip.armed = false }
        }

        // O aviso da decisao 14.1 aparece AO ABRIR o campo, e nao depois
        // de renomear: avisar quando ja nao da para desistir nao e aviso,
        // e noticia. A shell nao reescreve esses comandos sozinha — um
        // comando e texto livre (7.5), e adivinhar dentro dele estragaria
        // mais do que consertaria.
        Column {
            visible: root.renaming
            spacing: 4

            id: renameRow

            // O texto e o foco entram quando a linha abre, e nao no
            // clique: quem abre pode ser outro painel fechando o seu, e
            // ai nao ha clique nenhum aqui.
            //
            // E preciso das DUAS entradas. `onVisibleChanged` so dispara
            // numa MUDANCA, e um painel que nasce ja renomeando comeca
            // visivel — nao ha mudanca, e o campo ficava em branco.
            // Visto num render, nao deduzido.
            function prefill() {
                renameField.text = root.islandName;
                renameField.forceActiveFocus();
            }

            onVisibleChanged: if (visible) renameRow.prefill()
            Component.onCompleted: if (visible) renameRow.prefill()

            Row {
                spacing: 8

                Rectangle {
                    width: 180
                    height: 24
                    radius: 4
                    color: root.palette.surfaceContainerLowest
                    border.color: renameField.activeFocus ? root.palette.primary : root.palette.surfaceContainerHighest
                    border.width: 1
                    anchors.verticalCenter: parent.verticalCenter

                    TextInput {
                        id: renameField
                        anchors.fill: parent
                        anchors.margins: 5
                        color: root.palette.overSurface
                        font.pixelSize: 12
                        selectByMouse: true
                        onAccepted: {
                            root.setRenaming(false);
                            root.rename(text);
                        }
                    }
                }

                Chip {
                    label: "apply"
                    active: true
                    anchors.verticalCenter: parent.verticalCenter
                    onActivated: {
                        root.setRenaming(false);
                        root.rename(renameField.text);
                    }
                }
            }

            Text {
                visible: root.keybindsAtRisk.length > 0
                text: "⚠ these keybinds name \"" + root.islandName + "\" and will stop working: "
                      + root.keybindsAtRisk.join(", ") + ". Edit them yourself after renaming."
                color: root.palette.warning
                font.pixelSize: 10
                width: 420
                wrapMode: Text.WordWrap
            }

            Text {
                text: "Next duplicate would be called: " + root.copyName
                color: root.palette.outlineVariant
                font.pixelSize: 10
            }
        }

        Row {
            spacing: 8
            Text { text: "anchor:"; color: root.palette.overSurface; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
            Repeater {
                model: root.edges
                delegate: Chip {
                    required property string modelData
                    label: modelData
                    active: !!root.anchor[modelData]
                    onActivated: root.setAnchorEdge(modelData, !active)
                }
            }
        }

        Row {
            spacing: 16
            Stepper {
                label: "offset x"
                value: root.offset.x ?? 0
                onDecremented: root.nudgeOffset("x", -1)
                onIncremented: root.nudgeOffset("x", 1)
            }
            Stepper {
                label: "offset y"
                value: root.offset.y ?? 0
                onDecremented: root.nudgeOffset("y", -1)
                onIncremented: root.nudgeOffset("y", 1)
            }
        }

        Row {
            spacing: 16
            Stepper {
                label: "size w"
                value: root.size.w ?? 1
                onDecremented: root.nudgeSize("w", -1)
                onIncremented: root.nudgeSize("w", 1)
            }
            Stepper {
                label: "size h"
                value: root.size.h ?? 1
                onDecremented: root.nudgeSize("h", -1)
                onIncremented: root.nudgeSize("h", 1)
            }
            Stepper {
                label: "gap"
                value: root.gap
                onDecremented: root.nudgeGap(-1)
                onIncremented: root.nudgeGap(1)
            }
        }

        Row {
            spacing: 8
            Text { text: "layer:"; color: root.palette.overSurface; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
            Repeater {
                model: root.layers
                delegate: Chip {
                    required property string modelData
                    label: modelData
                    active: modelData === root.islandLayer
                    onActivated: root.setLayer(modelData)
                }
            }
        }

        Row {
            spacing: 8
            Text { text: "page:"; color: root.palette.overSurface; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
            // Desvestir: de volta ao estado empty sem apagar a island. So
            // existe desde a 0.522 — antes, vestir nao tinha volta.
            Chip {
                label: "none"
                active: root.pageName === ""
                onActivated: root.clearPage()
            }
            Repeater {
                model: root.pageNames
                delegate: Chip {
                    required property string modelData
                    label: modelData
                    active: modelData === root.pageName
                    onActivated: root.setPage(modelData)
                }
            }
        }

        Row {
            spacing: 8
            Text { text: "autohide:"; color: root.palette.overSurface; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
            Chip {
                label: root.autohide ? "on" : "off"
                active: root.autohide
                onActivated: root.setAutohide(!root.autohide)
            }
            Repeater {
                model: root.autohideModes
                delegate: Chip {
                    required property string modelData
                    label: modelData
                    active: modelData === root.autohideMode
                    onActivated: root.setAutohideMode(modelData)
                }
            }
        }
    }
}
