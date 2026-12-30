import QtQuick
import QtQuick.Shapes
import Quickshell.Networking

// Network icon: cable or Wi-Fi. Only reads NetworkManager. Option: "showName"
// (true shows the Wi-Fi network name next to the icon).
Item {
    id: root

    required property var options
    required property color foreground
    required property var theme

    readonly property bool showName: flag("showName", false)

    // Devices only exist with NetworkManager, and each one arrives with its state.
    readonly property var devices: Networking.devices.values
    // Cable has priority; connected comes before connecting.
    readonly property var device: pick(DeviceType.Wired, ConnectionState.Connected)
        ?? pick(DeviceType.Wifi, ConnectionState.Connected)
        ?? pick(DeviceType.Wired, ConnectionState.Connecting)
        ?? pick(DeviceType.Wifi, ConnectionState.Connecting)
    readonly property bool connected: device?.state === ConnectionState.Connected
    readonly property bool connecting: device !== null && !connected
    readonly property bool offline: device === null
    // Without a network, shows Wi-Fi crossed out if the computer has Wi-Fi.
    readonly property bool wifi: offline ? devices.some(d => d.type === DeviceType.Wifi) : device?.type === DeviceType.Wifi

    // Without a scanner, NetworkManager still gives the network in use.
    readonly property var network: wifi && connected ? device?.networks.values.find(n => n.connected) ?? null : null
    readonly property real strength: network?.signalStrength ?? 0
    property int level: 1 // 1 to 3
    property var measured: null // the network of the last level

    // Only with the check turned on: "Unknown" and "Full" mark nothing.
    readonly property bool noInternet: connected && Networking.canCheckConnectivity && Networking.connectivityCheckEnabled
        && [NetworkConnectivity.None, NetworkConnectivity.Portal, NetworkConnectivity.Limited].includes(Networking.connectivity)

    // On open, devices and the network arrive one by one. Waiting avoids flashing
    // "no network" or an empty Wi-Fi.
    property bool settled: false

    // Read by the group that contains it.
    readonly property bool wantsShow: devices.length > 0 && (settled || (!offline && (!wifi || connecting || strength > 0)))

    readonly property color dim: Qt.alpha(foreground, 0.25)

    visible: wantsShow
    implicitWidth: icon.width + (label.visible ? theme.iconSpacing + label.width : 0)
    // The height of one line, same as the clock's, even with a name in another font.
    implicitHeight: line.implicitHeight

    onStrengthChanged: updateLevel()
    onNetworkChanged: updateLevel()
    Component.onCompleted: updateLevel()

    // On the same network, the signal has to go 4 points past the limit to change
    // level: this way the icon doesn't go back and forth.
    function updateLevel() {
        const percent = strength * 100;
        const margin = network !== null && network === measured ? 4 : 0;
        level = percent >= 65 + (level < 3 ? margin : -margin) ? 3
            : percent >= 40 + (level < 2 ? margin : -margin) ? 2 : 1;
        measured = percent > 0 ? network : null;
    }

    function pick(type, state) {
        return devices.find(d => d.type === type && d.state === state) ?? null;
    }

    function flag(key, fallback) {
        const value = options[key];
        if (value === undefined)
            return fallback;
        if (typeof value === "boolean")
            return value;
        console.warn("vtnc: network: \"" + key + "\" must be true or false, using " + fallback + ".");
        return fallback;
    }

    Timer {
        running: true
        interval: 1000
        onTriggered: root.settled = true
    }

    Text {
        id: line
        visible: false
        text: "0"
        font.pixelSize: root.theme.fontSize
    }

    // Fixed width: the island doesn't move when the state changes.
    Item {
        id: icon

        width: 21
        height: 14
        anchors.verticalCenter: parent.verticalCenter

        Item {
            anchors.fill: parent
            opacity: root.connecting || root.offline ? 0.4 : 1

            // Wi-Fi: a dot and two arcs.
            Shape {
                anchors.fill: parent
                visible: root.wifi
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeColor: "transparent"
                    fillColor: root.foreground
                    PathSvg {
                        path: "M 7.2 12 A 1.8 1.8 0 0 1 10.8 12 A 1.8 1.8 0 0 1 7.2 12 Z"
                    }
                }

                ShapePath {
                    strokeColor: !root.connected || root.level >= 2 ? root.foreground : root.dim
                    strokeWidth: 2
                    capStyle: ShapePath.RoundCap
                    fillColor: "transparent"
                    PathSvg {
                        path: "M 4.91 8.32 A 5.5 5.5 0 0 1 13.09 8.32"
                    }
                }

                ShapePath {
                    strokeColor: !root.connected || root.level >= 3 ? root.foreground : root.dim
                    strokeWidth: 2
                    capStyle: ShapePath.RoundCap
                    fillColor: "transparent"
                    PathSvg {
                        path: "M 1.94 5.64 A 9.5 9.5 0 0 1 16.06 5.64"
                    }
                }
            }

            // Cable: the plug, with three hollow contacts.
            Shape {
                anchors.fill: parent
                visible: !root.wifi
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeColor: "transparent"
                    fillColor: root.foreground
                    PathSvg {
                        path: "M 3 1 H 15 V 9 H 12 V 11 H 10 V 14 H 8 V 11 H 6 V 9 H 3 Z "
                            + "M 5 2.5 H 6.5 V 5.5 H 5 Z M 8.25 2.5 H 9.75 V 5.5 H 8.25 Z M 11.5 2.5 H 13 V 5.5 H 11.5 Z"
                    }
                }
            }
        }

        // Slash. The outline, in the color opposite to the text, separates it from the icon.
        Shape {
            anchors.fill: parent
            visible: root.offline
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
                    id: slash
                    path: "M 2.5 1 L 15.5 13"
                }
            }
        }

        // "!" for no internet, in the corner both icons leave free.
        Item {
            visible: root.noInternet

            Rectangle {
                x: 18.5
                y: 5
                width: 2
                height: 6
                radius: 1
                color: root.foreground
            }

            Rectangle {
                x: 18.5
                y: 12
                width: 2
                height: 2
                radius: 1
                color: root.foreground
            }
        }
    }

    Text {
        id: label

        anchors.left: icon.right
        anchors.leftMargin: root.theme.iconSpacing
        anchors.verticalCenter: parent.verticalCenter
        visible: root.showName && root.network !== null
        width: Math.min(implicitWidth, 120)
        elide: Text.ElideRight
        // The name comes from outside: no rich text and no line breaks.
        textFormat: Text.PlainText
        text: (root.network?.name ?? "").replace(/\s+/g, " ")
        color: root.foreground
        font.pixelSize: root.theme.fontSize
    }
}
