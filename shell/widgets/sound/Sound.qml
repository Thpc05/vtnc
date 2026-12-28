import QtQuick
import QtQuick.Shapes
import Quickshell.Services.Pipewire

// Como o som está: volume e mudo da saída padrão e aviso de microfone mudo. Só
// lê o PipeWire. Opções: "showPercent" (porcentagem ao lado do ícone) e
// "showMic" (aviso de microfone mudo).
Item {
    id: root

    required property var options
    required property color foreground

    readonly property bool showPercent: flag("showPercent", false)
    readonly property bool showMic: flag("showMic", true)

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource
    // Nulos enquanto não há dispositivo ou os valores não chegaram.
    // Sem nenhuma saída, o PipeWire cria uma falsa, "auto_null".
    readonly property var output: sink?.name === "auto_null" ? null : reading(sink)
    readonly property var input: showMic ? reading(source) : null
    readonly property bool micMuted: input?.muted === true

    // Lido pelo group que o contém.
    readonly property bool wantsShow: output !== null || micMuted

    visible: wantsShow
    implicitWidth: row.implicitWidth
    // A altura de uma linha, igual à do relógio.
    implicitHeight: line.implicitHeight

    // "ready" não garante que o volume já chegou (nas placas ele vem do
    // dispositivo): sem a lista de canais, seria um 0% falso. "audio.volume" já
    // está na escala do wpctl (1 = 100%).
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
        console.warn("vtnc: sound: \"" + key + "\" deve ser true ou false, usando " + fallback + ".");
        return fallback;
    }

    // Acompanha todas as saídas e entradas, não só as padrão: assim, ao trocar, a
    // nova já tem os valores e o ícone não some por um instante. Só lê as
    // propriedades: não cria fluxo nem abre o microfone.
    PwObjectTracker {
        objects: Pipewire.nodes.values.filter(node => !node.isStream && node.audio !== null)
    }

    Text {
        id: line
        visible: false
        text: "0"
        font.pixelSize: 15
    }

    // Risco de mudo, igual ao de "sem rede". O contorno, na cor oposta à do
    // texto, o separa do ícone.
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
        spacing: 6

        // Alto-falante. Largura fixa: a island não se mexe quando o estado muda.
        Item {
            id: speaker

            readonly property bool muted: root.output?.muted === true
            readonly property int percent: root.output?.percent ?? 0
            readonly property color dim: Qt.alpha(root.foreground, 0.25)

            width: 19
            height: 14
            anchors.verticalCenter: parent.verticalCenter
            visible: root.output !== null

            // Ondas pelos mesmos limites do osd: acima de 0 e a partir de 50%.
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
            font.pixelSize: 15
            // Algarismos de largura igual.
            font.features: ({
                    "tnum": 1
                })
        }

        // Microfone, só quando mudo.
        Item {
            width: 12
            height: 14
            anchors.verticalCenter: parent.verticalCenter
            visible: root.micMuted

            Shape {
                anchors.fill: parent
                opacity: 0.4
                preferredRendererType: Shape.CurveRenderer

                // Cápsula.
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: root.foreground
                    PathSvg {
                        path: "M 3.5 3 A 2.5 2.5 0 0 1 8.5 3 V 6 A 2.5 2.5 0 0 1 3.5 6 Z"
                    }
                }

                // Suporte, haste e base.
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
