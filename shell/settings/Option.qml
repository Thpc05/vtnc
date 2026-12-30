import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "Values.js" as Values
import "../Theme.js" as Theme

// One option: name, control by type and explanation. It doesn't know whose it is.
FocusScope {
    id: root

    required property var option // options.json entry
    required property var stored // the file's; undefined if missing
    // "typing" delays saving while you type.
    signal edited(var value, int delay, bool typing)
    signal dropped
    signal committed

    readonly property var shown: stored === undefined ? option.default : stored
    // The file has something the shell doesn't use.
    readonly property bool broken: !Values.valid(option, shown)
    readonly property bool ranged: option.min !== undefined && option.max !== undefined
    readonly property real stepSize: option.step ?? 1

    implicitHeight: column.implicitHeight

    // Without floating-point leftovers (0.30000000000000004).
    function rounded(value) {
        return Number((Math.round(value / stepSize) * stepSize).toFixed(4));
    }

    function nudge(direction) {
        const base = typeof shown === "number" ? shown : option.default;
        // A file value already out of limits isn't pulled the opposite way.
        const low = Math.min(option.typeMin ?? option.min ?? -Infinity, base);
        const high = Math.max(option.typeMax ?? option.max ?? Infinity, base);
        const next = Math.max(low, Math.min(high, Number((base + direction * stepSize).toFixed(4))));
        if (next !== base)
            edited(next, 150, false);
    }

    Column {
        id: column
        width: parent.width
        spacing: 5

        Text {
            width: parent.width
            text: root.option.name
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: Theme.text
            font.pixelSize: Theme.textSize
        }

        Loader {
            id: loader
            width: parent.width
            focus: true
            sourceComponent: root.option.type === "boolean" ? toggle
                : root.option.type === "choice" || root.option.type === "monitor" ? choice
                : field
        }

        Text {
            width: parent.width
            visible: root.option.type === "number" && loader.item?.refused === true
            text: "Accepts " + (root.option.typeMin ?? root.option.min) + " to " + (root.option.typeMax ?? root.option.max)
                + (root.option.integer ? ", no decimals." : ".")
            wrapMode: Text.Wrap
            color: Theme.error
            font.pixelSize: Theme.captionSize
        }

        Text {
            width: parent.width
            visible: root.broken
            text: "The value in the file is invalid."
            wrapMode: Text.Wrap
            color: Theme.error
            font.pixelSize: Theme.captionSize
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: root.option.help ?? ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: Theme.dim
            font.pixelSize: Theme.captionSize
        }
    }

    Component {
        id: toggle

        Item {
            implicitHeight: 28

            Switch {
                id: control

                activeFocusOnTab: true
                focus: true
                padding: 0
                height: parent.height
                Keys.onReturnPressed: click()
                Keys.onEnterPressed: click()
                onToggled: root.edited(checked, 150, false)

                // A Binding: clicking doesn't break the link with the file.
                Binding {
                    target: control
                    property: "checked"
                    value: root.shown === true
                }

                indicator: Rectangle {
                    width: 46
                    height: 26
                    anchors.verticalCenter: parent.verticalCenter
                    radius: 13
                    color: control.checked ? Theme.accent : Theme.field
                    border.width: control.activeFocus ? 2 : 1
                    border.color: control.activeFocus ? Theme.text : Theme.border

                    Rectangle {
                        x: control.checked ? 23 : 3
                        y: 3
                        width: 20
                        height: 20
                        radius: 10
                        color: control.checked ? Theme.background : Theme.text
                    }
                }
                contentItem: Text {
                    leftPadding: 56
                    verticalAlignment: Text.AlignVCenter
                    text: control.checked ? "Yes" : "No"
                    color: Theme.dim
                    font.pixelSize: Theme.noteSize
                }
            }
        }
    }

    // Number, color, text and command: one field, with what the type needs around it.
    Component {
        id: field

        Item {
            id: line

            readonly property bool number: root.option.type === "number"
            readonly property bool color: root.option.type === "color"
            readonly property bool refused: input.dirty && input.invalid

            implicitHeight: Theme.controlHeight

            Rectangle {
                visible: line.color
                width: Theme.controlHeight
                height: Theme.controlHeight
                radius: Theme.controlRadius
                color: line.color && Values.isColor(root.shown) ? root.shown : "transparent"
                border.width: 1
                border.color: Theme.line
            }

            ValueField {
                id: input

                x: line.color ? Theme.controlHeight + Theme.smallSpacing : 0
                width: line.number ? 74 : line.color ? Math.min(160, parent.width - x) : parent.width
                focus: true
                owner: root
                Keys.onUpPressed: event => line.step(event, 1)
                Keys.onDownPressed: event => line.step(event, -1)
            }

            function step(event, direction) {
                event.accepted = number;
                if (number) {
                    input.dirty = false;
                    root.nudge(direction);
                }
            }

            Loader {
                active: line.number
                x: input.width + 9
                width: parent.width - x
                height: parent.height
                // Slider when the shell enforces both limits; otherwise, step buttons.
                sourceComponent: root.ranged ? bar : steps
            }

            Component {
                id: bar

                Slider {
                    id: slider

                    activeFocusOnTab: true
                    from: root.option.min ?? 0
                    to: root.option.max ?? 1
                    stepSize: root.stepSize
                    onMoved: {
                        input.dirty = false;
                        root.edited(root.rounded(value), 150, false);
                    }
                    onPressedChanged: {
                        if (!pressed)
                            root.committed();
                    }

                    Binding {
                        target: slider
                        property: "value"
                        value: typeof root.shown === "number" ? root.shown : root.option.default
                        when: !slider.pressed
                        restoreMode: Binding.RestoreNone
                    }

                    background: Rectangle {
                        x: slider.leftPadding
                        y: slider.height / 2 - 2
                        width: slider.availableWidth
                        height: 4
                        radius: 2
                        color: Theme.border

                        Rectangle {
                            width: slider.visualPosition * parent.width
                            height: parent.height
                            radius: 2
                            color: Theme.accent
                        }
                    }
                    handle: Rectangle {
                        x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
                        y: slider.height / 2 - height / 2
                        width: 16
                        height: 16
                        radius: 8
                        color: Theme.text
                        border.width: slider.activeFocus ? 3 : 0
                        border.color: Theme.accent
                    }
                }
            }

            Component {
                id: steps

                Row {
                    spacing: 4

                    ActionButton {
                        width: Theme.controlHeight
                        leftPadding: 0
                        rightPadding: 0
                        text: "−"
                        autoRepeat: true
                        onClicked: {
                            input.dirty = false;
                            root.nudge(-1);
                        }
                    }
                    ActionButton {
                        width: Theme.controlHeight
                        leftPadding: 0
                        rightPadding: 0
                        text: "+"
                        autoRepeat: true
                        onClicked: {
                            input.dirty = false;
                            root.nudge(1);
                        }
                    }
                }
            }
        }
    }

    Component {
        id: choice

        ComboBox {
            id: box

            readonly property var entries: root.option.type === "monitor" ? monitors() : listed(root.option.choices)

            // A value from outside the list shows as it is, so it doesn't look like another.
            function listed(list) {
                return list.some(entry => entry.value === root.shown) ? list
                    : list.concat([{ value: root.shown, name: Values.format(root.shown) + " (unknown)" }]);
            }

            function monitors() {
                const list = [{ value: "", name: "The focused one" }].concat(Quickshell.screens
                    .filter(screen => screen.name).map(screen => ({ value: screen.name, name: screen.name })));
                if (list.some(entry => entry.value === root.shown))
                    return list;
                return list.concat([{ value: root.shown, name: Values.format(root.shown) + " (off)" }]);
            }

            function sync() {
                currentIndex = entries.findIndex(entry => entry.value === root.shown);
            }

            activeFocusOnTab: true
            focus: true
            implicitHeight: Theme.controlHeight
            model: entries.map(entry => entry.name)
            onModelChanged: sync()
            Component.onCompleted: sync()
            onActivated: index => root.edited(entries[index].value, 0, false)

            Connections {
                target: root
                function onShownChanged() {
                    box.sync();
                }
            }

            contentItem: Text {
                leftPadding: 10
                rightPadding: 28
                verticalAlignment: Text.AlignVCenter
                text: box.displayText
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.text
                font.pixelSize: Theme.textSize
            }
            indicator: Text {
                x: box.width - width - 10
                anchors.verticalCenter: parent.verticalCenter
                text: "▾"
                color: Theme.dim
                font.pixelSize: Theme.textSize
            }
            background: Rectangle {
                radius: Theme.controlRadius
                color: Theme.field
                border.width: box.activeFocus ? 2 : 1
                border.color: box.activeFocus ? Theme.accent : Theme.border
            }
            delegate: ItemDelegate {
                id: entry

                required property string modelData
                required property int index

                width: box.width - 2
                implicitHeight: 30
                highlighted: box.highlightedIndex === index
                contentItem: Text {
                    verticalAlignment: Text.AlignVCenter
                    text: entry.modelData
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.text
                    font.pixelSize: Theme.textSize
                }
                background: Rectangle {
                    color: entry.highlighted ? Theme.selected : "transparent"
                }
            }
            popup: Popup {
                y: box.height + 2
                width: box.width
                padding: 1
                // Stays inside the window, even a short one; what doesn't fit scrolls.
                margins: 8
                height: Math.min(contentItem.implicitHeight + 2, 280)
                contentItem: ListView {
                    clip: true
                    implicitHeight: contentHeight
                    model: box.popup.visible ? box.delegateModel : null
                    currentIndex: box.highlightedIndex
                    boundsBehavior: Flickable.StopAtBounds
                }
                background: Rectangle {
                    radius: Theme.controlRadius
                    color: Theme.panel
                    border.color: Theme.line
                }
            }
        }
    }
}
