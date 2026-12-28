import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Mostra o volume ou o brilho, o que mudou por último, por 1,5 s. Fora disso não
// quer aparecer ("wantsShow"), mas continua atento. Sem opções.
Item {
    id: root

    required property var options
    required property color foreground

    // Lido pelo group que o contém. Não segue "hide.running": "restart()" o
    // desliga e liga, e o group fecharia e reabriria a cada mudança.
    property bool wantsShow: false

    property string kind: "volume" // "volume" ou "brightness"
    property real level: 0 // 0 a 1; acima disso a barra só fica cheia
    property bool muted: false

    implicitWidth: 128
    // A altura de uma linha, igual à do relógio.
    implicitHeight: line.implicitHeight

    function show(kind, level, muted) {
        root.kind = kind;
        root.level = level;
        root.muted = muted;
        root.wantsShow = true;
        hide.restart();
    }

    Timer {
        id: hide
        interval: 1500
        onTriggered: root.wantsShow = false
    }

    // Volume da saída padrão.

    readonly property PwNode sink: Pipewire.defaultAudioSink
    // Nulo enquanto os valores não valem. "audio.volume" já está na escala do
    // wpctl (1 = 100%).
    readonly property var volume: sink !== null && sink.ready && sink.audio !== null
        ? ({ sink: sink.id, percent: Math.round(sink.audio.volume * 100), muted: sink.audio.muted })
        : null
    property var lastVolume: null

    // Só avisa quando a mesma saída muda: a primeira leitura e a troca de saída
    // apenas guardam o valor.
    onVolumeChanged: {
        const last = lastVolume;
        lastVolume = volume;
        if (volume && last && volume.sink === last.sink && (volume.percent !== last.percent || volume.muted !== last.muted))
            show("volume", volume.percent / 100, volume.muted);
    }

    PwObjectTracker {
        objects: [root.sink]
    }

    // Brilho: cada dispositivo de /sys/class/backlight. O kernel avisa as mudanças
    // (de qualquer programa ou do próprio aparelho) por um evento do udev.

    readonly property string backlightPath: "/sys/class/backlight"
    property var backlights: []

    Process {
        running: true
        command: ["ls", "-1", root.backlightPath]
        stdout: StdioCollector {
            onStreamFinished: root.backlights = text.split("\n").filter(name => name !== "")
        }
    }

    Instantiator {
        id: devices
        model: root.backlights

        QtObject {
            id: device

            required property string modelData
            property int last: -1

            function read() {
                current.reload();
            }

            property FileView maximum: FileView {
                path: root.backlightPath + "/" + device.modelData + "/max_brightness"
                blockLoading: true
                printErrors: false
            }

            property FileView current: FileView {
                path: root.backlightPath + "/" + device.modelData + "/brightness"
                printErrors: false
                onLoaded: {
                    const value = parseInt(text());
                    const max = parseInt(device.maximum.text());
                    if (!(value >= 0 && max > 0))
                        return;
                    const changed = device.last >= 0 && device.last !== value;
                    device.last = value;
                    if (changed)
                        root.show("brightness", value / max, false);
                }
            }
        }
    }

    // Sem dispositivo de brilho, nem começa.
    Process {
        running: root.backlights.length > 0
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=backlight"]
        stdout: SplitParser {
            // "UDEV  [123.456] change   /devices/.../<nome> (backlight)"
            onRead: line => {
                const match = line.match(/\/([^\/\s]+)\s+\(backlight\)$/);
                for (let i = 0; match && i < devices.count; i++) {
                    if (devices.objectAt(i).modelData === match[1])
                        devices.objectAt(i).read();
                }
            }
        }
        onExited: code => console.warn("vtnc: osd: o aviso de brilho parou (udevadm saiu com " + code + ").")
    }

    // Desenho.

    Text {
        id: line
        visible: false
        text: "0"
        font.pixelSize: 15
    }

    Item {
        id: icon

        width: 16
        height: 16
        anchors.verticalCenter: parent.verticalCenter

        // Alto-falante, com uma ou duas ondas, ou um "x" quando mudo.
        Shape {
            anchors.fill: parent
            visible: root.kind === "volume"
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: "transparent"
                fillColor: root.foreground
                PathSvg {
                    path: "M 1 5.5 L 4 5.5 L 8 2 L 8 14 L 4 10.5 L 1 10.5 Z"
                }
            }

            ShapePath {
                strokeColor: root.foreground
                strokeWidth: 1.4
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathSvg {
                    path: root.muted ? "M 10.5 6 L 14.5 10 M 14.5 6 L 10.5 10"
                        : root.level <= 0 ? ""
                        : root.level < 0.5 ? "M 10.5 5.5 A 3.5 3.5 0 0 1 10.5 10.5"
                        : "M 10.5 5.5 A 3.5 3.5 0 0 1 10.5 10.5 M 12 3 A 6.5 6.5 0 0 1 12 13"
                }
            }
        }

        // Sol.
        Item {
            anchors.fill: parent
            visible: root.kind === "brightness"

            Rectangle {
                anchors.centerIn: parent
                width: 7
                height: 7
                radius: 3.5
                color: root.foreground
            }

            Repeater {
                model: 8

                Item {
                    required property int index

                    anchors.fill: parent
                    rotation: index * 45

                    Rectangle {
                        x: 7.25
                        y: 0.5
                        width: 1.5
                        height: 2.5
                        radius: 0.75
                        color: root.foreground
                        antialiasing: true
                    }
                }
            }
        }
    }

    Rectangle {
        anchors.left: icon.right
        anchors.leftMargin: 8
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 4
        radius: 2
        color: Qt.alpha(root.foreground, 0.2)

        Rectangle {
            width: parent.width * Math.max(0, Math.min(1, root.level))
            height: parent.height
            radius: parent.radius
            color: Qt.alpha(root.foreground, root.muted && root.kind === "volume" ? 0.35 : 1)

            // Ao aparecer, a barra já nasce no valor.
            Behavior on width {
                enabled: root.wantsShow
                NumberAnimation {
                    duration: 100
                    easing.type: Easing.OutCubic
                }
            }
        }
    }
}
