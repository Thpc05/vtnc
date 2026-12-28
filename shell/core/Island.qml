import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// A pele: fundo, cantos, padding, posição e monitor. O tamanho vem do group.
Scope {
    id: root

    required property var island // { name, options, group }
    readonly property var options: island.options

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

            anchors {
                top: root.edges.includes("top")
                bottom: root.edges.includes("bottom")
                left: root.edges.includes("left")
                right: root.edges.includes("right")
            }
            // O offset vale a partir das bordas em que a island encosta.
            margins {
                top: root.offsetY
                bottom: root.offsetY
                left: root.offsetX
                right: root.offsetX
            }

            implicitWidth: skin.width
            implicitHeight: skin.height

            // O compositor já soma a margem à zona reservada (offset incluído).
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: !root.reserve ? 0 : (root.edges[0] === "top" || root.edges[0] === "bottom") ? skin.height : skin.width

            focusable: false
            color: "transparent"
            WlrLayershell.namespace: "vtnc"

            Rectangle {
                id: skin

                anchors.centerIn: parent
                width: Math.max(1, Math.ceil(group.implicitWidth) + 2 * root.paddingX)
                height: Math.max(1, Math.ceil(group.implicitHeight) + 2 * root.paddingY)
                color: root.options.background || "#000000"
                radius: root.number(root.options.radius, 20)

                Group {
                    id: group

                    anchors.centerIn: parent
                    widgets: root.island.group.widgets
                    spacing: root.number(root.island.group.spacing, 8)
                    foreground: root.options.foreground || "#f2f2f2"
                }
            }
        }
    }
}
