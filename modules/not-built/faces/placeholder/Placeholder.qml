import QtQuick

Rectangle {
    // As cores da shell (0.526), entregues pelo module. Uma face nao
    // importa o tema — ela importa so QtQuick (3.5b) e recebe tudo por
    // propriedade, que e tambem o unico canal que atravessa a fronteira
    // de um plugin de terceiro.
    required property var palette

    id: root

    required property string pageName

    color: root.palette.surfaceContainerLow

    Text {
        anchors.centerIn: parent
        text: root.pageName + " hasn't been built yet."
        color: root.palette.overSurfaceVariant
        font.pixelSize: 16
    }
}
