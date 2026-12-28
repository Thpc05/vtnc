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

    // Impulso no sentido do morph: vai de 0 a 1 (ao encolher) ou a -1 (ao
    // crescer) e volta. Quem desenha decide a direção e a distância.
    property real recoil: 0

    onTargetWidthChanged: Qt.callLater(checkRecoil)
    onTargetHeightChanged: Qt.callLater(checkRecoil)

    // Só quando a área alvo muda de verdade: o texto do relógio varia 1 ou 2 px.
    // Compara com o alvo anterior; o tamanho atual pode estar no meio do morph.
    property real lastArea: 0

    function checkRecoil() {
        const ratio = targetWidth * targetHeight / lastArea;
        lastArea = targetWidth * targetHeight;
        if (!ready || duration === 0 || bounce === 0 || (ratio > 0.9 && ratio < 1.1))
            return;
        recoilOut.to = ratio < 1 ? 1 : -1;
        recoilAnimation.restart();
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

    // O pico coincide com a chegada ao tamanho alvo, na metade do morph.
    property SequentialAnimation recoilAnimation: SequentialAnimation {
        NumberAnimation {
            id: recoilOut
            target: root
            property: "recoil"
            duration: root.duration / 2
            easing.type: Easing.OutSine
        }
        NumberAnimation {
            target: root
            property: "recoil"
            to: 0
            duration: root.duration / 2
            easing.type: Easing.InOutSine
        }
    }

    Component.onCompleted: Qt.callLater(() => {
        lastArea = targetWidth * targetHeight;
        ready = true;
    })
}
