import QtQuick
import QtQuick.Shapes
import Quickshell.Services.Pipewire

// How the sound is: volume and mute of the default output and a muted microphone
// warning. Only reads PipeWire. Options: "showPercent" (percentage next to the
// icon) and "showMic" (muted microphone warning).
Item {
    id: root

    required property var options
    required property color foreground
    required property var theme

    readonly property bool showPercent: flag("showPercent", false)
    readonly property bool showMic: flag("showMic", true)

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource
    // Null while there is no device or the values haven't arrived.
    // With no output at all, PipeWire creates a fake one, "auto_null".
    readonly property var output: sink?.name === "auto_null" ? null : reading(sink)
    readonly property var input: showMic ? reading(source) : null
    readonly property bool micMuted: input?.muted === true

    // Read by the group that contains it.
    readonly property bool wantsShow: output !== null || micMuted

    visible: wantsShow
    implicitWidth: row.implicitWidth
    // The height of one line, same as the clock's.
    implicitHeight: line.implicitHeight

    // "ready" doesn't guarantee the volume has arrived (on sound cards it comes
    // from the device): without the channel list, it would be a false 0%.
    // "audio.volume" is already on wpctl's scale (1 = 100%).
    function reading(node) {
        if (node === null || !node.ready || node.audio === null || node.audio.volumes.length === 0)
            return null;
        return ({ percent: Math.round(node.audio.volume * 100), muted: node.audio.muted });
    }

    function flag(key, fallback) {
        const value = options[key];
        if (value === undefined)
            return fallback;
        if (typeof value === "boolean")
            return value;
        console.warn("vtnc: sound: \"" + key + "\" must be true or false, using " + fallback + ".");
        return fallback;
    }

    // Tracks all outputs and inputs, not just the default ones: this way, on a
    // switch, the new one already has the values and the icon doesn't vanish for
    // a moment. Only reads properties: creates no stream and doesn't open the mic.
    PwObjectTracker {
        objects: Pipewire.nodes.values.filter(node => !node.isStream && node.audio !== null)
    }

    Text {
        id: line
        visible: false
        text: "0"
        font.pixelSize: root.theme.fontSize
    }

    // Mute slash, same as the "no network" one. The outline, in the color opposite
    // to the text, separates it from the icon.
    component Slash: Shape {
        id: slash

        required property string path

        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.foreground.hslLightness > 0.5 ? "#000000" : "#ffffff"
            strokeWidth: 4.5
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            PathSvg {
                path: slash.path
            }
        }

        ShapePath {
            strokeColor: root.foreground
            strokeWidth: 1.6
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            PathSvg {
                path: slash.path
            }
        }
    }

    Row {
        id: row

        anchors.verticalCenter: parent.verticalCenter
        spacing: root.theme.iconSpacing

        // Speaker. Fixed width: the island doesn't move when the state changes.
        Item {
            id: speaker

            readonly property bool muted: root.output?.muted === true
            readonly property int percent: root.output?.percent ?? 0
            readonly property color dim: Qt.alpha(root.foreground, 0.25)

            width: 19
            height: 14
            anchors.verticalCenter: parent.verticalCenter
            visible: root.output !== null

            // Waves with the same limits as the osd: above 0 and from 50% on.
            Shape {
                anchors.fill: parent
                opacity: speaker.muted ? 0.4 : 1
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeColor: "transparent"
                    fillColor: root.foreground
                    PathSvg {
                        path: "M 1 4.5 H 4.5 L 9 1 V 13 L 4.5 9.5 H 1 Z"
                    }
                }

                ShapePath {
                    strokeColor: speaker.muted || speaker.percent > 0 ? root.foreground : speaker.dim
                    strokeWidth: 2
                    capStyle: ShapePath.RoundCap
                    fillColor: "transparent"
                    PathSvg {
                        path: "M 11.83 4.17 A 4 4 0 0 1 11.83 9.83"
                    }
                }

                ShapePath {
                    strokeColor: speaker.muted || speaker.percent >= 50 ? root.foreground : speaker.dim
                    strokeWidth: 2
                    capStyle: ShapePath.RoundCap
                    fillColor: "transparent"
                    PathSvg {
                        path: "M 14.3 1.7 A 7.5 7.5 0 0 1 14.3 12.3"
                    }
                }
            }

            Slash {
                anchors.fill: parent
                visible: speaker.muted
                path: "M 2.5 1 L 15.5 13"
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.showPercent && root.output !== null
            text: speaker.percent + "%"
            color: root.foreground
            font.pixelSize: root.theme.fontSize
            // Digits of equal width.
            font.features: ({
                    "tnum": 1
                })
        }

        // Microphone, only when muted.
        Item {
            width: 12
            height: 14
            anchors.verticalCenter: parent.verticalCenter
            visible: root.micMuted

            Shape {
                anchors.fill: parent
                opacity: 0.4
                preferredRendererType: Shape.CurveRenderer

                // Capsule.
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: root.foreground
                    PathSvg {
                        path: "M 3.5 3 A 2.5 2.5 0 0 1 8.5 3 V 6 A 2.5 2.5 0 0 1 3.5 6 Z"
                    }
                }

                // Holder, stem and base.
                ShapePath {
                    strokeColor: root.foreground
                    strokeWidth: 1.6
                    capStyle: ShapePath.RoundCap
                    fillColor: "transparent"
                    PathSvg {
                        path: "M 1.5 6 A 4.5 4.5 0 0 0 10.5 6 M 6 10.5 V 13 M 3.5 13 H 8.5"
                    }
                }
            }

            Slash {
                anchors.fill: parent
                path: "M 1.5 1 L 10.5 13"
            }
        }
    }
}
