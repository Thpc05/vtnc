import QtQuick
import QtQuick.Controls.Basic
import "Theme.js" as Theme

// O lado direito: caminho, título e as opções do item, em seções lado a lado
// quando cabem. Refeito só quando o item muda, nunca quando um valor muda.
Flickable {
    id: root

    required property var page // { trail, title, anchor, widgetType, options, links, note }
    required property Store store
    signal picked(string id)

    readonly property int margin: width < 500 ? 14 : 24
    readonly property int gap: 16
    // Em texto: os controles só são refeitos se as opções ou o dono delas
    // mudarem. Outra mudança no arquivo não tira o foco do campo em uso.
    readonly property string itemText: JSON.stringify([page.anchor, page.widgetType, page.options])
    readonly property var item: JSON.parse(itemText) // [anchor, widgetType, options]
    readonly property var sections: {
        const list = [];
        for (const option of item[2]) {
            const title = option.section ?? "Opções";
            let section = list.find(entry => entry.title === title);
            if (!section)
                list.push(section = { title: title, options: [] });
            section.options.push(option);
        }
        return list;
    }
    readonly property int columns: Math.max(1, Math.min(3, sections.length, Math.floor((width - 2 * margin + gap) / (260 + gap))))

    contentWidth: width
    contentHeight: content.implicitHeight + 2 * margin
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    // Arrastar o mouse não rola a página: não briga com as barras e os campos.
    acceptedButtons: Qt.NoButton

    ScrollBar.vertical: ScrollBar {}

    onItemTextChanged: contentY = 0

    // Ao chegar com Tab a algo fora da vista, rola até lá.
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
        spacing: 12

        Column {
            width: parent.width
            spacing: 2

            Text {
                width: parent.width
                text: root.page.trail
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.dim
                font.pixelSize: 12
            }
            Text {
                width: parent.width
                text: root.page.title
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.text
                font.pixelSize: 22
                font.bold: true
            }
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: root.page.note
            wrapMode: Text.Wrap
            color: Theme.dim
            font.pixelSize: 14
        }

        Flow {
            width: parent.width
            spacing: 8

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
            spacing: root.gap
            enabled: root.store.error === ""

            Repeater {
                model: root.sections

                Rectangle {
                    id: card

                    required property var modelData

                    width: (content.width - (root.columns - 1) * root.gap) / root.columns
                    height: options.implicitHeight + 28
                    radius: 12
                    color: Theme.panel
                    border.color: Theme.border
                    opacity: enabled ? 1 : 0.5

                    Column {
                        id: options

                        x: 14
                        y: 14
                        width: parent.width - 28
                        spacing: 16

                        Text {
                            width: parent.width
                            text: card.modelData.title
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.accent
                            font.pixelSize: 13
                            font.bold: true
                        }

                        Repeater {
                            model: card.modelData.options

                            Option {
                                id: control

                                required property var modelData
                                // Guardados: ao sair da página, o item já é outro.
                                property var anchor: []
                                property string widgetType: ""

                                width: options.width
                                option: modelData
                                stored: root.store.value(root.item[0], root.item[1], modelData.key)
                                Component.onCompleted: {
                                    anchor = root.item[0];
                                    widgetType = root.item[1];
                                }
                                onEdited: (value, delay, typing) => root.store.set(anchor, widgetType, option.key, value, option.default, delay, typing)
                                onDropped: root.store.cancel(anchor, option.key)
                                onCommitted: root.store.flush()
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
