import QtQuick

// A face da página Plugins. Duas metades: o que está instalado, e o que o
// banco oferece. Nenhuma delas sabe fazer nada — todas as ações são as
// funções que o module injetou, e todas elas chamam a CLI.
Rectangle {
    // As cores da shell (0.526), entregues pelo module. Uma face nao
    // importa o tema — ela importa so QtQuick (3.5b) e recebe tudo por
    // propriedade, que e tambem o unico canal que atravessa a fronteira
    // de um plugin de terceiro.
    required property var palette

    id: root

    required property var installed
    required property var offered
    required property var bankProblems
    required property bool bankDownloaded
    required property var previewUrlOf
    required property var isInstalled
    required property var refreshBank
    required property var install
    required property var setEnabled
    required property var remove
    required property string builtinId

    color: root.palette.surfaceContainer
    border.color: root.palette.surfaceContainerHighest
    border.width: 1
    radius: 4

    component Chip: Rectangle {
        id: chip
        property string label
        property bool active
        property bool enabled: true
        signal activated

        width: chipText.implicitWidth + 20
        height: 20
        radius: 10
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

    component Heading: Text {
        color: root.palette.overSurface
        font.pixelSize: 12
        font.bold: true
    }

    Flickable {
        anchors.fill: parent
        anchors.margins: 10
        contentHeight: column.implicitHeight
        clip: true

        Column {
            id: column
            width: parent.width
            spacing: 10

            // ------------------------------------------- instalados
            Heading { text: "Installed" }

            Repeater {
                model: root.installed

                delegate: Column {
                    id: pluginRow
                    required property var modelData
                    readonly property bool isBuiltin: modelData.id === root.builtinId

                    width: column.width
                    spacing: 3

                    Row {
                        spacing: 8

                        Text {
                            text: pluginRow.modelData.id
                            color: root.palette.overSurface
                            font.pixelSize: 12
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: pluginRow.modelData.version + " · " + pluginRow.modelData.author
                            color: root.palette.outline
                            font.pixelSize: 10
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Chip {
                            label: pluginRow.isBuiltin ? "built in"
                                 : (pluginRow.modelData.enabled ? "enabled" : "disabled")
                            active: pluginRow.modelData.enabled
                            // O embutido É a shell: desligá-lo desligaria a
                            // tela que o religaria (decisão 4.3).
                            enabled: !pluginRow.isBuiltin
                            onActivated: root.setEnabled(pluginRow.modelData.id, !pluginRow.modelData.enabled)
                        }
                        Chip {
                            label: "remove"
                            enabled: !pluginRow.isBuiltin
                            onActivated: root.remove(pluginRow.modelData.id)
                        }
                    }

                    // Por que um plugin não carregou, dito em voz alta: não
                    // desenhar é esconder o problema (mesma regra da 3.4d).
                    Repeater {
                        model: pluginRow.modelData.problems

                        delegate: Text {
                            required property var modelData
                            leftPadding: 12
                            text: "⚠ " + modelData
                            color: root.palette.warning
                            font.pixelSize: 10
                            width: column.width - 12
                            wrapMode: Text.WordWrap
                        }
                    }
                }
            }

            Rectangle { width: column.width; height: 1; color: root.palette.surfaceContainerHighest }

            // ------------------------------------------------ o banco
            Row {
                spacing: 8
                Heading { text: "Bank"; anchors.verticalCenter: parent.verticalCenter }
                Chip { label: "refresh"; onActivated: root.refreshBank() }
                Text {
                    text: "the only button here that uses the network"
                    color: root.palette.outline
                    font.pixelSize: 10
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Text {
                visible: !root.bankDownloaded
                text: "The bank has not been downloaded yet. Press refresh, or run: vtnc bank refresh"
                color: root.palette.overSurfaceVariant
                font.pixelSize: 11
                width: column.width
                wrapMode: Text.WordWrap
            }

            Repeater {
                model: root.offered

                delegate: Rectangle {
                    id: offerRow
                    required property var modelData
                    readonly property bool here: root.isInstalled(modelData.id)

                    width: column.width
                    height: offerBody.implicitHeight + 16
                    color: root.palette.surfaceContainerHigh
                    radius: 4

                    Row {
                        id: offerBody
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 10

                        // O preview é um arquivo da cópia local do banco.
                        // Nada é buscado da rede para desenhar isto.
                        Rectangle {
                            width: 72
                            height: 48
                            color: root.palette.surfaceContainerLowest
                            radius: 3

                            Image {
                                anchors.fill: parent
                                anchors.margins: 1
                                source: root.previewUrlOf(offerRow.modelData)
                                fillMode: Image.PreserveAspectCrop
                                visible: status === Image.Ready
                            }
                            Text {
                                anchors.centerIn: parent
                                visible: !offerRow.modelData.preview
                                text: "no\npreview"
                                horizontalAlignment: Text.AlignHCenter
                                color: root.palette.outlineVariant
                                font.pixelSize: 9
                            }
                        }

                        Column {
                            spacing: 3
                            width: offerBody.width - 72 - 10

                            Row {
                                spacing: 8
                                Text {
                                    text: offerRow.modelData.title
                                    color: root.palette.overSurface
                                    font.pixelSize: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: "by " + offerRow.modelData.author
                                    color: root.palette.outline
                                    font.pixelSize: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            Text {
                                text: offerRow.modelData.summary
                                color: root.palette.overSurfaceVariant
                                font.pixelSize: 10
                                width: parent.width
                                wrapMode: Text.WordWrap
                            }

                            // O que o plugin DECLARA fazer (decisão 4.5),
                            // mostrado antes do botão de baixar e não
                            // depois. Declaração do autor, não medida da
                            // shell: a confiança vem da revisão (4.6).
                            Text {
                                visible: offerRow.modelData.capabilities.length > 0
                                text: "declares: " + offerRow.modelData.capabilities.join(", ")
                                color: root.palette.warning
                                font.pixelSize: 10
                                width: parent.width
                                wrapMode: Text.WordWrap
                            }

                            Text {
                                text: "added " + offerRow.modelData.created
                                      + " · updated " + offerRow.modelData.updated
                                color: root.palette.outlineVariant
                                font.pixelSize: 9
                            }

                            // O botão vem DEPOIS das capacidades, e não
                            // antes. A 4.5 manda mostrar o que o plugin
                            // declara "antes de confirmar", e um botão
                            // acima da declaração é um botão que se
                            // clica sem ter lido.
                            Chip {
                                label: offerRow.here ? "installed" : "download"
                                active: offerRow.here
                                enabled: !offerRow.here
                                onActivated: root.install(offerRow.modelData.id)
                            }
                        }
                    }
                }
            }

            Repeater {
                model: root.bankProblems

                delegate: Text {
                    required property var modelData
                    text: "⚠ bank entry rejected — " + modelData
                    color: root.palette.warning
                    font.pixelSize: 10
                    width: column.width
                    wrapMode: Text.WordWrap
                }
            }
        }
    }
}
