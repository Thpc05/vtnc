import QtQuick

// Widgets lado a lado. O tamanho implícito é a medida do conjunto.
Row {
    id: root

    required property var widgets
    required property color foreground

    // Um widget pode ter "wantsKeyboard" (pede o teclado) e o sinal
    // "closeRequested" (pede para fechar o group). O group só repassa.
    property bool wantsKeyboard: false
    signal closeRequested

    function updateKeyboard() {
        let wants = false;
        for (let i = 0; i < repeater.count; i++)
            wants = wants || repeater.itemAt(i)?.wantsKeyboard === true;
        wantsKeyboard = wants;
    }

    Repeater {
        id: repeater
        model: root.widgets

        Loader {
            id: loader

            required property var modelData
            readonly property bool wantsKeyboard: item?.wantsKeyboard === true

            onWantsKeyboardChanged: root.updateKeyboard()

            anchors.verticalCenter: parent?.verticalCenter

            // O tipo "clock" é o arquivo widgets/clock/Clock.qml.
            Component.onCompleted: {
                const type = modelData?.type;
                if (typeof type !== "string" || !/^[a-z][a-z0-9]*$/.test(type)) {
                    console.warn("vtnc: widget sem \"type\" válido: " + JSON.stringify(modelData));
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
                    console.warn("vtnc: não foi possível criar o widget \"" + modelData.type + "\" (tipo inexistente ou com erro).");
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
