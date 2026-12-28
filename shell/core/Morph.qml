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

    // Impulsos no sentido do morph, um por eixo: vão de 0 até no máximo 1 (ao
    // encolher) ou -1 (ao crescer) e voltam. Quem desenha decide a direção e
    // quantos pixels valem.
    readonly property real recoilX: horizontal.value
    readonly property real recoilY: vertical.value

    // Parte do tamanho na tela, que pode estar no meio de outro morph.
    onTargetWidthChanged: {
        if (ready && duration > 0)
            horizontal.push(width, targetWidth);
    }
    onTargetHeightChanged: {
        if (ready && duration > 0)
            vertical.push(height, targetHeight);
    }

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

    property Impulse horizontal: Impulse {
        time: root.duration
    }
    property Impulse vertical: Impulse {
        time: root.duration
    }

    component Impulse: SequentialAnimation {
        id: impulse

        required property int time // ms, ida e volta
        property real value: 0

        // Distância, em px, a partir da qual o impulso é inteiro. Abaixo dela,
        // ele é proporcional.
        readonly property int fullDistance: 200

        function push(from, to) {
            rise.to = Math.max(-1, Math.min(1, (from - to) / fullDistance));
            restart();
        }

        // O pico coincide com a chegada ao tamanho alvo, na metade do morph.
        NumberAnimation {
            id: rise
            target: impulse
            property: "value"
            duration: impulse.time / 2
            easing.type: Easing.OutSine
        }
        NumberAnimation {
            target: impulse
            property: "value"
            to: 0
            duration: impulse.time / 2
            easing.type: Easing.InOutSine
        }
    }

    Component.onCompleted: Qt.callLater(() => ready = true)
}
