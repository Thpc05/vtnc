import QtQuick
import QtQuick.Controls.Basic
import "Values.js" as Values
import "Theme.js" as Theme

// Campo de texto de uma opção. Só entrega valores completos e válidos, e uma
// mudança de fora não troca o texto que está sendo digitado.
TextField {
    id: root

    required property var owner // o Option: dá a opção e o valor e recebe os sinais

    property bool dirty: false // digitado e ainda não confirmado
    // O digitado tem de ser aceito pela janela; o do arquivo, pela shell.
    readonly property bool invalid: dirty ? Values.parse(owner.option, text) === undefined : !Values.valid(owner.option, owner.shown)

    function sync() {
        const next = Values.format(owner.shown);
        if (next === text)
            return;
        const cursor = cursorPosition;
        text = next;
        cursorPosition = activeFocus ? Math.min(cursor, next.length) : 0;
    }

    // Ao sair ou com Enter: grava e mostra o valor como ficou. Um texto
    // inválido continua na tela, marcado.
    function commit() {
        if (dirty && invalid)
            return;
        owner.committed();
        dirty = false;
        sync();
    }

    Connections {
        target: root.owner
        function onShownChanged() {
            if (!root.dirty || !root.activeFocus) {
                root.dirty = false;
                root.sync();
            }
        }
    }
    Component.onCompleted: sync()
    onTextEdited: {
        dirty = true;
        const parsed = Values.parse(owner.option, text);
        if (parsed === undefined)
            owner.dropped();
        else
            owner.edited(parsed, 700, true);
    }
    onAccepted: commit()
    onActiveFocusChanged: {
        if (!activeFocus && dirty)
            commit();
    }

    activeFocusOnTab: true
    implicitHeight: 32
    selectByMouse: true
    color: Theme.text
    selectionColor: Theme.accent
    selectedTextColor: Theme.background
    font.pixelSize: 14
    background: Rectangle {
        radius: 8
        color: Theme.field
        border.width: root.activeFocus || root.invalid ? 2 : 1
        border.color: root.invalid ? Theme.error : root.activeFocus ? Theme.accent : Theme.border
    }
}
