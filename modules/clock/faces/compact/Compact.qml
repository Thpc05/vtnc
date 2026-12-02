import QtQuick

// A visibly different look from Digital, so the two faces are tellable
// apart at a glance in the visual test: a small rounded pill.
//
// Cutting the seconds used to be hard-coded here (`time.slice(0, 5)`) —
// it was an option in disguise, and since 0.510 it is a real one, declared
// in this face's meta. Ver o comentario em Digital.qml sobre o canal
// `options`.
Rectangle {
    // As cores da shell (0.526), entregues pelo module. Uma face nao
    // importa o tema — ela importa so QtQuick (3.5b) e recebe tudo por
    // propriedade, que e tambem o unico canal que atravessa a fronteira
    // de um plugin de terceiro.
    required property var palette

    id: root

    required property string time
    required property var options

    readonly property string shownTime: options.showSeconds ? time : time.slice(0, 5)

    radius: height / 2
    color: options.fill

    Text {
        anchors.centerIn: parent
        text: root.shownTime
        color: root.palette.overSurface
        font.pixelSize: 14
        font.bold: true
    }
}
