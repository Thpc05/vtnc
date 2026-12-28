import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets

// A pele: fundo, cantos, padding, posição e monitor. Mostra o group que o
// manager mandar; o tamanho alvo é o do group mais o padding.
Scope {
    id: root

    required property var island // { name, options, group }
    required property Manager manager
    readonly property var options: island.options
    // O que o manager manda mostrar: { active, hidden }.
    readonly property var view: manager.stateOf(island)

    // Ajustes do morph.
    readonly property int duration: Math.round(setting("duration", 350, 5000))
    readonly property real bounce: setting("bounce", 1, 2)

    // Quantos pixels a pele se move junto do morph (0 desliga): em direção às
    // bordas do anchor ao encolher, para longe delas ao crescer. A janela começa
    // essa distância antes, para a pele não ser cortada.
    readonly property int recoil: Math.round(setting("recoil", 2, 20))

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

    // Nome do monitor. Se vazio na descrição, é o que estiver em foco ao iniciar
    // e não muda mais.
    property string monitorName: options.monitor || ""
    readonly property var screens: Quickshell.screens.filter(screen => screen.name === monitorName)

    function number(value, fallback) {
        return Number.isFinite(value) ? Math.round(value) : fallback;
    }

    // Número entre 0 e "max" em options.morph; fora disso, o padrão com aviso.
    function setting(key, fallback, max) {
        const morph = options.morph;
        const value = typeof morph === "object" && morph !== null ? morph[key] : morph;
        if (value === undefined)
            return fallback;
        if (value !== morph && Number.isFinite(value) && value >= 0 && value <= max)
            return value;
        console.warn("vtnc: island \"" + island.name + "\": \"morph." + key + "\" deve ser um número de 0 a " + max + ", usando " + fallback + ".");
        return fallback;
    }

    onScreensChanged: manager.setPresent(island.name, screens.length > 0)

    function pickMonitor() {
        // focusedMonitor é nulo até o Hyprland responder.
        if (monitorName === "" && Hyprland.focusedMonitor)
            monitorName = Hyprland.focusedMonitor.name;
    }

    Component.onCompleted: {
        if (anchorName !== options.anchor)
            console.warn("vtnc: island \"" + island.name + "\": anchor \"" + options.anchor + "\" desconhecido, usando \"top\".");
        if (options.reserve === true && !reserve)
            console.warn("vtnc: island \"" + island.name + "\": \"reserve\" só vale no meio de uma borda; ignorado.");
        pickMonitor();
        manager.setPresent(island.name, screens.length > 0);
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
        model: root.screens

        PanelWindow {
            id: window

            required property var modelData
            screen: modelData

            property Item activeGroup: null
            property Item defaultGroup: null

            // Só o group "active" que pede o teclado o recebe, e o perde assim
            // que deixa de ser "active".
            readonly property bool wantsKeyboard: activeGroup !== null && activeGroup.isActive && activeGroup.wantsKeyboard

            // Sem binding em "active": o próprio grab o desliga ao cair.
            onWantsKeyboardChanged: syncGrab()

            function syncGrab() {
                grab.active = wantsKeyboard;
            }

            // A janela é maior que a pele, para não ser redimensionada durante o
            // morph. Já começa com folga; só cresce, e só quando um alvo não couber.
            property int canvasWidth: Math.min(600, modelData.width)
            property int canvasHeight: Math.min(480, modelData.height)

            // Folga para o bounce (no máximo, cerca de 13% com bounce 2).
            function fit() {
                const width = Math.ceil(1.15 * Math.max(morph.targetWidth, morph.width)) + 2 * root.recoil;
                const height = Math.ceil(1.15 * Math.max(morph.targetHeight, morph.height)) + 2 * root.recoil;
                canvasWidth = Math.max(canvasWidth, Math.min(width, modelData.width + 2 * root.recoil));
                canvasHeight = Math.max(canvasHeight, Math.min(height, modelData.height + 2 * root.recoil));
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
                const alive = [root.manager.defaultEntry(root.island), view.active, ...view.hidden];
                for (const entry of alive) {
                    let found = false;
                    for (let i = 0; i < instances.count; i++)
                        found = found || instances.get(i).entryId === entry.id;
                    if (!found)
                        instances.append({ entryId: entry.id, groupName: entry.name });
                }
            }

            Component.onCompleted: sync()

            Connections {
                target: root
                function onViewChanged() {
                    window.sync();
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
                    const group = window.activeGroup;
                    group.closeRequested();
                    // O grab só termina de cair depois deste sinal. Se outro
                    // group voltou, refaz no próximo ciclo caso ele peça.
                    if (window.activeGroup !== group)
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
                    x: root.recoil * morph.recoil * (root.edges.includes("right") - root.edges.includes("left"))
                    y: root.recoil * morph.recoil * (root.edges.includes("bottom") - root.edges.includes("top"))
                }

                Repeater {
                    model: instances

                    Group {
                        id: group

                        required property int entryId
                        required property string groupName
                        readonly property var description: root.manager.groups[groupName]
                        readonly property bool isActive: root.view.active.id === entryId
                        readonly property bool isAlive: isActive || entryId === 0 || root.view.hidden.some(entry => entry.id === entryId)

                        // Invisible é só transparente: continua medindo e vivo.
                        opacity: 0
                        enabled: isActive
                        // Fixo na janela, no lugar final: só a pele se mexe no morph.
                        // Centralizar na pele a cada quadro faz o conteúdo tremer.
                        x: window.rest("left", "right", skin.parent.width, width, root.paddingX) - skin.x
                        y: window.rest("top", "bottom", skin.parent.height, height, root.paddingY) - skin.y
                        widgets: description.widgets
                        spacing: root.number(description.spacing, 8)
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
                            for (let i = 0; i < instances.count; i++) {
                                if (instances.get(i).entryId === entryId) {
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
                        onIsAliveChanged: refresh()

                        Component.onCompleted: {
                            forceLayout();
                            if (entryId === 0)
                                window.defaultGroup = group;
                            if (isActive)
                                window.activeGroup = group;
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
