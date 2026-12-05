import QtQuick

// A unica face de vtnc.services-view.
//
// Um service DESLIGADO e o estado normal, nao um problema: ele so liga
// quando um widget visivel precisa dele. A tela diz isso, porque uma
// lista cheia de "off" sem explicacao parece avaria.
Rectangle {
    required property var palette

    id: root

    required property var services

    color: root.palette.surfaceContainer
    border.color: root.palette.surfaceContainerHighest
    border.width: 1
    radius: 4

    readonly property int runningCount: root.services.filter((s) => s.running).length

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
                text: root.services.length === 0 ? "No plugin provides a service."
                      : root.runningCount + " of " + root.services.length + " running"
                color: root.palette.overSurface
                font.pixelSize: 13
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Text {
            text: "A service runs only while a visible widget needs it, so \"off\" is the "
                  + "normal state here, not a fault. This list is live: change a page on "
                  + "an island and watch it switch."
            width: parent.width
            wrapMode: Text.WordWrap
            color: root.palette.overSurface
            opacity: 0.7
            font.pixelSize: 11
        }

        Repeater {
            model: root.services

            Rectangle {
                required property var modelData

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
                    spacing: 4

                    Row {
                        spacing: 8

                        Rectangle {
                            width: 8
                            height: 8
                            radius: 4
                            color: modelData.running ? root.palette.success
                                                     : root.palette.surfaceContainerHighest
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: modelData.title && modelData.title !== "" ? modelData.title : modelData.name
                            color: root.palette.overSurface
                            font.pixelSize: 12
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: modelData.name
                            color: root.palette.overSurface
                            opacity: 0.6
                            font.pixelSize: 11
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    // QUEM segura, e nao quantos. "2" nao ajuda ninguem a
                    // achar a page que não largou o service.
                    Text {
                        text: modelData.running
                              ? "held by: " + (modelData.heldBy ?? []).join(", ")
                              : "off — nothing visible needs it"
                        width: inner.width
                        wrapMode: Text.WordWrap
                        color: root.palette.overSurface
                        opacity: 0.75
                        font.pixelSize: 11
                    }
                }
            }
        }
    }
}
