import QtQuick

// The only face for vtnc.autohide-settings: one Stepper for the global
// trigger distance (decision 3.5b — everything the module hands it is
// listed here).
Rectangle {
    // As cores da shell (0.526), entregues pelo module. Uma face nao
    // importa o tema — ela importa so QtQuick (3.5b) e recebe tudo por
    // propriedade, que e tambem o unico canal que atravessa a fronteira
    // de um plugin de terceiro.
    required property var palette

    id: root

    required property int distance
    required property var nudgeDistance

    color: root.palette.surfaceContainer
    border.color: root.palette.surfaceContainerHighest
    border.width: 1
    radius: 4

    Row {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        Text {
            text: "autohide trigger distance (cells):"
            color: root.palette.overSurface
            font.pixelSize: 12
            anchors.verticalCenter: parent.verticalCenter
        }
        Rectangle {
            id: decrementButton
            width: 20; height: 20; radius: 3; color: root.palette.surfaceContainerHighest
            anchors.verticalCenter: parent.verticalCenter
            Text { anchors.centerIn: parent; text: "-"; color: root.palette.overSurface }
            MouseArea { anchors.fill: parent; onClicked: root.nudgeDistance(-1) }
        }
        Text {
            text: root.distance
            color: root.palette.overSurface
            font.pixelSize: 12
            width: 24
            horizontalAlignment: Text.AlignHCenter
            anchors.verticalCenter: parent.verticalCenter
        }
        Rectangle {
            id: incrementButton
            width: 20; height: 20; radius: 3; color: root.palette.surfaceContainerHighest
            anchors.verticalCenter: parent.verticalCenter
            Text { anchors.centerIn: parent; text: "+"; color: root.palette.overSurface }
            MouseArea { anchors.fill: parent; onClicked: root.nudgeDistance(1) }
        }
    }
}
