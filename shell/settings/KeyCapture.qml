import QtQuick
import Quickshell
import "Keybinds.js" as Keybinds
import "Theme.js" as Theme

// O campo da tecla: clica e aperta a combinação. Enquanto captura, os atalhos
// do Hyprland ficam pausados; Esc, "Cancelar", perder o foco ou a demora soltam.
Item {
    id: root

    required property string text // a tecla de agora
    property bool capturing: false
    signal captureStarted
    signal captured(var mods, string key)

    property var held: ({}) // código -> modificador apertado, ou ""
    property var chosen: null // { mods, key }, entregue ao soltar tudo
    property var lone: null // o último modificador apertado sem outra tecla
    property string problem: ""

    implicitHeight: column.implicitHeight

    function reset() {
        held = {};
        chosen = null;
        lone = null;
    }

    function start() {
        reset();
        problem = "";
        capturing = true;
        field.forceActiveFocus();
        timeout.restart();
        captureStarted();
    }

    function stop() {
        capturing = false;
        timeout.stop();
        reset();
    }

    function press(event) {
        event.accepted = true;
        if (event.isAutoRepeat)
            return;
        const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
        if (event.key === Qt.Key_Escape && (event.modifiers & ~Qt.KeypadModifier) === 0) {
            stop();
            return;
        }
        const id = event.nativeScanCode || event.key;
        const mod = Keybinds.modifierKey(event.key, event.nativeScanCode);
        held[id] = mod ? mod.mod : "";
        if (chosen)
            return;
        const mods = Object.values(held).filter(name => name !== "");
        if (mod) {
            lone = { id: id, mods: mods, key: mod.key };
            return;
        }
        lone = null;
        const name = Keybinds.keyName(event.key, event.nativeScanCode, shift, (event.modifiers & Qt.KeypadModifier) !== 0);
        if (!name) {
            problem = "Essa tecla não pode ser usada.";
            return;
        }
        for (const pair of [[Qt.MetaModifier, "SUPER"], [Qt.ControlModifier, "CTRL"], [Qt.AltModifier, "ALT"], [Qt.ShiftModifier, "SHIFT"]]) {
            if (event.modifiers & pair[0])
                mods.push(pair[1]);
        }
        chosen = { mods: mods.filter((entry, i) => mods.indexOf(entry) === i), key: name };
    }

    function release(event) {
        event.accepted = true;
        if (event.isAutoRepeat)
            return;
        const id = event.nativeScanCode || event.key;
        if (!chosen && lone && lone.id === id)
            chosen = { mods: lone.mods, key: lone.key };
        delete held[id];
        if (chosen && Object.keys(held).length === 0) {
            const result = chosen;
            stop();
            captured(result.mods, result.key);
        }
    }

    Window.onActiveChanged: {
        if (!Window.active)
            stop();
    }

    Timer {
        id: timeout
        interval: 10000
        onTriggered: root.stop()
    }

    // Só existe durante a captura, e some junto com o campo.
    Loader {
        id: inhibitor
        active: root.capturing
        onActiveChanged: {
            if (active)
                setSource("Inhibitor.qml", { window: root.QsWindow.window });
            else
                source = "";
        }
    }

    Connections {
        target: inhibitor.item
        ignoreUnknownSignals: true
        function onCancelled() {
            root.stop();
        }
    }

    Column {
        id: column
        width: parent.width
        spacing: 6

        Row {
            width: parent.width
            spacing: 8

            // Não é um ActionButton: o Enter dele passaria antes da captura.
            Rectangle {
                id: field

                width: parent.width - (cancel.visible ? cancel.width + parent.spacing : 0)
                height: 32
                radius: 8
                color: root.capturing ? Theme.selected : hover.hovered ? Theme.border : Theme.field
                border.width: activeFocus || root.capturing ? 2 : 1
                border.color: activeFocus || root.capturing ? Theme.accent : Theme.border
                activeFocusOnTab: true

                // Durante a captura toda tecla é dela, também Enter e Tab.
                Keys.onShortcutOverride: event => event.accepted = root.capturing
                Keys.onPressed: event => {
                    if (root.capturing)
                        root.press(event);
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        event.accepted = true;
                        if (!event.isAutoRepeat)
                            root.start();
                    }
                }
                Keys.onReleased: event => {
                    if (root.capturing)
                        root.release(event);
                }
                onActiveFocusChanged: {
                    if (!activeFocus)
                        root.stop();
                }

                Text {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: root.capturing ? "Aperte a combinação…" : root.text
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.text
                    font.pixelSize: 14
                }

                HoverHandler {
                    id: hover
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (!root.capturing)
                            root.start();
                    }
                }
            }

            ActionButton {
                id: cancel

                visible: root.capturing
                text: "Cancelar"
                focusPolicy: Qt.NoFocus
                activeFocusOnTab: false
                onClicked: root.stop()
            }
        }

        Text {
            width: parent.width
            text: root.problem !== "" ? root.problem
                : root.capturing ? (inhibitor.item?.active ? "Os atalhos do Hyprland estão pausados."
                        : "Os atalhos do Hyprland não estão pausados: um deles ainda pode disparar.")
                    + " Solte as teclas para confirmar; Esc cancela."
                : "Clique e aperte a combinação. Um modificador sozinho, como Super, vale ao tocar."
            wrapMode: Text.Wrap
            color: root.problem !== "" ? Theme.error : Theme.dim
            font.pixelSize: 12
        }
    }
}
