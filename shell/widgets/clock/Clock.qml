import QtQuick
import Quickshell

// Relógio. Opção: "format", no padrão de Qt.formatDateTime (ex.: "HH:mm").
Text {
    id: root

    required property var options
    required property color foreground

    readonly property string format: options.format || "HH:mm"

    text: Qt.formatDateTime(clock.date, format)
    color: foreground
    font.pixelSize: 15
    // Algarismos de mesma largura: a island não muda de tamanho a cada minuto.
    font.features: ({
            "tnum": 1
        })

    SystemClock {
        id: clock
        precision: root.format.includes("s") ? SystemClock.Seconds : SystemClock.Minutes
    }
}
