import QtQuick

// A unica face de vtnc.dependencies-view.
//
// O que ela mostra, e por que: um item que falta nao e um erro. A frase
// de topo diz isso antes de qualquer lista, porque um "missing" sozinho
// na tela faria qualquer um achar que a shell parou — e ela nao parou.
Rectangle {
    required property var palette

    id: root

    required property var dependencies
    required property string summary
    required property bool loaded
    required property string expanded
    required property var toggle
    required property var recheck

    color: root.palette.surfaceContainer
    border.color: root.palette.surfaceContainerHighest
    border.width: 1
    radius: 4

    Column {
        id: body
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 10
        spacing: 8

        Row {
            spacing: 8

            Text {
                text: root.loaded ? root.summary : "Checking…"
                color: root.palette.overSurface
                font.pixelSize: 13
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
            }

            Rectangle {
                width: 80
                height: 24
                radius: 12
                color: root.palette.surfaceContainerHighest
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.centerIn: parent
                    text: "recheck"
                    color: root.palette.overSurface
                    font.pixelSize: 12
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.recheck()
                }
            }
        }

        Text {
            text: "Nothing here blocks vtnc. Run it without any of these if you like — "
                  + "each line says what you lose, and nothing else changes."
            width: parent.width
            wrapMode: Text.WordWrap
            color: root.palette.overSurface
            opacity: 0.7
            font.pixelSize: 11
        }

        Repeater {
            model: root.dependencies

            Rectangle {
                required property var modelData

                readonly property bool open: root.expanded === modelData.name
                // `found` é tristate: null quer dizer que não deu para
                // conferir, e acusar falta que pode não existir seria
                // pior do que dizer que não se sabe.
                readonly property bool unknown: modelData.found === null
                                                || modelData.found === undefined

                width: body.width
                height: inner.height + 16
                radius: 4
                color: root.palette.surfaceContainerLowest

                Column {
                    id: inner
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8
                    spacing: 6

                    Row {
                        spacing: 8

                        Text {
                            text: parent.parent.parent.unknown ? "?"
                                  : (modelData.found ? "✓" : "–")
                            color: parent.parent.parent.unknown ? root.palette.warning
                                   : (modelData.found ? root.palette.success : root.palette.warning)
                            font.pixelSize: 13
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: modelData.name
                            color: root.palette.overSurface
                            font.pixelSize: 12
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: modelData.need
                            color: root.palette.overSurface
                            opacity: 0.6
                            font.pixelSize: 11
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Rectangle {
                            width: 62
                            height: 22
                            radius: 11
                            color: parent.parent.parent.open ? root.palette.primary
                                                             : root.palette.surfaceContainerHighest
                            anchors.verticalCenter: parent.verticalCenter

                            Text {
                                anchors.centerIn: parent
                                text: parent.parent.parent.parent.open ? "less" : "more"
                                color: parent.parent.parent.parent.open ? root.palette.overPrimary
                                                                        : root.palette.overSurface
                                font.pixelSize: 11
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.toggle(modelData.name)
                            }
                        }
                    }

                    Text {
                        visible: parent.parent.open
                        width: inner.width
                        wrapMode: Text.WordWrap
                        text: modelData.what
                        color: root.palette.overSurface
                        font.pixelSize: 11
                    }

                    // O que se perde. É o motivo de este bloco existir
                    // sem severidade: isto diz ao usuário se ele se
                    // importa, e "optional: true" não diria nada.
                    Text {
                        visible: parent.parent.open
                        width: inner.width
                        wrapMode: Text.WordWrap
                        text: "Without it: " + (modelData.breaks ?? []).join(" ")
                        color: root.palette.overSurface
                        opacity: 0.8
                        font.pixelSize: 11
                    }

                    Text {
                        visible: parent.parent.open && modelData.hint !== ""
                        width: inner.width
                        wrapMode: Text.WordWrap
                        text: "Install: " + modelData.hint
                        color: root.palette.overSurface
                        opacity: 0.8
                        font.pixelSize: 11
                        font.family: "monospace"
                    }

                    Text {
                        visible: parent.parent.open
                        width: inner.width
                        wrapMode: Text.WordWrap
                        text: "Asked for by: " + (modelData.wantedBy ?? []).join(", ")
                        color: root.palette.overSurface
                        opacity: 0.6
                        font.pixelSize: 11
                    }
                }
            }
        }
    }
}
