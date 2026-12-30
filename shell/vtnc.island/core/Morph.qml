import QtQuick

// Blind size animation: follows the target, always starting from the current size.
// Doesn't know what is inside or why the target changed.
QtObject {
    id: root

    required property real targetWidth
    required property real targetHeight
    required property int duration // ms; 0 = no animation
    required property real bounce // overshoot of Easing.OutBack; 0 = no bounce

    // Size to draw now.
    property real width: targetWidth
    property real height: targetHeight

    // Impulses in the morph's direction, one per axis: they go from 0 to at most 1
    // (when shrinking) or -1 (when growing) and come back. Whoever draws decides
    // the direction and how many pixels they are worth.
    readonly property real recoilX: horizontal.value
    readonly property real recoilY: vertical.value

    // Starts from the size on screen, which may be in the middle of another morph.
    onTargetWidthChanged: {
        if (ready && duration > 0)
            horizontal.push(width, targetWidth);
    }
    onTargetHeightChanged: {
        if (ready && duration > 0)
            vertical.push(height, targetHeight);
    }

    // The first size shows up directly, without animation.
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

        required property int time // ms, there and back
        property real value: 0

        // Distance, in px, from which the impulse is full. Below it, it is
        // proportional.
        readonly property int fullDistance: 200

        function push(from, to) {
            rise.to = Math.max(-1, Math.min(1, (from - to) / fullDistance));
            restart();
        }

        // The peak matches the arrival at the target size, halfway through the morph.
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
