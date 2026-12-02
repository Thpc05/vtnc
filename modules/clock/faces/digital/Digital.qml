import QtQuick

// The face: big, plain text. What the module hands it is `time` (decision
// 3.5b, published in the module's meta) plus `options`, the framework
// channel every face gets (decision 3.4).
//
// The face never reads or writes configuration, and never decides what a
// valid option value is: `options` arrives already resolved against the
// defaults this face's own meta declared, with colour roles already
// turned into colours (decision 3.4d — the face describes, the shell
// decides). So nothing here has to guard against a bad value.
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

    color: root.palette.surfaceContainerLow

    Text {
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: options.align === "left" ? parent.left : undefined
        anchors.right: options.align === "right" ? parent.right : undefined
        anchors.horizontalCenter: options.align === "center" ? parent.horizontalCenter : undefined
        anchors.leftMargin: 4
        anchors.rightMargin: 4

        text: root.shownTime
        color: root.options.color
        font.pixelSize: root.options.fontSize
    }
}
