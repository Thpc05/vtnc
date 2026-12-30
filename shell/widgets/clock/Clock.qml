import QtQuick
import Quickshell

// Clock. Option: "format", in Qt.formatDateTime's pattern (e.g. "HH:mm").
Text {
    id: root

    required property var options
    required property color foreground
    required property var theme

    readonly property string format: options.format || "HH:mm"

    text: Qt.formatDateTime(clock.date, format)
    color: foreground
    font.pixelSize: root.theme.fontSize
    // Digits of equal width: the island doesn't change size every minute.
    font.features: ({
            "tnum": 1
        })

    SystemClock {
        id: clock
        precision: root.format.includes("s") ? SystemClock.Seconds : SystemClock.Minutes
    }
}
