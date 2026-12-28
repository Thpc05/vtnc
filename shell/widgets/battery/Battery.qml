import QtQuick
import QtQuick.Shapes
import Quickshell.Services.UPower

// Ícone de bateria e porcentagem. Opções: "showAt" (aparece neste nível ou
// abaixo) e "lowAt" (vermelho neste nível ou abaixo, fora da tomada), de 0 a 100.
Item {
    id: root

    required property var options
    required property color foreground

    readonly property int showAt: threshold("showAt", 100)
    readonly property int lowAt: threshold("lowAt", 20)

    // O resumo que o UPower faz das baterias que alimentam o computador: junta
    // duas baterias em uma e não conta as de mouse ou teclado.
    readonly property UPowerDevice battery: UPower.displayDevice
    // Antes de "ready" os valores são zeros. "isPresent" é falso sem bateria.
    readonly property bool present: battery.ready && battery.isPresent
    // O Quickshell entrega de 0 a 1. O inteiro da tela é o que se compara.
    readonly property int percent: Math.min(100, Math.round(battery.percentage * 100))
    readonly property bool charging: battery.state === UPowerDeviceState.Charging
    // "onBattery" é falso na tomada, mesmo cheia ou sem carregar. Ele chega à
    // parte do estado, então "charging" evita um raio vermelho ao ligar o cabo.
    readonly property bool low: UPower.onBattery && !charging && percent <= lowAt

    // Lido pelo group que o contém.
    readonly property bool wantsShow: present && percent <= showAt

    // Legível tanto em fundo preto quanto em fundo claro.
    readonly property color lowColor: "#e03131"
    readonly property color color: low ? lowColor : foreground

    // Num group "autoOpen", que não tira widgets do lugar, só o desenho some.
    visible: wantsShow
    implicitWidth: icon.width + 6 + label.implicitWidth
    // A altura de uma linha, igual à do relógio.
    implicitHeight: label.implicitHeight

    function threshold(key, fallback) {
        const value = options[key];
        if (value === undefined)
            return fallback;
        if (Number.isFinite(value) && value >= 0 && value <= 100)
            return value;
        console.warn("vtnc: battery: \"" + key + "\" deve ser um número de 0 a 100, usando " + fallback + ".");
        return fallback;
    }

    Item {
        id: icon

        width: 24
        height: 14
        anchors.verticalCenter: parent.verticalCenter

        // Corpo.
        Rectangle {
            y: 1
            width: 21
            height: 12
            radius: 3
            color: "transparent"
            border.width: 1
            border.color: root.color

            // Carga.
            Rectangle {
                x: 2
                y: 2
                width: (parent.width - 4) * root.percent / 100
                height: parent.height - 4
                radius: 1
                color: root.color
                antialiasing: true
            }
        }

        // Polo.
        Rectangle {
            x: 22
            y: 4.5
            width: 2
            height: 5
            radius: 1
            color: root.color
        }

        // Raio. O contorno, na cor oposta à do texto, o separa da carga em
        // qualquer nível.
        Shape {
            anchors.fill: parent
            visible: root.charging
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: root.foreground.hslLightness > 0.5 ? "#000000" : "#ffffff"
                strokeWidth: 3
                joinStyle: ShapePath.RoundJoin
                fillColor: "transparent"
                PathSvg {
                    path: bolt.path
                }
            }

            ShapePath {
                strokeColor: "transparent"
                fillColor: root.foreground
                PathSvg {
                    id: bolt
                    path: "M 12.5 0.5 L 6.5 8 L 10 8 L 8.5 13.5 L 14.5 6 L 11 6 Z"
                }
            }
        }
    }

    Text {
        id: label

        anchors.left: icon.right
        anchors.leftMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        text: root.percent + "%"
        color: root.color
        font.pixelSize: 15
        font.features: ({
                "tnum": 1
            })
    }
}
