import QtQuick

// A unica face de vtnc.page-revert: um botao e a razao por que ele esta
// desligado, quando esta.
//
// Mostrar o MOTIVO e o ponto. A 6.2 deixa um preset ser parcial, entao
// "este preset nao tinha esta parte" vai acontecer o tempo todo, e um
// botao apagado sem explicacao faria o usuario procurar defeito onde nao
// ha.
Rectangle {
    required property var palette

    id: root

    required property string pageName
    required property string presetName
    required property string problem
    required property var revert

    readonly property bool ready: root.problem === ""

    color: root.palette.surfaceContainer
    border.color: root.palette.surfaceContainerHighest
    border.width: 1
    radius: 4

    Row {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: 10
        spacing: 8

        Rectangle {
            width: 90
            height: 24
            radius: 12
            opacity: root.ready ? 1 : 0.45
            color: root.ready ? root.palette.primary : root.palette.surfaceContainerHighest
            anchors.verticalCenter: parent.verticalCenter

            Text {
                anchors.centerIn: parent
                text: "revert"
                color: root.ready ? root.palette.overPrimary : root.palette.overSurface
                font.pixelSize: 12
            }

            MouseArea {
                anchors.fill: parent
                onClicked: if (root.ready) root.revert()
            }
        }

        Text {
            width: parent.width - 110
            wrapMode: Text.WordWrap
            text: root.ready
                  ? "Puts this page back to the preset \"" + root.presetName + "\". Everything else stays."
                  : root.problem
            color: root.ready ? root.palette.overSurface : root.palette.warning
            opacity: root.ready ? 0.7 : 1
            font.pixelSize: 11
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
