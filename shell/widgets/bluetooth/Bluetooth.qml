import QtQuick
import QtQuick.Shapes
// Com apelido: o singleton do módulo tem o mesmo nome deste arquivo.
import Quickshell.Bluetooth as Bt

// Ícone do bluetooth e bateria do aparelho conectado. Só lê o BlueZ. Opções:
// "showIdle" (mostra também sem aparelho ou desligado), "showBattery"
// (porcentagem do aparelho) e "lowAt" (vermelho neste nível ou abaixo, de 0 a 100).
Item {
    id: root

    required property var options
    required property color foreground

    readonly property bool showIdle: flag("showIdle", false)
    readonly property bool showBattery: flag("showBattery", true)
    readonly property int lowAt: threshold("lowAt", 20)

    // Sem BlueZ, ou antes de os dados chegarem, não há adaptador.
    readonly property var adapters: Bt.Bluetooth.adapters.values
    // Todos os adaptadores: o aparelho pode estar no que não é o padrão. A
    // lista do módulo inclui os aparelhos só conhecidos ou pareados.
    readonly property var devices: Bt.Bluetooth.devices.values
    readonly property var connectedDevices: devices.filter(d => d.connected)
    readonly property bool connected: connectedDevices.length > 0
    readonly property bool connecting: !connected && devices.some(d => d.state === Bt.BluetoothDeviceState.Connecting)
    // "enabled" é falso também com o adaptador bloqueado. O "state", que separa
    // os dois casos, é experimental no BlueZ e não faz falta aqui.
    readonly property bool off: !connected && !connecting && !adapters.some(a => a.enabled)

    // A menor entre os conectados que informam; -1 se nenhum informa. O
    // Quickshell entrega de 0 a 1, e o inteiro da tela é o que se compara. Zero é
    // "ainda não informou": a bateria pode surgir antes do valor dela.
    readonly property int percent: connectedDevices.reduce((lowest, d) => {
        if (!d.batteryAvailable || d.battery <= 0)
            return lowest;
        const value = Math.min(100, Math.round(d.battery * 100));
        return lowest < 0 || value < lowest ? value : lowest;
    }, -1)

    // Lido pelo group que o contém.
    readonly property bool wantsShow: adapters.length > 0 && (connected || connecting || showIdle)

    // Legível tanto em fundo preto quanto em fundo claro.
    readonly property color lowColor: "#e03131"

    // Num group "autoOpen", que não tira widgets do lugar, só o desenho some.
    visible: wantsShow
    implicitWidth: icon.width + (label.visible ? 6 + label.implicitWidth : 0)
    // A altura de uma linha, igual à do relógio.
    implicitHeight: label.implicitHeight

    function flag(key, fallback) {
        const value = options[key];
        if (value === undefined)
            return fallback;
        if (typeof value === "boolean")
            return value;
        console.warn("vtnc: bluetooth: \"" + key + "\" deve ser true ou false, usando " + fallback + ".");
        return fallback;
    }

    function threshold(key, fallback) {
        const value = options[key];
        if (value === undefined)
            return fallback;
        if (Number.isFinite(value) && value >= 0 && value <= 100)
            return value;
        console.warn("vtnc: bluetooth: \"" + key + "\" deve ser um número de 0 a 100, usando " + fallback + ".");
        return fallback;
    }

    // Largura fixa: a island não se mexe quando o estado muda.
    Item {
        id: icon

        width: 14
        height: 14
        anchors.verticalCenter: parent.verticalCenter

        // A runa.
        Shape {
            anchors.fill: parent
            opacity: root.connected ? 1 : 0.4
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: root.foreground
                strokeWidth: 1.7
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                fillColor: "transparent"
                PathSvg {
                    path: "M 3 4 L 11 10 L 7 13.2 V 0.8 L 11 4 L 3 10"
                }
            }
        }

        // Risco de desligado, igual ao dos outros ícones. O contorno, na cor
        // oposta à do texto, o separa da runa.
        Shape {
            anchors.fill: parent
            visible: root.off
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: root.foreground.hslLightness > 0.5 ? "#000000" : "#ffffff"
                strokeWidth: 3.6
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
                    id: slash
                    path: "M 1 1 L 13 13"
                }
            }
        }
    }

    Text {
        id: label

        anchors.left: icon.right
        anchors.leftMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        visible: root.showBattery && root.percent >= 0
        text: root.percent + "%"
        color: root.percent <= root.lowAt ? root.lowColor : root.foreground
        font.pixelSize: 15
        font.features: ({
                "tnum": 1
            })
    }
}
