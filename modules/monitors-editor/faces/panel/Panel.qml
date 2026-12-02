import QtQuick

// A unica face de vtnc.monitors-editor. Uma linha por tela: o fator de
// celula, a politica (1c.4) e, quando a politica usa lista, as islands
// para marcar.
Item {
    // As cores da shell (0.526), entregues pelo module. Uma face nao
    // importa o tema — ela importa so QtQuick (3.5b) e recebe tudo por
    // propriedade, que e tambem o unico canal que atravessa a fronteira
    // de um plugin de terceiro.
    required property var palette

    id: root

    required property var monitors
    required property var islandNames
    required property var policies
    required property int baseCell
    required property var nudgeFactor
    required property var setPolicy
    required property var toggleIsland

    component Chip: Rectangle {
        id: chip
        property string label
        property bool active
        property bool enabled: true
        signal activated

        width: chipText.implicitWidth + 20
        height: 22
        radius: 11
        color: !chip.enabled ? root.palette.surfaceContainerHigh : (chip.active ? root.palette.primary : root.palette.surfaceContainerHigh)
        opacity: chip.enabled ? 1 : 0.5

        Text {
            id: chipText
            anchors.centerIn: parent
            text: chip.label
            color: chip.active && chip.enabled
                ? root.palette.overPrimary
                : root.palette.overSurface
            font.pixelSize: 11
        }

        MouseArea {
            anchors.fill: parent
            enabled: chip.enabled
            onClicked: chip.activated()
        }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: column.implicitHeight
        clip: true

        Column {
            id: column
            width: parent.width
            spacing: 8

            Repeater {
                model: root.monitors

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    readonly property bool usesList: modelData.policy !== "all"

                    width: column.width
                    // A altura vem da altura REAL do conteudo, e nao da
                    // implicita: com um Flow dentro, a implicita e
                    // calculada antes de ele quebrar as linhas, e a
                    // ultima linha do painel saia cortada.
                    height: body.height + 20
                    color: root.palette.surfaceContainer
                    border.color: root.palette.surfaceContainerHighest
                    border.width: 1
                    radius: 4

                    Column {
                        id: body
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 10
                        spacing: 6

                        // Desligada, o CONTEUDO apaga, e nao o painel.
                        // Baixar a opacidade do painel o mistura com o
                        // fundo claro da Settings e clareia o texto ate
                        // ele sumir — medido num render. Apagando so o
                        // conteudo, ele desbota contra o painel escuro,
                        // que e o que se queria.
                        //
                        // Ela continua editavel: configurar a tela de
                        // casa estando no escritorio e o caso normal.
                        opacity: row.modelData.connected ? 1 : 0.6

                        Row {
                            spacing: 8

                            Text {
                                text: row.modelData.name
                                color: root.palette.overSurface
                                font.pixelSize: 13
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                text: row.modelData.connected ? "connected" : "not connected right now"
                                color: row.modelData.connected ? root.palette.success : root.palette.overSurfaceVariant
                                font.pixelSize: 10
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        // O fator nunca aparece sozinho: ele so quer dizer
                        // alguma coisa junto do pixel que ele produz.
                        Row {
                            spacing: 6

                            Text {
                                text: "cell factor:"
                                color: root.palette.overSurface
                                font.pixelSize: 12
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Chip { label: "-"; onActivated: root.nudgeFactor(row.modelData.name, -0.05) }
                            Text {
                                text: row.modelData.factor.toFixed(2)
                                color: root.palette.overSurface
                                font.pixelSize: 12
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Chip { label: "+"; onActivated: root.nudgeFactor(row.modelData.name, 0.05) }
                            Text {
                                text: "= " + row.modelData.cellPx + " px per cell (base " + root.baseCell + ")"
                                color: root.palette.outline
                                font.pixelSize: 10
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        Row {
                            spacing: 6

                            Text {
                                text: "islands:"
                                color: root.palette.overSurface
                                font.pixelSize: 12
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Repeater {
                                model: root.policies

                                delegate: Chip {
                                    required property string modelData
                                    label: modelData === "all" ? "show all"
                                         : (modelData === "block" ? "block chosen" : "only chosen")
                                    active: row.modelData.policy === modelData
                                    onActivated: root.setPolicy(row.modelData.name, modelData)
                                }
                            }
                        }

                        // A lista so aparece quando a politica a usa: com
                        // "show all" ela nao faria nada, e um controle que
                        // nao faz nada ensina errado.
                        Flow {
                            visible: row.usesList
                            width: body.width
                            spacing: 6

                            Repeater {
                                model: root.islandNames

                                delegate: Chip {
                                    required property string modelData
                                    label: modelData
                                    active: row.modelData.listed.indexOf(modelData) !== -1
                                    onActivated: root.toggleIsland(row.modelData.name, modelData)
                                }
                            }
                        }

                        Text {
                            visible: row.usesList && root.islandNames.length === 0
                            text: "No islands to choose from yet — make one on the Islands page."
                            color: root.palette.overSurfaceVariant
                            font.pixelSize: 10
                        }

                        // O resultado, e nao so a regra: e isto que diz ao
                        // usuario se ele conseguiu o que queria.
                        Text {
                            text: row.modelData.islands.length === 0
                                ? "Nothing shows on this screen."
                                : "Shows here: " + row.modelData.islands.join(", ")
                            color: row.modelData.islands.length === 0 ? root.palette.warning : root.palette.overSurfaceVariant
                            font.pixelSize: 10
                            width: body.width
                            wrapMode: Text.WordWrap
                        }
                    }
                }
            }
        }
    }
}
