import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets

// A pele: fundo, cantos, padding, posição e monitor. Mostra o group que o
// manager mandar; o tamanho alvo é o do group mais o padding.
Scope {
    id: root

    required property string name
    required property Manager manager
    // Em texto, para só avisar quem lê quando a island de fato mudar.
    readonly property string islandText: JSON.stringify({ name: name, options: manager.known[name].options })
    readonly property var island: JSON.parse(islandText) // { name, options }
    readonly property var options: island.options
    // O que o manager manda mostrar: { active, current, hidden }.
    readonly property var view: manager.viewOf(island)

    // Ajustes do morph: nome -> [padrão, máximo].
    readonly property var morphRules: ({ duration: [350, 5000], bounce: [1, 2], recoil: [2, 20] })
    readonly property int duration: Math.round(setting("duration"))
    readonly property real bounce: setting("bounce")

    // Quantos pixels, no máximo, a pele se move junto do morph (0 desliga): em
    // direção às bordas do anchor ao encolher, para longe delas ao crescer. Sem
    // borda em um eixo, ela muda para os dois lados e não se move nele. A janela
    // começa essa distância antes, para a pele não ser cortada.
    readonly property int recoil: Math.round(setting("recoil"))

    // Bordas em que cada anchor encosta.
    readonly property var anchorEdges: ({
            "top-left": ["top", "left"],
            "top": ["top"],
            "top-right": ["top", "right"],
            "left": ["left"],
            "center": [],
            "right": ["right"],
            "bottom-left": ["bottom", "left"],
            "bottom": ["bottom"],
            "bottom-right": ["bottom", "right"]
        })
    readonly property string anchorName: anchorEdges.hasOwnProperty(options.anchor) ? options.anchor : "top"
    readonly property var edges: anchorEdges[anchorName]

    readonly property int offsetX: number(options.offset?.x, 0)
    readonly property int offsetY: number(options.offset?.y, 0)
    readonly property int paddingX: number(options.padding?.x, 16)
    readonly property int paddingY: number(options.padding?.y, 8)

    // Só dá para reservar espaço junto a uma única borda (não em canto nem no centro).
    readonly property bool reserve: options.reserve === true && edges.length === 1

    // Nome do monitor. Se vazio na descrição, é o que estiver em foco quando a
    // island nasce (ou quando a descrição passa a ficar vazia) e não muda mais.
    readonly property string configuredMonitor: String(options.monitor || "")
    property string monitorName: ""
    readonly property var screens: Quickshell.screens.filter(screen => screen.name === monitorName)

    function number(value, fallback) {
        return Number.isFinite(value) ? Math.round(value) : fallback;
    }

    // O valor em options.morph: undefined se não foi dado, null se é inválido
    // (fora de 0 ao máximo, ou "morph" não é um objeto).
    function morphValue(key) {
        const morph = options.morph;
        const value = typeof morph === "object" && morph !== null ? morph[key] : morph;
        if (value === undefined)
            return undefined;
        return value !== morph && Number.isFinite(value) && value >= 0 && value <= morphRules[key][1] ? value : null;
    }

    function setting(key) {
        return morphValue(key) ?? morphRules[key][0];
    }

    onScreensChanged: manager.setPresent(name, screens.length > 0)

    // Em um só passo: um nome vazio no meio tiraria a island da tela.
    onConfiguredMonitorChanged: {
        monitorName = configuredMonitor || Hyprland.focusedMonitor?.name || "";
    }

    readonly property var problems: {
        const list = [];
        if (anchorName !== options.anchor)
            list.push("anchor \"" + options.anchor + "\" desconhecido, usando \"top\".");
        if (options.reserve === true && !reserve)
            list.push("\"reserve\" só vale no meio de uma borda; ignorado.");
        for (const key in morphRules) {
            if (morphValue(key) === null)
                list.push("\"morph." + key + "\" deve ser um número de 0 a " + morphRules[key][1] + ", usando " + morphRules[key][0] + ".");
        }
        return list;
    }
    property var warned: []

    onProblemsChanged: warnProblems()

    function warnProblems() {
        for (const problem of problems) {
            if (!warned.includes(problem))
                console.warn("vtnc: island \"" + name + "\": " + problem);
        }
        warned = problems;
    }

    function pickMonitor() {
        // focusedMonitor é nulo até o Hyprland responder.
        if (monitorName === "" && Hyprland.focusedMonitor)
            monitorName = Hyprland.focusedMonitor.name;
    }

    Component.onCompleted: {
        warnProblems();
        monitorName = configuredMonitor;
        pickMonitor();
        manager.setPresent(name, screens.length > 0);
    }

    Connections {
        target: Hyprland
        function onFocusedMonitorChanged() {
            root.pickMonitor();
        }
    }

    // Se o Hyprland não informar o monitor em foco, usa o primeiro da lista.
    Timer {
        interval: 2000
        running: root.monitorName === ""
        onTriggered: {
            if (Quickshell.screens.length === 0)
                return;
            console.warn("vtnc: island \"" + root.island.name + "\": monitor em foco desconhecido, usando o primeiro.");
            root.monitorName = Quickshell.screens[0].name;
        }
    }

    Variants {
        // Trocar de monitor ou de anchor refaz a janela; o resto muda no lugar.
        model: root.screens.map(screen => ({ screen: screen, anchor: root.anchorName }))

        PanelWindow {
            id: window

            required property var modelData
            readonly property var monitor: modelData.screen
            screen: monitor

            property Item activeGroup: null // o que está na tela
            property Item currentGroup: null // o dos comandos; difere sob um "autoOpen"
            property Item defaultGroup: null

            // Só o group "current" que pede o teclado o recebe, e o perde assim
            // que deixa de ser "current".
            readonly property bool wantsKeyboard: currentGroup !== null && currentGroup.isCurrent && currentGroup.wantsKeyboard

            // Sem binding em "active": o próprio grab o desliga ao cair.
            onWantsKeyboardChanged: syncGrab()

            function syncGrab() {
                grab.active = wantsKeyboard;
            }

            // A janela é maior que a pele, para não ser redimensionada durante o
            // morph. Já começa com folga; só cresce, e só quando um alvo não couber.
            property int canvasWidth: Math.min(600, monitor.width)
            property int canvasHeight: Math.min(480, monitor.height)

            // Folga para o bounce (no máximo, cerca de 13% com bounce 2).
            function fit() {
                const width = Math.ceil(1.15 * Math.max(morph.targetWidth, morph.width)) + 2 * root.recoil;
                const height = Math.ceil(1.15 * Math.max(morph.targetHeight, morph.height)) + 2 * root.recoil;
                canvasWidth = Math.max(canvasWidth, Math.min(width, monitor.width + 2 * root.recoil));
                canvasHeight = Math.max(canvasHeight, Math.min(height, monitor.height + 2 * root.recoil));
            }

            function padded(size, padding) {
                return Math.max(1, Math.ceil(size) + 2 * padding);
            }

            // Onde o conteúdo fica na janela com a pele no tamanho alvo.
            function rest(start, end, space, size, padding) {
                if (root.edges.includes(start))
                    return root.recoil + padding;
                return Math.round(root.edges.includes(end) ? space - root.recoil - padding - size : (space - size) / 2);
            }

            // Cria os groups que o manager passou a ter vivos. Cada um se
            // remove sozinho quando morre, depois de sumir.
            function sync() {
                const view = root.view;
                const alive = [root.manager.defaultEntry(root.island), ...root.manager.autoEntries(root.island), view.active, ...view.hidden];
                for (const entry of alive) {
                    let found = false;
                    for (let i = 0; i < instances.count; i++)
                        found = found || (instances.get(i).entryId === entry.id && instances.get(i).groupName === entry.name);
                    if (!found)
                        instances.append({ entryId: entry.id, groupName: entry.name });
                }
            }

            Component.onCompleted: {
                root.manager.dropWanted(root.name);
                sync();
            }

            Connections {
                target: root
                function onViewChanged() {
                    window.sync();
                }
                function onRecoilChanged() {
                    window.fit();
                }
            }

            ListModel {
                id: instances
            }

            Morph {
                id: morph
                targetWidth: window.padded(window.activeGroup?.implicitWidth ?? 0, root.paddingX)
                targetHeight: window.padded(window.activeGroup?.implicitHeight ?? 0, root.paddingY)
                duration: root.duration
                bounce: root.bounce
                onTargetWidthChanged: window.fit()
                onTargetHeightChanged: window.fit()
            }

            anchors {
                top: root.edges.includes("top")
                bottom: root.edges.includes("bottom")
                left: root.edges.includes("left")
                right: root.edges.includes("right")
            }
            // O offset vale a partir das bordas em que a island encosta.
            margins {
                top: root.offsetY - root.recoil
                bottom: root.offsetY - root.recoil
                left: root.offsetX - root.recoil
                right: root.offsetX - root.recoil
            }

            implicitWidth: canvasWidth
            implicitHeight: canvasHeight
            // Só a pele recebe cliques. Sem "item": ele leria a posição no meio do
            // recoil, e a área ficaria fora do lugar depois.
            mask: Region {
                x: skin.x
                y: skin.y
                width: skin.width
                height: skin.height
                radius: Math.floor(Math.min(skin.radius, skin.width / 2, skin.height / 2))
            }

            // O compositor já soma a margem à zona reservada (offset incluído).
            // A zona é sempre a do defaultGroup, sem animação; o recoil devolve o
            // que foi tirado da margem.
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: {
                if (!root.reserve)
                    return 0;
                if (root.edges[0] === "top" || root.edges[0] === "bottom")
                    return root.recoil + window.padded(window.defaultGroup?.implicitHeight ?? 0, root.paddingY);
                return root.recoil + window.padded(window.defaultGroup?.implicitWidth ?? 0, root.paddingX);
            }

            color: "transparent"
            WlrLayershell.namespace: "vtnc"
            WlrLayershell.keyboardFocus: wantsKeyboard ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            // Segura o teclado na island mesmo com o mouse fora dela. Um clique
            // fora (em qualquer monitor) desfaz o grab e fecha o group.
            HyprlandFocusGrab {
                id: grab
                windows: [window]
                onCleared: {
                    const group = window.currentGroup;
                    group.closeRequested();
                    // O grab só termina de cair depois deste sinal. Se outro
                    // group voltou, refaz no próximo ciclo caso ele peça.
                    if (window.currentGroup !== group)
                        Qt.callLater(window.syncGrab);
                }
            }

            // Encostada nas bordas do anchor: cresce para longe delas.
            ClippingRectangle {
                id: skin

                x: root.edges.includes("left") ? root.recoil : root.edges.includes("right") ? parent.width - root.recoil - width : Math.round((parent.width - width) / 2)
                y: root.edges.includes("top") ? root.recoil : root.edges.includes("bottom") ? parent.height - root.recoil - height : Math.round((parent.height - height) / 2)
                width: Math.max(1, Math.round(morph.width))
                height: Math.max(1, Math.round(morph.height))
                color: root.options.background || "#000000"
                radius: root.number(root.options.radius, 20)

                // Move a pele inteira, com o conteúdo junto.
                transform: Translate {
                    x: root.recoil * morph.recoilX * (root.edges.includes("right") - root.edges.includes("left"))
                    y: root.recoil * morph.recoilY * (root.edges.includes("bottom") - root.edges.includes("top"))
                }

                // Anteparo: o mouse não alcança um group coberto, nem a parte
                // dele que passa da pele.
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -10000
                    z: 1
                    visible: root.view.active.id !== root.view.current.id
                    acceptedButtons: Qt.AllButtons
                    onWheel: wheel => wheel.accepted = true

                    HoverHandler {
                        blocking: true
                    }
                }

                Repeater {
                    model: instances

                    Group {
                        id: group

                        required property int entryId
                        required property string groupName
                        // Um group removido guarda a última descrição enquanto some.
                        readonly property var found: root.manager.groups[groupName]
                        property var description: null
                        // Em texto: os widgets só são refeitos se a lista mudar.
                        readonly property string widgetsText: JSON.stringify(description?.widgets ?? [])
                        property string loadedText: "[]"
                        readonly property bool isDefault: entryId === 0 && groupName === root.island.options.defaultGroup
                        readonly property bool isActive: matches(root.view.active)
                        readonly property bool isCurrent: matches(root.view.current)
                        readonly property bool isAuto: entryId < 0
                        readonly property bool isAlive: isActive || isDefault || root.view.hidden.some(entry => matches(entry))
                            || (isAuto && root.manager.autoEntries(root.island).some(entry => matches(entry)))

                        function matches(entry) {
                            return entry.id === entryId && entry.name === groupName;
                        }

                        function update() {
                            if (Array.isArray(found?.widgets))
                                description = found;
                        }

                        function fill() {
                            if (widgetsText === loadedText)
                                return;
                            loadedText = widgetsText;
                            load(JSON.parse(widgetsText));
                            forceLayout();
                        }

                        onFoundChanged: update()
                        onWidgetsTextChanged: fill()
                        onIsDefaultChanged: {
                            if (isDefault)
                                window.defaultGroup = group;
                        }

                        // Invisible é só transparente: continua medindo e vivo.
                        opacity: 0
                        // O "current" coberto continua recebendo teclas; o mouse
                        // fica no anteparo, entre ele e o "active".
                        enabled: isActive || isCurrent
                        z: isActive ? 2 : 0
                        // Um "autoOpen" some inteiro, sem tirar widgets do lugar.
                        collapse: !isAuto
                        // Só desliza o que está à vista: um group que entra na
                        // tela já nasce no lugar final.
                        slideDuration: isActive && opacity > 0 ? root.duration : 0
                        // Fixo na janela, no lugar final: só a pele se mexe no morph.
                        // Centralizar na pele a cada quadro faz o conteúdo tremer.
                        // Quando o group muda de largura, desliza até o novo lugar.
                        // Anima a posição em relação a uma referência que não muda
                        // se a janela crescer.
                        readonly property real reference: root.edges.includes("left") ? 0 : root.edges.includes("right") ? skin.parent.width : skin.parent.width / 2
                        property real place: window.rest("left", "right", skin.parent.width, width, root.paddingX) - reference
                        Behavior on place {
                            enabled: group.slideDuration > 0
                            NumberAnimation {
                                duration: group.slideDuration
                                easing.type: Easing.OutQuart
                            }
                        }
                        x: reference + place - skin.x
                        y: window.rest("top", "bottom", skin.parent.height, height, root.paddingY) - skin.y
                        onWantsShowChanged: {
                            if (isAuto)
                                root.manager.setWanted(root.island, groupName, wantsShow);
                        }
                        spacing: root.number(description?.spacing, 8)
                        foreground: root.options.foreground || "#f2f2f2"
                        onCloseRequested: root.manager.closeFrom(root.island, entryId)

                        // O conteúdo antigo some no primeiro terço; o novo
                        // aparece no resto.
                        function refresh() {
                            fade.stop();
                            const to = isActive ? 1 : 0;
                            if (root.duration === 0 || opacity === to) {
                                opacity = to;
                                finish();
                                return;
                            }
                            wait.duration = isActive && opacity === 0 ? root.duration / 3 : 0;
                            step.duration = isActive ? root.duration * 2 / 3 : root.duration / 3;
                            step.to = to;
                            fade.start();
                        }

                        function finish() {
                            if (!isAlive)
                                Qt.callLater(group.reap);
                        }

                        function reap() {
                            if (isAlive) // voltou a valer antes de ser removido
                                return;
                            for (let i = 0; i < instances.count; i++) {
                                if (instances.get(i).entryId === entryId && instances.get(i).groupName === groupName) {
                                    instances.remove(i);
                                    return;
                                }
                            }
                        }

                        onIsActiveChanged: {
                            if (isActive)
                                window.activeGroup = group;
                            refresh();
                        }
                        onIsCurrentChanged: {
                            if (isCurrent)
                                window.currentGroup = group;
                        }
                        onIsAliveChanged: refresh()

                        Component.onCompleted: {
                            update();
                            fill();
                            forceLayout();
                            if (isDefault)
                                window.defaultGroup = group;
                            if (isActive)
                                window.activeGroup = group;
                            if (isCurrent)
                                window.currentGroup = group;
                            // Ao abrir a shell, sem animação.
                            if (morph.ready)
                                refresh();
                            else
                                opacity = isActive ? 1 : 0;
                        }

                        SequentialAnimation {
                            id: fade
                            onFinished: group.finish()

                            PauseAnimation {
                                id: wait
                            }
                            NumberAnimation {
                                id: step
                                target: group
                                property: "opacity"
                            }
                        }
                    }
                }
            }
        }
    }
}
