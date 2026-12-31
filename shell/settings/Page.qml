import QtQuick
import QtQuick.Controls.Basic
import "common/Theme.js" as Theme

// The right side: path, title and the item's options, in sections side by side
// when they fit. Rebuilt only when the item changes, never when a value changes.
Flickable {
    id: root

    required property var page // { trail, title, anchor, widgetType, options, links, note }
    required property Editor editor
    signal picked(string id)

    readonly property int margin: width < 500 ? Theme.narrowPageMargin : Theme.pageMargin
    // As text: controls are only rebuilt if the options or their owner change.
    // Another change in the file doesn't take focus from the field in use.
    readonly property string itemText: JSON.stringify([page.anchor, page.widgetType, page.options])
    readonly property var item: JSON.parse(itemText) // [anchor, widgetType, options]
    readonly property var sections: {
        const list = [];
        for (const option of item[2]) {
            const title = option.section ?? "Options";
            let section = list.find(entry => entry.title === title);
            if (!section)
                // "owner": equal options of another item must still make new controls.
                list.push(section = { title: title, owner: [item[0], item[1]], options: [] });
            section.options.push(option);
        }
        return list;
    }
    readonly property int columns: Math.max(1, Math.min(3, sections.length, Math.floor((width - 2 * margin + Theme.gap) / (260 + Theme.gap))))

    contentWidth: width
    contentHeight: content.implicitHeight + 2 * margin
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    // Dragging the mouse doesn't scroll the page: it won't fight sliders and fields.
    acceptedButtons: Qt.NoButton

    ScrollBar.vertical: ScrollBar {}

    onItemTextChanged: contentY = 0

    // When Tab reaches something out of view, scrolls there.
    function reveal(item) {
        const top = item.mapToItem(content, 0, 0).y + margin;
        if (top - 8 < contentY)
            contentY = Math.max(0, top - 8);
        else if (top + item.height + 8 > contentY + height)
            contentY = Math.min(top - 8, top + item.height + 8 - height);
    }

    Column {
        id: content

        x: root.margin
        y: root.margin
        width: root.width - 2 * root.margin
        spacing: Theme.spacing

        Column {
            width: parent.width
            spacing: 2

            Text {
                width: parent.width
                text: root.page.trail
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.dim
                font.pixelSize: Theme.captionSize
            }
            Text {
                width: parent.width
                text: root.page.title
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.text
                font.pixelSize: Theme.titleSize
                font.bold: true
            }
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: root.page.note
            wrapMode: Text.Wrap
            color: Theme.dim
            font.pixelSize: Theme.textSize
        }

        Flow {
            width: parent.width
            spacing: Theme.smallSpacing

            Repeater {
                model: root.page.links

                ActionButton {
                    required property var modelData
                    text: modelData.label
                    width: Math.min(implicitContentWidth + 24, content.width)
                    onClicked: root.picked(modelData.id)
                    onActiveFocusChanged: {
                        if (activeFocus)
                            root.reveal(this);
                    }
                }
            }
        }

        Grid {
            width: parent.width
            columns: root.columns
            spacing: Theme.gap
            enabled: root.editor.error === ""

            Repeater {
                model: root.sections

                Rectangle {
                    id: card

                    required property var modelData

                    width: (content.width - (root.columns - 1) * Theme.gap) / root.columns
                    height: options.implicitHeight + 2 * Theme.cardPadding
                    radius: Theme.cardRadius
                    color: Theme.panel
                    border.color: Theme.border
                    opacity: enabled ? 1 : 0.5

                    Column {
                        id: options

                        x: Theme.cardPadding
                        y: Theme.cardPadding
                        width: parent.width - 2 * Theme.cardPadding
                        spacing: Theme.gap

                        Text {
                            width: parent.width
                            text: card.modelData.title
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.accent
                            font.pixelSize: Theme.noteSize
                            font.bold: true
                        }

                        Repeater {
                            model: card.modelData.options

                            Option {
                                id: control

                                required property var modelData
                                // Kept: on leaving the page, the item is already another one.
                                property var anchor: []
                                property string widgetType: ""

                                width: options.width
                                option: modelData
                                stored: root.editor.value(root.item[0], root.item[1], modelData.key)
                                Component.onCompleted: {
                                    anchor = root.item[0];
                                    widgetType = root.item[1];
                                }
                                onEdited: (value, delay, typing) => root.editor.set(anchor, widgetType, option, value, delay, typing)
                                onDropped: root.editor.cancel(anchor, option.key)
                                onCommitted: root.editor.flush()
                                onActiveFocusChanged: {
                                    if (activeFocus)
                                        root.reveal(control);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
