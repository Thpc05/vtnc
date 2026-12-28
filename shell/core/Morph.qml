import QtQuick

// Animação cega do tamanho: segue o alvo, partindo sempre do tamanho atual.
// Não sabe o que há dentro nem por que o alvo mudou.
QtObject {
    id: root

    required property real targetWidth
    required property real targetHeight
    required property int duration // ms; 0 = sem animação
    required property real bounce // overshoot de Easing.OutBack; 0 = sem bounce

    // Tamanho a desenhar agora.
    property real width: targetWidth
    property real height: targetHeight

    // O primeiro tamanho aparece direto, sem animação.
    property bool ready: false

    Behavior on width {
        enabled: root.ready && root.duration > 0
        NumberAnimation {
            duration: root.duration
            easing.type: Easing.OutBack
            easing.overshoot: root.bounce
        }
    }

    Behavior on height {
        enabled: root.ready && root.duration > 0
        NumberAnimation {
            duration: root.duration
            easing.type: Easing.OutBack
            easing.overshoot: root.bounce
        }
    }

    Component.onCompleted: Qt.callLater(() => root.ready = true)
}
