import QtQuick

// A unica face de vtnc.presets-editor: a pagina de Presets.
//
// Tudo o que o module entrega esta declarado aqui (3.5b). Uma face nao
// importa nada alem de QtQuick — nem o tema, nem a CLI, nem os presets.
Rectangle {
    required property var palette

    id: root

    required property var presets
    required property var parts
    required property var applied
    required property bool loaded
    required property bool factoryDirEmpty
    required property var save
    required property var apply
    required property var remove
    required property var nameProblem

    // Quais partes vao entrar no proximo preset salvo. Todas marcadas de
    // saida: salvar o todo e o caso comum e deixar de fora e o raro
    // (decisao do Theo), entao o padrao e o todo.
    property var chosen: ({})

    function isChosen(part) {
        return root.chosen[part] !== false;
    }

    function toggle(part) {
        const next = Object.assign({}, root.chosen);
        next[part] = !root.isChosen(part);
        root.chosen = next;
    }

    function chosenList() {
        const out = [];
        for (const entry of root.parts) if (root.isChosen(entry.part)) out.push(entry.part);
        return out;
    }

    readonly property string saveProblem: {
        if (nameField.text.length === 0) return "name it first";
        const bad = root.nameProblem(nameField.text);
        if (bad !== "") return bad;
        if (root.chosenList().length === 0) return "pick at least one part";
        return "";
    }

    color: root.palette.surfaceContainer
    border.color: root.palette.surfaceContainerHighest
    border.width: 1
    radius: 4

    component Chip: Rectangle {
        id: chip
        property string label
        property bool active
        property bool dimmed: false
        signal activated

        width: label.length * 8 + 20
        height: 24
        radius: 12
        opacity: dimmed ? 0.45 : 1
        color: active ? root.palette.primary : root.palette.surfaceContainerHighest

        Text {
            anchors.centerIn: parent
            text: chip.label
            color: chip.active ? root.palette.overPrimary : root.palette.overSurface
            font.pixelSize: 12
        }

        MouseArea {
            anchors.fill: parent
            onClicked: chip.activated()
        }
    }

    Column {
        id: body
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 10
        spacing: 10

        // ---- salvar ---------------------------------------------------
        Text {
            text: "Save the current setup as a preset"
            color: root.palette.overSurface
            font.pixelSize: 13
            font.bold: true
        }

        Row {
            spacing: 8

            Rectangle {
                width: 220
                height: 24
                radius: 4
                color: root.palette.surfaceContainerLowest
                border.color: nameField.activeFocus ? root.palette.primary : root.palette.surfaceContainerHighest
                border.width: 1
                anchors.verticalCenter: parent.verticalCenter

                TextInput {
                    id: nameField
                    anchors.fill: parent
                    anchors.margins: 5
                    color: root.palette.overSurface
                    font.pixelSize: 12
                    selectByMouse: true
                    onAccepted: if (root.saveProblem === "") root.save(text, root.chosenList())
                }
            }

            Chip {
                label: "save"
                active: root.saveProblem === ""
                dimmed: root.saveProblem !== ""
                anchors.verticalCenter: parent.verticalCenter
                onActivated: if (root.saveProblem === "") root.save(nameField.text, root.chosenList())
            }

            Text {
                visible: root.saveProblem !== ""
                text: root.saveProblem
                color: root.palette.warning
                font.pixelSize: 11
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        // Uma caixa por parte. O preset pode ser salvo parcial (6.2), e
        // aplicar deixa intocado o que ele nao contem — e por isso que
        // desmarcar aqui tem consequencia, e nao e so economia de
        // arquivo.
        Flow {
            width: parent.width
            spacing: 6

            Repeater {
                model: root.parts
                Chip {
                    required property var modelData
                    label: modelData.page
                    active: root.isChosen(modelData.part)
                    onActivated: root.toggle(modelData.part)
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: root.palette.outline; opacity: 0.4 }

        // ---- a lista --------------------------------------------------
        Text {
            text: root.applied.name
                  ? "Applied: " + root.applied.name + " — Revert on the other pages goes back to it"
                  : "No preset applied yet, so Revert is off on every other page"
            color: root.palette.overSurface
            font.pixelSize: 12
        }

        Text {
            visible: root.loaded && root.presets.length === 0
            width: parent.width
            wrapMode: Text.WordWrap
            text: "No presets yet. Save one above and it appears here.\n"
                  + "The factory presets ship inside the shell folder and are read-only, "
                  + "so they can never be corrupted — that folder is still empty."
            color: root.palette.overSurface
            opacity: 0.7
            font.pixelSize: 12
        }

        Repeater {
            model: root.presets

            Rectangle {
                required property var modelData

                width: body.width
                height: row.height + 16
                radius: 4
                color: root.palette.surfaceContainerLowest

                Column {
                    id: row
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8
                    spacing: 4

                    Row {
                        spacing: 8

                        Text {
                            text: modelData.name
                            color: root.palette.overSurface
                            font.pixelSize: 12
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            visible: modelData.factory
                            text: "factory · read-only"
                            color: root.palette.overSurface
                            opacity: 0.6
                            font.pixelSize: 11
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Chip {
                            label: "apply"
                            active: !modelData.problem
                            dimmed: !!modelData.problem
                            anchors.verticalCenter: parent.verticalCenter
                            onActivated: if (!modelData.problem) root.apply(modelData.name)
                        }

                        // Um de fabrica nao se apaga (6.4): o botao nao
                        // aparece, em vez de aparecer e recusar.
                        Chip {
                            visible: !modelData.factory
                            label: "delete"
                            anchors.verticalCenter: parent.verticalCenter
                            onActivated: root.remove(modelData.name)
                        }
                    }

                    Text {
                        text: modelData.problem
                              ? "⚠ " + modelData.problem
                              : "contains: " + (modelData.slices ?? []).join(", ")
                        color: modelData.problem ? root.palette.warning : root.palette.overSurface
                        opacity: modelData.problem ? 1 : 0.7
                        font.pixelSize: 11
                    }
                }
            }
        }
    }
}
