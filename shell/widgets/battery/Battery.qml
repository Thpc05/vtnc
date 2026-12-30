import QtQuick
import QtQuick.Shapes
import Quickshell.Services.UPower

// Battery icon and percentage. Options: "showAt" (shows at this level or below)
// and "lowAt" (red at this level or below, when unplugged), from 0 to 100.
Item {
    id: root

    required property var options
    required property color foreground
    required property var theme

    readonly property int showAt: threshold("showAt", 100)
    readonly property int lowAt: threshold("lowAt", 20)

    // UPower's summary of the batteries that power the computer: joins two
    // batteries into one and doesn't count mouse or keyboard ones.
    readonly property UPowerDevice battery: UPower.displayDevice
    // Before "ready" the values are zeros. "isPresent" is false with no battery.
    readonly property bool present: battery.ready && battery.isPresent
    // Quickshell gives 0 to 1. The integer on screen is what gets compared.
    readonly property int percent: Math.min(100, Math.round(battery.percentage * 100))
    readonly property bool charging: battery.state === UPowerDeviceState.Charging
    // "onBattery" is false when plugged in, even if full or not charging. It
    // arrives apart from the state, so "charging" avoids a red bolt when plugging in.
    readonly property bool low: UPower.onBattery && !charging && percent <= lowAt

    // Read by the group that contains it.
    readonly property bool wantsShow: present && percent <= showAt

    readonly property color lowColor: theme.warningColor
    readonly property color color: low ? lowColor : foreground

    // In an "autoOpen" group, which doesn't move widgets around, only the drawing goes away.
    visible: wantsShow
    implicitWidth: icon.width + theme.iconSpacing + label.implicitWidth
    // The height of one line, same as the clock's.
    implicitHeight: label.implicitHeight

    function threshold(key, fallback) {
        const value = options[key];
        if (value === undefined)
            return fallback;
        if (Number.isFinite(value) && value >= 0 && value <= 100)
            return value;
        console.warn("vtnc: battery: \"" + key + "\" must be a number from 0 to 100, using " + fallback + ".");
        return fallback;
    }

    Item {
        id: icon

        width: 24
        height: 14
        anchors.verticalCenter: parent.verticalCenter

        // Body.
        Rectangle {
            y: 1
            width: 21
            height: 12
            radius: 3
            color: "transparent"
            border.width: 1
            border.color: root.color

            // Charge.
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

        // Terminal nub.
        Rectangle {
            x: 22
            y: 4.5
            width: 2
            height: 5
            radius: 1
            color: root.color
        }

        // Bolt. The outline, in the color opposite to the text, separates it from
        // the charge at any level.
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
        anchors.leftMargin: root.theme.iconSpacing
        anchors.verticalCenter: parent.verticalCenter
        text: root.percent + "%"
        color: root.color
        font.pixelSize: root.theme.fontSize
        font.features: ({
                "tnum": 1
            })
    }
}
