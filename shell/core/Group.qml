import QtQuick

// Widgets lado a lado. O tamanho implícito é a medida do conjunto.
Row {
    id: root

    required property color foreground
    // Se um widget que não quer aparecer deixa de ocupar lugar.
    property bool collapse: true
    // Duração do deslize quando os widgets mudam de lugar (0 = sem deslize).
    property int slideDuration: 0

    // Um widget pode ter "wantsKeyboard" (pede o teclado), o sinal
    // "closeRequested" (pede para fechar o group), "wantsShow" (diz se quer
    // aparecer) e "slideDuration" (recebe a do group, para deslizar o que tiver
    // dentro). O group só repassa.
    property bool wantsKeyboard: false
    property bool wantsShow: false
    signal closeRequested

    // Troca a lista de widgets. Os pedidos só são somados no fim: no meio da
    // troca, o teclado seria solto e pedido de novo.
    property bool loading: false

    function load(widgets) {
        loading = true;
        repeater.model = widgets;
        loading = false;
        updateShow();
        updateKeyboard();
    }

    // Quem passa a aparecer ou muda de lugar desliza até lá. Sem ida e volta:
    // a curva não passa do destino.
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
            // Quem não tem "wantsShow" aparece sempre.
            visible: !root.collapse || item?.wantsShow !== false

            onLoaded: {
                // A cor pode mudar com o widget vivo.
                item.foreground = Qt.binding(() => root.foreground);
                if ("slideDuration" in item)
                    item.slideDuration = Qt.binding(() => root.slideDuration);
            }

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
