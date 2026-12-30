import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Shows the volume or the brightness, whichever changed last, for 1.5 s. The rest
// of the time it doesn't want to show ("wantsShow"), but keeps watching. No options.
Item {
    id: root

    required property var options
    required property color foreground
    required property var theme

    // Read by the group that contains it. It doesn't follow "hide.running":
    // "restart()" turns it off and on, and the group would close and reopen on each change.
    property bool wantsShow: false

    property string kind: "volume" // "volume" or "brightness"
    property real level: 0 // 0 to 1; above that the bar just stays full
    property bool muted: false

    implicitWidth: 128
    // The height of one line, same as the clock's.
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

    // Volume of the default output.

    readonly property PwNode sink: Pipewire.defaultAudioSink
    // Null while the values aren't valid. "audio.volume" is already on wpctl's
    // scale (1 = 100%).
    readonly property var volume: sink !== null && sink.ready && sink.audio !== null
        ? ({ sink: sink.id, percent: Math.round(sink.audio.volume * 100), muted: sink.audio.muted })
        : null
    property var lastVolume: null

    // Only shows when the same output changes: the first read and an output switch
    // just store the value.
    onVolumeChanged: {
        const last = lastVolume;
        lastVolume = volume;
        if (volume && last && volume.sink === last.sink && (volume.percent !== last.percent || volume.muted !== last.muted))
            show("volume", volume.percent / 100, volume.muted);
    }

    PwObjectTracker {
        objects: [root.sink]
    }

    // Brightness: each device in /sys/class/backlight. The kernel reports changes
    // (from any program or the device itself) through a udev event.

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

    // Without a brightness device, it doesn't even start.
    Process {
        running: root.backlights.length > 0
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=backlight"]
        stdout: SplitParser {
            // "UDEV  [123.456] change   /devices/.../<name> (backlight)"
            onRead: line => {
                const match = line.match(/\/([^\/\s]+)\s+\(backlight\)$/);
                for (let i = 0; match && i < devices.count; i++) {
                    if (devices.objectAt(i).modelData === match[1])
                        devices.objectAt(i).read();
                }
            }
        }
        onExited: code => console.warn("vtnc: osd: brightness watching stopped (udevadm exited with " + code + ").")
    }

    // Drawing.

    Text {
        id: line
        visible: false
        text: "0"
        font.pixelSize: root.theme.fontSize
    }

    Item {
        id: icon

        width: 16
        height: 16
        anchors.verticalCenter: parent.verticalCenter

        // Speaker, with one or two waves, or an "x" when muted.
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

        // Sun.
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
        anchors.leftMargin: root.theme.spacing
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

            // When it shows up, the bar is born already at the value.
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
