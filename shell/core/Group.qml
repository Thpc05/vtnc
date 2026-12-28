import QtQuick

// Widgets lado a lado. O tamanho implícito é a medida do conjunto.
Row {
    id: root

    required property var widgets
    required property color foreground

    Repeater {
        model: root.widgets

        Loader {
            id: loader

            required property var modelData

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
        }
    }
}
