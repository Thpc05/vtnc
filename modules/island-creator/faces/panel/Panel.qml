import QtQuick

// A unica face de vtnc.island-creator: um botao e, quando nao ha island
// nenhuma, a frase que explica o que esta acontecendo.
//
// O estado vazio e o ponto da 0.521. Uma pagina em branco nao diz se a
// shell esta quebrada ou se simplesmente nao ha nada ainda, e a resposta
// certa e a segunda.
Rectangle {
    id: root

    required property int count
    required property string nextName
    required property var create

    // O mesmo painel das outras linhas da pagina. Sem ele esta linha
    // flutuava solta sobre o fundo, parecendo de outra tela.
    color: "#262626"
    border.color: "#3a3a3a"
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
            color: newArea.containsMouse ? "#4a7eb5" : "#3a6ea5"
            anchors.verticalCenter: parent.verticalCenter

            Text {
                id: newText
                anchors.centerIn: parent
                text: "new island"
                color: "white"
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
            color: root.count === 0 ? "#cccccc" : "#777777"
            font.pixelSize: 11
            width: root.width - newText.implicitWidth - 54
            wrapMode: Text.WordWrap
        }
    }
}
