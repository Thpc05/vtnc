import QtQuick
import QtQuick.Controls.Basic
import "common/Values.js" as Values
import "common/Theme.js" as Theme

// Text field of an option. Only hands over complete and valid values, and an
// outside change doesn't replace the text being typed.
TextField {
    id: root

    required property var owner // the Option: gives the option and value and gets the signals

    property bool dirty: false // typed and not yet confirmed
    // What is typed must be accepted by the window; what is in the file, by the shell.
    readonly property bool invalid: dirty ? Values.parse(owner.option, text) === undefined : !Values.valid(owner.option, owner.shown)

    function sync() {
        const next = Values.format(owner.shown);
        if (next === text)
            return;
        const cursor = cursorPosition;
        text = next;
        cursorPosition = activeFocus ? Math.min(cursor, next.length) : 0;
    }

    // On leaving or with Enter: saves and shows the value as it ended up. An
    // invalid text stays on screen, marked.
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
    implicitHeight: Theme.controlHeight
    selectByMouse: true
    color: Theme.text
    selectionColor: Theme.accent
    selectedTextColor: Theme.background
    font.pixelSize: Theme.textSize
    background: Rectangle {
        radius: Theme.controlRadius
        color: Theme.field
        border.width: root.activeFocus || root.invalid ? 2 : 1
        border.color: root.invalid ? Theme.error : root.activeFocus ? Theme.accent : Theme.border
    }
}
