import QtQuick

// Widgets side by side. The implicit size is the size of the whole set.
Row {
    id: root

    required property color foreground
    // Whether a widget that doesn't want to show stops taking up space.
    property bool collapse: true
    // Slide duration when widgets change place (0 = no slide).
    property int slideDuration: 0

    // A widget may have "wantsKeyboard" (asks for the keyboard), the signal
    // "closeRequested" (asks to close the group), "wantsShow" (says whether it
    // wants to show up) and "slideDuration" (gets the group's, to slide what it
    // has inside). The group only passes them on.
    property bool wantsKeyboard: false
    property bool wantsShow: false
    signal closeRequested

    // Swaps the widget list. Requests are only added up at the end: in the middle
    // of the swap, the keyboard would be released and asked for again.
    property bool loading: false

    function load(widgets) {
        loading = true;
        repeater.model = widgets;
        loading = false;
        updateShow();
        updateKeyboard();
    }

    // Whoever shows up or changes place slides there. No back and forth: the
    // curve doesn't overshoot.
    move: Transition {
        enabled: root.slideDuration > 0
        NumberAnimation {
            properties: "x"
            duration: root.slideDuration
            easing.type: Easing.OutQuart
        }
    }

    function updateShow() {
        if (loading)
            return;
        let wants = false;
        for (let i = 0; i < repeater.count; i++)
            wants = wants || repeater.itemAt(i)?.wantsShow === true;
        wantsShow = wants;
    }

    function updateKeyboard() {
        if (loading)
            return;
        let wants = false;
        for (let i = 0; i < repeater.count; i++)
            wants = wants || repeater.itemAt(i)?.wantsKeyboard === true;
        wantsKeyboard = wants;
    }

    Repeater {
        id: repeater

        Loader {
            id: loader

            required property var modelData
            readonly property bool wantsKeyboard: item?.wantsKeyboard === true

            readonly property bool wantsShow: item?.wantsShow === true

            onWantsKeyboardChanged: root.updateKeyboard()
            onWantsShowChanged: root.updateShow()
            // Those without "wantsShow" always show.
            visible: !root.collapse || item?.wantsShow !== false

            onLoaded: {
                // The color may change while the widget is alive.
                item.foreground = Qt.binding(() => root.foreground);
                if ("slideDuration" in item)
                    item.slideDuration = Qt.binding(() => root.slideDuration);
            }

            anchors.verticalCenter: parent?.verticalCenter

            // The "clock" type is the file widgets/clock/Clock.qml.
            Component.onCompleted: {
                const type = modelData?.type;
                if (typeof type !== "string" || !/^[a-z][a-z0-9]*$/.test(type)) {
                    console.warn("vtnc: widget without a valid \"type\": " + JSON.stringify(modelData));
                    return;
                }
                const file = type.charAt(0).toUpperCase() + type.slice(1) + ".qml";
                setSource(Qt.resolvedUrl("../widgets/" + type + "/" + file), {
                    "options": modelData,
                    "foreground": root.foreground
                });
            }

            onStatusChanged: {
                if (status === Loader.Error)
                    console.warn("vtnc: couldn't create widget \"" + modelData.type + "\" (type doesn't exist or has an error).");
            }

            Connections {
                target: loader.item
                ignoreUnknownSignals: true
                function onCloseRequested() {
                    root.closeRequested();
                }
            }
        }
    }
}
