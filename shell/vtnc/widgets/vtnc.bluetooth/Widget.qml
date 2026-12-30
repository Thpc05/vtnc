import QtQuick
import QtQuick.Shapes
// Aliased: the module's singleton has the same name as this file.
import Quickshell.Bluetooth as Bt

// Bluetooth icon and battery of the connected device. Only reads BlueZ. Options:
// "showIdle" (also shows with no device or when off), "showBattery" (the
// device's percentage) and "lowAt" (red at this level or below, from 0 to 100).
Item {
    id: root

    required property var options
    required property color foreground
    required property var theme

    readonly property bool showIdle: flag("showIdle", false)
    readonly property bool showBattery: flag("showBattery", true)
    readonly property int lowAt: threshold("lowAt", 20)

    // Without BlueZ, or before the data arrives, there is no adapter.
    readonly property var adapters: Bt.Bluetooth.adapters.values
    // All adapters: the device may be on one that isn't the default. The module's
    // list includes devices only known or paired.
    readonly property var devices: Bt.Bluetooth.devices.values
    readonly property var connectedDevices: devices.filter(d => d.connected)
    readonly property bool connected: connectedDevices.length > 0
    readonly property bool connecting: !connected && devices.some(d => d.state === Bt.BluetoothDeviceState.Connecting)
    // "enabled" is false also with the adapter blocked. "state", which tells the
    // two cases apart, is experimental in BlueZ and isn't needed here.
    readonly property bool off: !connected && !connecting && !adapters.some(a => a.enabled)

    // The lowest among the connected ones that report; -1 if none does. Quickshell
    // gives 0 to 1, and the integer on screen is what gets compared. Zero is "not
    // reported yet": the battery may appear before its value.
    readonly property int percent: connectedDevices.reduce((lowest, d) => {
        if (!d.batteryAvailable || d.battery <= 0)
            return lowest;
        const value = Math.min(100, Math.round(d.battery * 100));
        return lowest < 0 || value < lowest ? value : lowest;
    }, -1)

    // Read by the group that contains it.
    readonly property bool wantsShow: adapters.length > 0 && (connected || connecting || showIdle)

    readonly property color lowColor: theme.warningColor

    // In an "autoOpen" group, which doesn't move widgets around, only the drawing goes away.
    visible: wantsShow
    implicitWidth: icon.width + (label.visible ? theme.iconSpacing + label.implicitWidth : 0)
    // The height of one line, same as the clock's.
    implicitHeight: label.implicitHeight

    function flag(key, fallback) {
        const value = options[key];
        if (value === undefined)
            return fallback;
        if (typeof value === "boolean")
            return value;
        console.warn("vtnc: bluetooth: \"" + key + "\" must be true or false, using " + fallback + ".");
        return fallback;
    }

    function threshold(key, fallback) {
        const value = options[key];
        if (value === undefined)
            return fallback;
        if (Number.isFinite(value) && value >= 0 && value <= 100)
            return value;
        console.warn("vtnc: bluetooth: \"" + key + "\" must be a number from 0 to 100, using " + fallback + ".");
        return fallback;
    }

    // Fixed width: the island doesn't move when the state changes.
    Item {
        id: icon

        width: 14
        height: 14
        anchors.verticalCenter: parent.verticalCenter

        // The rune.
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

        // "Off" slash, same as the other icons'. The outline, in the color
        // opposite to the text, separates it from the rune.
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
        anchors.leftMargin: root.theme.iconSpacing
        anchors.verticalCenter: parent.verticalCenter
        visible: root.showBattery && root.percent >= 0
        text: root.percent + "%"
        color: root.percent <= root.lowAt ? root.lowColor : root.foreground
        font.pixelSize: root.theme.fontSize
        font.features: ({
                "tnum": 1
            })
    }
}
