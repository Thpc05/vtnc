import QtQuick

// A unica face do vtnc.pages-editor. Tudo o que o module entrega esta
// declarado aqui (decisao 3.5b): a lista de pages, a page aberta, a grade
// dela, os widgets dentro dela, o catalogo do que da para acrescentar, e as
// funcoes que sao o unico caminho para mudar qualquer coisa.
//
// Cru de proposito: isto e andaime da Settings. A passada estetica dos
// faces e de um passo bem mais tarde, depois que a estrutura fechar.
Rectangle {
    // As cores da shell (0.526), entregues pelo module. Uma face nao
    // importa o tema — ela importa so QtQuick (3.5b) e recebe tudo por
    // propriedade, que e tambem o unico canal que atravessa a fronteira
    // de um plugin de terceiro.
    required property var palette

    id: root

    required property var pageNames
    required property string selectedPage
    required property var selectedGrid
    required property var widgets
    required property var catalog
    required property var facesOf
    required property var faceOfWidget
    required property var selectPage
    required property var createPage
    required property var deletePage
    required property var nudgeGrid
    required property var addWidget
    required property var removeWidget
    required property var nudgeCell
    required property var setFace
    required property var optionSchemaOf
    required property var optionValuesOf
    required property var optionProblemsOf
    required property var setOption
    required property var optionsScreenOf
    required property string lastOptionRefusal
    required property var colorRoles

    // 0.535: a acao de cada entrada do widget (bloco 3b).
    required property var inputsOf
    required property var actionsOf
    required property var setInput
    required property var placeholders
    required property string lastInputRefusal

    color: root.palette.surfaceContainer
    border.color: root.palette.surfaceContainerHighest
    border.width: 1
    radius: 4

    component Chip: Rectangle {
        id: chip
        property string label
        property bool active
        signal activated

        width: label.length * 7 + 20
        height: 22
        radius: 11
        color: active ? root.palette.primary : root.palette.surfaceContainerHighest

        Text {
            anchors.centerIn: parent
            text: chip.label
            color: active ? root.palette.overPrimary : root.palette.overSurface
            font.pixelSize: 12
        }

        MouseArea {
            anchors.fill: parent
            onClicked: chip.activated()
        }
    }

    // Sete papeis de cor em fila nao cabem na largura util do painel: a
    // camada 4 pegou a fila inteira vazando para fora. Chip menor e, ainda
    // assim, dentro de um Flow que quebra a linha — um papel novo na lista
    // da 3.4c nao pode voltar a estourar a borda.
    component RoleChip: Rectangle {
        id: roleChip
        property string label
        property bool active
        signal activated

        width: label.length * 5.5 + 12
        height: 18
        radius: 9
        color: active ? root.palette.primary : root.palette.surfaceContainerHighest

        Text {
            anchors.centerIn: parent
            text: roleChip.label
            color: active ? root.palette.overPrimary : root.palette.overSurface
            font.pixelSize: 9
        }

        MouseArea {
            anchors.fill: parent
            onClicked: roleChip.activated()
        }
    }

    // Um par de setas em volta de um numero. O mesmo gesto que o
    // island-editor usa para offset e tamanho: a celula e inteira, entao
    // nao ha o que digitar, so somar e subtrair.
    component Stepper: Row {
        id: stepper
        property string label
        property int value
        signal stepped(int delta)

        spacing: 4

        Text {
            text: stepper.label
            color: root.palette.overSurfaceVariant
            font.pixelSize: 11
            anchors.verticalCenter: parent.verticalCenter
        }
        Chip { label: "-"; onActivated: stepper.stepped(-1) }
        Text {
            text: String(stepper.value)
            color: root.palette.overSurface
            font.pixelSize: 12
            width: 20
            horizontalAlignment: Text.AlignHCenter
            anchors.verticalCenter: parent.verticalCenter
        }
        Chip { label: "+"; onActivated: stepper.stepped(1) }
    }

    Column {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        // --- as pages que existem -------------------------------------
        Row {
            spacing: 6
            Text {
                text: "Pages:"
                color: root.palette.overSurface
                font.pixelSize: 12
                anchors.verticalCenter: parent.verticalCenter
            }
            Repeater {
                model: root.pageNames
                delegate: Chip {
                    required property string modelData
                    label: modelData
                    active: modelData === root.selectedPage
                    onActivated: root.selectPage(modelData)
                }
            }
        }

        Row {
            spacing: 6

            Rectangle {
                width: 130
                height: 24
                color: root.palette.surfaceContainerLowest
                border.color: newName.activeFocus ? root.palette.primary : root.palette.surfaceContainerHighest
                border.width: 1
                radius: 3

                TextInput {
                    id: newName
                    anchors.fill: parent
                    anchors.margins: 6
                    verticalAlignment: TextInput.AlignVCenter
                    color: root.palette.overSurface
                    font.pixelSize: 12
                    clip: true
                    selectByMouse: true
                    onAccepted: { root.createPage(text); text = ""; }
                }

                Text {
                    anchors.fill: newName
                    visible: newName.text.length === 0 && !newName.activeFocus
                    text: "new page name"
                    color: root.palette.outline
                    font.pixelSize: 12
                    verticalAlignment: Text.AlignVCenter
                }
            }

            Chip {
                label: "+ create"
                anchors.verticalCenter: parent.verticalCenter
                onActivated: { root.createPage(newName.text); newName.text = ""; }
            }

            // Apagar uma page em uso NAO e acidente: as islands que a
            // vestiam caem no estado empty (decisao 14.3), de proposito e
            // visivelmente, em vez de a shell fingir que nada aconteceu.
            Chip {
                label: "delete page"
                visible: root.selectedPage !== ""
                anchors.verticalCenter: parent.verticalCenter
                onActivated: root.deletePage(root.selectedPage)
            }
        }

        // --- a grade da page aberta -----------------------------------
        Row {
            spacing: 14
            visible: root.selectedPage !== ""

            Text {
                text: "grid of " + root.selectedPage + ":"
                color: root.palette.overSurface
                font.pixelSize: 12
                anchors.verticalCenter: parent.verticalCenter
            }
            Stepper {
                label: "cols"
                value: root.selectedGrid.cols ?? 10
                onStepped: (delta) => root.nudgeGrid("cols", delta)
            }
            Stepper {
                label: "rows"
                value: root.selectedGrid.rows ?? 4
                onStepped: (delta) => root.nudgeGrid("rows", delta)
            }
        }

        // --- o que da para acrescentar --------------------------------
        Row {
            spacing: 6
            visible: root.selectedPage !== ""

            Text {
                text: "add widget:"
                color: root.palette.overSurfaceVariant
                font.pixelSize: 11
                anchors.verticalCenter: parent.verticalCenter
            }
            Repeater {
                model: root.catalog
                delegate: Chip {
                    required property var modelData
                    label: "+ " + modelData.title
                    onActivated: root.addWidget(modelData.module)
                }
            }
        }

        // --- os widgets dentro dela -----------------------------------
        Text {
            visible: root.selectedPage !== "" && root.widgets.length === 0
            text: "no widgets in this page yet"
            color: root.palette.outline
            font.pixelSize: 11
        }

        Repeater {
            model: root.widgets

            // Apertado de proposito: quatro steppers mais o nome e o botao
            // nao cabem nos 540 px uteis do painel com o espacamento largo
            // do resto da tela — foi o que a camada 4 pegou.
            delegate: Column {
                id: widgetRow
                required property var modelData
                required property int index

                spacing: 3

                Row {
                spacing: 4

                Text {
                    text: widgetRow.modelData.module
                    color: root.palette.overSurface
                    font.pixelSize: 12
                    width: 90
                    elide: Text.ElideRight
                    anchors.verticalCenter: parent.verticalCenter
                }
                Stepper {
                    label: "x"
                    value: widgetRow.modelData.cell.x ?? 0
                    onStepped: (delta) => root.nudgeCell(widgetRow.index, "x", delta)
                }
                Stepper {
                    label: "y"
                    value: widgetRow.modelData.cell.y ?? 0
                    onStepped: (delta) => root.nudgeCell(widgetRow.index, "y", delta)
                }
                Stepper {
                    label: "w"
                    value: widgetRow.modelData.cell.w ?? 1
                    onStepped: (delta) => root.nudgeCell(widgetRow.index, "w", delta)
                }
                Stepper {
                    label: "h"
                    value: widgetRow.modelData.cell.h ?? 1
                    onStepped: (delta) => root.nudgeCell(widgetRow.index, "h", delta)
                }
                Chip {
                    label: "remove"
                    anchors.verticalCenter: parent.verticalCenter
                    onActivated: root.removeWidget(widgetRow.index)
                }
                }

                // A face numa linha propria, e nao ao lado das celulas:
                // quatro steppers mais o nome ja ocupam a largura util do
                // painel, e foi assim que a linha vazou para fora na 0.508.
                // Os nomes vem do registro, nunca escritos aqui (3.5).
                Row {
                    spacing: 6
                    leftPadding: 90

                    Text {
                        text: "face:"
                        color: root.palette.outline
                        font.pixelSize: 11
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Repeater {
                        model: root.facesOf(widgetRow.modelData.module)
                        delegate: Chip {
                            required property var modelData
                            label: modelData.title
                            active: modelData.face === root.faceOfWidget(widgetRow.modelData)
                            onActivated: root.setFace(widgetRow.index, modelData.face)
                        }
                    }
                }

                // --- a tela propria da face, se ela trouxer uma (0.516) --
                //
                // O escape da 3.4, e o ponto que a 3.4d chama de "onde a
                // regra se perde". O que o mantem de pe:
                //
                //  - a tela recebe `values` JA RESOLVIDOS (papel de cor ja
                //    virou cor) e um `setOption`. Nada mais. Ela nao
                //    alcanca Config, nem CliRunner, nem o registro - e
                //    pela mesma razao de sempre (4.14): carregada por URL
                //    absoluta, importar as entranhas da shell lhe daria
                //    uma COPIA, nao acesso;
                //  - `setOption` confere contra o schema antes de gravar,
                //    entao a tela escolhe a APARENCIA do controle, nunca o
                //    que cabe na configuracao;
                //  - se ela nao carregar, as linhas geradas aparecem no
                //    lugar. Pagina em branco seria pior do que simples.
                Loader {
                    id: ownScreen
                    readonly property var screen: root.optionsScreenOf(widgetRow.modelData)
                    readonly property bool wanted: screen.url !== ""
                    readonly property bool failed: wanted && status === Loader.Error

                    x: 90
                    width: widgetRow.width - 90
                    height: wanted && !failed ? screen.rows * 22 : 0
                    active: wanted
                    asynchronous: false

                    onScreenChanged: ownScreen.reload()
                    Component.onCompleted: ownScreen.reload()
                    function reload() {
                        if (!ownScreen.wanted) { ownScreen.setSource(""); return; }
                        ownScreen.setSource(ownScreen.screen.url, {
                            values: Qt.binding(() => root.optionValuesOf(widgetRow.modelData)),
                            setOption: Qt.binding(() => (function (key, value) {
                                return root.setOption(widgetRow.index, key, value);
                            })),
                        });
                    }
                }

                Text {
                    visible: ownScreen.failed
                    leftPadding: 90
                    text: "⚠ this face's own options screen failed to load — showing the generated controls"
                    color: root.palette.warning
                    font.pixelSize: 10
                }

                Text {
                    visible: root.lastOptionRefusal !== ""
                    leftPadding: 90
                    text: "⚠ option refused by the shell — " + root.lastOptionRefusal
                    color: root.palette.warning
                    font.pixelSize: 10
                }

                // --- as opcoes da face vestido (0.510, decisao 3.4) ----
                //
                // Nada aqui conhece opcao nenhuma pelo nome: o painel
                // desenha o controle que a declaracao pediu, e so os
                // cinco da 3.4b existem. Uma face novo traz as opcoes
                // dele e esta tela nao muda.
                //
                // 0.516: ficam escondidos quando a face traz tela propria
                // E ela carregou. Se ela falhou, voltam - e a queda.
                Repeater {
                    model: (ownScreen.wanted && !ownScreen.failed)
                        ? [] : root.optionSchemaOf(widgetRow.modelData)

                    delegate: Row {
                        id: optionRow
                        required property var modelData

                        readonly property var values: root.optionValuesOf(widgetRow.modelData)
                        readonly property var value: values[modelData.key]

                        spacing: 6
                        leftPadding: 90

                        Text {
                            text: optionRow.modelData.title + ":"
                            color: root.palette.outline
                            font.pixelSize: 11
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        // toggle
                        Chip {
                            visible: optionRow.modelData.kind === "toggle"
                            label: optionRow.value ? "on" : "off"
                            active: !!optionRow.value
                            onActivated: root.setOption(widgetRow.index, optionRow.modelData.key, !optionRow.value)
                        }

                        // number: o passo vem da declaracao, e o limite e
                        // imposto aqui tambem - o botao nao oferece sair
                        // da faixa que a face pediu.
                        Row {
                            visible: optionRow.modelData.kind === "number"
                            spacing: 4
                            Chip {
                                label: "-"
                                onActivated: root.setOption(widgetRow.index, optionRow.modelData.key,
                                    Math.max(optionRow.modelData.min,
                                             optionRow.value - (optionRow.modelData.step ?? 1)))
                            }
                            Text {
                                text: String(optionRow.value)
                                color: root.palette.overSurface
                                font.pixelSize: 12
                                width: 26
                                horizontalAlignment: Text.AlignHCenter
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Chip {
                                label: "+"
                                onActivated: root.setOption(widgetRow.index, optionRow.modelData.key,
                                    Math.min(optionRow.modelData.max,
                                             optionRow.value + (optionRow.modelData.step ?? 1)))
                            }
                            Text {
                                visible: (optionRow.modelData.unit ?? "plain") !== "plain"
                                text: optionRow.modelData.unit ?? ""
                                color: root.palette.outlineVariant
                                font.pixelSize: 10
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        // choice
                        Row {
                            visible: optionRow.modelData.kind === "choice"
                            spacing: 4
                            Repeater {
                                model: optionRow.modelData.choices ?? []
                                delegate: Chip {
                                    required property var modelData
                                    label: modelData.title
                                    active: modelData.value === optionRow.value
                                    onActivated: root.setOption(widgetRow.index, optionRow.modelData.key, modelData.value)
                                }
                            }
                        }

                        // role: papel do esquema, nunca uma cor digitada
                        // (decisao 3.4b/3.4c).
                        Flow {
                            visible: optionRow.modelData.kind === "role"
                            width: root.width - 200
                            spacing: 3
                            Repeater {
                                model: root.colorRoles
                                delegate: RoleChip {
                                    required property string modelData
                                    label: modelData
                                    active: modelData === optionRow.value
                                    onActivated: root.setOption(widgetRow.index, optionRow.modelData.key, modelData)
                                }
                            }
                        }

                        // text: confirmado so no fim da edicao, nunca a
                        // cada tecla - cada confirmacao e uma escrita.
                        Rectangle {
                            visible: optionRow.modelData.kind === "text"
                            width: 150
                            height: 22
                            color: root.palette.surfaceContainerLowest
                            border.color: optionField.activeFocus ? root.palette.primary : root.palette.surfaceContainerHighest
                            border.width: 1
                            radius: 3

                            TextInput {
                                id: optionField
                                anchors.fill: parent
                                anchors.margins: 5
                                verticalAlignment: TextInput.AlignVCenter
                                color: root.palette.overSurface
                                font.pixelSize: 11
                                clip: true
                                selectByMouse: true
                                text: optionRow.modelData.kind === "text" ? (optionRow.value ?? "") : ""
                                onEditingFinished: root.setOption(widgetRow.index, optionRow.modelData.key, text)
                            }
                        }
                    }
                }

                // O que a shell RECUSOU do meta da face, dito em voz alta
                // (decisao 3.4d). Nao desenhar e esconder o problema; o
                // autor da face precisa saber que aquela opcao sumiu.
                Repeater {
                    model: root.optionProblemsOf(widgetRow.modelData)

                    delegate: Text {
                        required property var modelData
                        leftPadding: 90
                        text: "⚠ option rejected: " + modelData.error
                        color: root.palette.warning
                        font.pixelSize: 10
                    }
                }

                // --- o que este widget faz quando alguem o toca -------
                //
                // Bloco 3b, e esta aqui e nao numa tela propria porque e
                // o MESMO objeto que ja tem face e opcoes: separar faria
                // o usuario procurar o mesmo widget em dois lugares.
                //
                // Uma entrada so aparece se o module disse que a aceita.
                // As reservadas aparecem TRAVADAS, com o motivo (3b.3) —
                // esconde-las faria o usuario procurar para sempre por
                // uma configuracao que nunca vai existir.
                Repeater {
                    model: root.inputsOf(widgetRow.modelData)

                    delegate: Column {
                        required property var modelData
                        readonly property var actions: root.actionsOf(widgetRow.modelData)
                        readonly property bool locked: modelData.locked

                        leftPadding: 90
                        spacing: 2

                        Row {
                            spacing: 6

                            Text {
                                text: modelData.title
                                color: root.palette.overSurface
                                font.pixelSize: 10
                                width: 70
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                visible: parent.parent.locked
                                text: "🔒 the module keeps this one"
                                      + (modelData.why ? " — " + modelData.why : "")
                                color: root.palette.overSurface
                                opacity: 0.6
                                font.pixelSize: 10
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            // O dropdown da 3b.2, como fila de chips: as
                            // acoes do module, mais "nothing". Vazio
                            // quando o module nao declara acao nenhuma,
                            // que hoje e o caso de todos os do vtnc — uma
                            // acao util precisa de um alvo que so o
                            // usuario sabe.
                            Repeater {
                                model: parent.parent.locked ? [] : parent.parent.actions

                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property var row: widgetRow.modelData
                                    width: chipText.implicitWidth + 12
                                    height: 18
                                    radius: 9
                                    color: root.palette.surfaceContainerHighest
                                    anchors.verticalCenter: parent.verticalCenter

                                    Text {
                                        id: chipText
                                        anchors.centerIn: parent
                                        text: modelData.title ?? modelData.name
                                        color: root.palette.overSurface
                                        font.pixelSize: 10
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: root.setInput(widgetRow.index, 
                                            parent.parent.parent.modelData.kind,
                                            { action: modelData.name })
                                    }
                                }
                            }
                        }

                        // O campo livre (3b.2). Uma linha de texto, e o
                        // que se digita nela vai como argumentos para a
                        // CLI — nunca para um shell.
                        Row {
                            visible: !parent.locked
                            spacing: 6

                            Rectangle {
                                width: 260
                                height: 20
                                color: root.palette.surfaceContainerLowest
                                border.color: commandField.activeFocus
                                    ? root.palette.primary : root.palette.surfaceContainerHighest
                                border.width: 1
                                radius: 3

                                TextInput {
                                    id: commandField
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: root.palette.overSurface
                                    font.pixelSize: 10
                                    clip: true
                                    text: modelData.commandText

                                    // Escrever a cada tecla mandaria um
                                    // comando pela metade para a CLI a
                                    // cada letra. Enter confirma.
                                    onAccepted: root.setInput(widgetRow.index, modelData.kind,
                                        text.trim() === "" ? null : { command: text })
                                }
                            }

                            Text {
                                text: modelData.source === "module-default" ? "(the module's default)"
                                      : modelData.source === "unset" ? "(nothing yet — type a command and press Enter)"
                                      : modelData.source === "broken" ? "⚠ " + modelData.problem
                                      : ""
                                color: modelData.source === "broken"
                                       ? root.palette.warning : root.palette.overSurface
                                opacity: modelData.source === "broken" ? 1 : 0.6
                                font.pixelSize: 10
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }
                }

                // Os marcadores, mostrados uma vez por widget em vez de
                // por entrada: o usuario nao tem como adivinhar que eles
                // existem, e sem eles um comando teria de citar a island
                // pelo nome — o que amarraria a page a ela (20.16).
                Text {
                    visible: root.inputsOf(widgetRow.modelData).some((i) => !i.locked)
                    leftPadding: 90
                    text: "in a command, " + root.placeholders.map((p) => "{" + p + "}").join(" and ")
                          + " stand for where the widget is"
                    color: root.palette.overSurface
                    opacity: 0.5
                    font.pixelSize: 10
                }

                Text {
                    visible: root.lastInputRefusal !== ""
                    leftPadding: 90
                    text: "⚠ action refused — " + root.lastInputRefusal
                    color: root.palette.warning
                    font.pixelSize: 10
                }
            }
        }
    }
}
