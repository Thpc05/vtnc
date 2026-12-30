import QtQuick
import QtQuick.Controls.Basic
import "common/Theme.js" as Theme

// A clickable card of the keybind lists. What goes inside comes from who uses it.
Button {
    id: card

    required property var page // the KeybindPage, to scroll to the focused card
    default property alias lines: column.data

    padding: 12
    activeFocusOnTab: true
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()
    onActiveFocusChanged: {
        if (activeFocus)
            page.reveal(card);
    }

    contentItem: Column {
        id: column
        spacing: 4
    }
    background: Rectangle {
        radius: Theme.cardRadius
        color: card.hovered ? Theme.field : Theme.panel
        border.width: card.activeFocus ? 2 : 1
        border.color: card.activeFocus ? Theme.accent : Theme.border
    }
}
