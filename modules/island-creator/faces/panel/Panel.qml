import QtQuick

// A unica face de vtnc.island-creator: um botao e, quando nao ha island
// nenhuma, a frase que explica o que esta acontecendo.
//
// O estado vazio e o ponto da 0.521. Uma pagina em branco nao diz se a
// shell esta quebrada ou se simplesmente nao ha nada ainda, e a resposta
// certa e a segunda.
Rectangle {
    // As cores da shell (0.526), entregues pelo module. Uma face nao
    // importa o tema — ela importa so QtQuick (3.5b) e recebe tudo por
    // propriedade, que e tambem o unico canal que atravessa a fronteira
    // de um plugin de terceiro.
    required property var palette

    id: root

    required property int count
    required property string nextName
    required property var create

    // O mesmo painel das outras linhas da pagina. Sem ele esta linha
    // flutuava solta sobre o fundo, parecendo de outra tela.
    color: root.palette.surfaceContainer
    border.color: root.palette.surfaceContainerHighest
    border.width: 1
    radius: 4

    Row {
        anchors.margins: 10
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        Rectangle {
            width: newText.implicitWidth + 24
            height: 26
            radius: 13
            // O hover sai do PROPRIO token, clareado, e nao de um
            // segundo azul escrito a mao: assim ele acompanha o tema em
            // vez de descolar dele no dia em que o primary mudar.
            color: newArea.containsMouse
                ? Qt.lighter(root.palette.primary, 1.15)
                : root.palette.primary
            anchors.verticalCenter: parent.verticalCenter

            Text {
                id: newText
                anchors.centerIn: parent
                text: "new island"
                color: root.palette.overPrimary
                font.pixelSize: 12
            }

            MouseArea {
                id: newArea
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.create()
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.count === 0
                ? "No islands yet. A new one appears at the top of the screen as a small dot until you give it a page."
                : "Next name: " + root.nextName
            color: root.count === 0 ? root.palette.overSurface : root.palette.outline
            font.pixelSize: 11
            width: root.width - newText.implicitWidth - 54
            wrapMode: Text.WordWrap
        }
    }
}
