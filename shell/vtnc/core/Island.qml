import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets

// The skin: background, corners, padding, position and monitor. Shows the group
// the manager says; the target size is the group's plus the padding.
Scope {
    id: root

    required property string name
    required property Manager manager
    required property string widgetsDirectory // the user's widgets
    // As text, so readers are only notified when the island really changes.
    readonly property string islandText: JSON.stringify({ name: name, options: manager.known[name].options })
    readonly property var island: JSON.parse(islandText) // { name, options }
    readonly property var options: island.options
    // What the manager says to show: { active, current, hidden }.
    readonly property var view: manager.viewOf(island)

    // Morph settings: name -> [default, maximum].
    readonly property var morphRules: ({ duration: [350, 5000], bounce: [1, 2], recoil: [2, 20] })
    readonly property int duration: Math.round(setting("duration"))
    readonly property real bounce: setting("bounce")

    // How many pixels, at most, the skin moves along with the morph (0 turns it
    // off): toward the anchor edges when shrinking, away from them when growing.
    // With no edge on an axis, it changes on both sides and doesn't move on it.
    // The window starts that distance earlier, so the skin isn't cut off.
    readonly property int recoil: Math.round(setting("recoil"))

    // Edges each anchor touches.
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

    // Space can only be reserved next to a single edge (not in a corner or center).
    readonly property bool reserve: options.reserve === true && edges.length === 1

    // Monitor name. If empty in the description, it is the focused one when the
    // island is born (or when the description becomes empty) and doesn't change.
    readonly property string configuredMonitor: String(options.monitor || "")
    property string monitorName: ""
    readonly property var screens: Quickshell.screens.filter(screen => screen.name === monitorName)

    function number(value, fallback) {
        return Number.isFinite(value) ? Math.round(value) : fallback;
    }

    // The value in options.morph: undefined if not given, null if invalid
    // (outside 0 to the maximum, or "morph" isn't an object).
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

    // In one step: an empty name in between would take the island off screen.
    onConfiguredMonitorChanged: {
        monitorName = configuredMonitor || Hyprland.focusedMonitor?.name || "";
    }

    readonly property var problems: {
        const list = [];
        if (anchorName !== options.anchor)
            list.push("unknown anchor \"" + options.anchor + "\", using \"top\".");
        if (options.reserve === true && !reserve)
            list.push("\"reserve\" only works in the middle of an edge; ignored.");
        for (const key in morphRules) {
            if (morphValue(key) === null)
                list.push("\"morph." + key + "\" must be a number from 0 to " + morphRules[key][1] + ", using " + morphRules[key][0] + ".");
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
        // focusedMonitor is null until Hyprland answers.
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

    // If Hyprland doesn't report the focused monitor, uses the first in the list.
    Timer {
        interval: 2000
        running: root.monitorName === ""
        onTriggered: {
            if (Quickshell.screens.length === 0)
                return;
            console.warn("vtnc: island \"" + root.island.name + "\": focused monitor unknown, using the first one.");
            root.monitorName = Quickshell.screens[0].name;
        }
    }

    Variants {
        // Changing monitor or anchor rebuilds the window; the rest changes in place.
        model: root.screens.map(screen => ({ screen: screen, anchor: root.anchorName }))

        PanelWindow {
            id: window

            required property var modelData
            readonly property var monitor: modelData.screen
            screen: monitor

            property Item activeGroup: null // the one on screen
            property Item currentGroup: null // the commands' one; differs under an "autoOpen"
            property Item defaultGroup: null

            // Only the "current" group that asks for the keyboard gets it, and loses
            // it as soon as it is no longer "current".
            readonly property bool wantsKeyboard: currentGroup !== null && currentGroup.isCurrent && currentGroup.wantsKeyboard

            // No binding on "active": the grab itself turns it off when it drops.
            onWantsKeyboardChanged: syncGrab()

            function syncGrab() {
                grab.active = wantsKeyboard;
            }

            // The window is bigger than the skin, so it isn't resized during the
            // morph. It starts with slack; only grows, and only when a target won't fit.
            property int canvasWidth: Math.min(600, monitor.width)
            property int canvasHeight: Math.min(480, monitor.height)

            // Slack for the bounce (at most about 13% with bounce 2).
            function fit() {
                const width = Math.ceil(1.15 * Math.max(morph.targetWidth, morph.width)) + 2 * root.recoil;
                const height = Math.ceil(1.15 * Math.max(morph.targetHeight, morph.height)) + 2 * root.recoil;
                canvasWidth = Math.max(canvasWidth, Math.min(width, monitor.width + 2 * root.recoil));
                canvasHeight = Math.max(canvasHeight, Math.min(height, monitor.height + 2 * root.recoil));
            }

            function padded(size, padding) {
                return Math.max(1, Math.ceil(size) + 2 * padding);
            }

            // Where the content sits in the window with the skin at the target size.
            function rest(start, end, space, size, padding) {
                if (root.edges.includes(start))
                    return root.recoil + padding;
                return Math.round(root.edges.includes(end) ? space - root.recoil - padding - size : (space - size) / 2);
            }

            // Creates the groups the manager now has alive. Each one removes
            // itself when it dies, after fading out.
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
            // The offset counts from the edges the island touches.
            margins {
                top: root.offsetY - root.recoil
                bottom: root.offsetY - root.recoil
                left: root.offsetX - root.recoil
                right: root.offsetX - root.recoil
            }

            implicitWidth: canvasWidth
            implicitHeight: canvasHeight
            // Only the skin gets clicks. No "item": it would read the position in the
            // middle of the recoil, and the area would end up out of place.
            mask: Region {
                x: skin.x
                y: skin.y
                width: skin.width
                height: skin.height
                radius: Math.floor(Math.min(skin.radius, skin.width / 2, skin.height / 2))
            }

            // The compositor already adds the margin to the reserved zone (offset
            // included). The zone is always the defaultGroup's, without animation;
            // the recoil gives back what was taken from the margin.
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

            // Keeps the keyboard on the island even with the mouse outside it. A
            // click outside (on any monitor) drops the grab and closes the group.
            HyprlandFocusGrab {
                id: grab
                windows: [window]
                onCleared: {
                    const group = window.currentGroup;
                    group.closeRequested();
                    // The grab only finishes dropping after this signal. If another
                    // group came back, redo it next cycle in case it asks.
                    if (window.currentGroup !== group)
                        Qt.callLater(window.syncGrab);
                }
            }

            // Against the anchor edges: grows away from them.
            ClippingRectangle {
                id: skin

                x: root.edges.includes("left") ? root.recoil : root.edges.includes("right") ? parent.width - root.recoil - width : Math.round((parent.width - width) / 2)
                y: root.edges.includes("top") ? root.recoil : root.edges.includes("bottom") ? parent.height - root.recoil - height : Math.round((parent.height - height) / 2)
                width: Math.max(1, Math.round(morph.width))
                height: Math.max(1, Math.round(morph.height))
                color: root.options.background || "#000000"
                radius: root.number(root.options.radius, 20)

                // Moves the whole skin, content included.
                transform: Translate {
                    x: root.recoil * morph.recoilX * (root.edges.includes("right") - root.edges.includes("left"))
                    y: root.recoil * morph.recoilY * (root.edges.includes("bottom") - root.edges.includes("top"))
                }

                // Shield: the mouse can't reach a covered group, nor the part of
                // it that goes past the skin.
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
                        // A removed group keeps the last description while it fades.
                        readonly property var found: root.manager.groups[groupName]
                        property var description: null
                        // As text: widgets are only rebuilt if the list changes.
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

                        // Invisible is just transparent: still measures and lives.
                        opacity: 0
                        // A covered "current" still gets keys; the mouse stays on
                        // the shield, between it and "active".
                        enabled: isActive || isCurrent
                        z: isActive ? 2 : 0
                        // An "autoOpen" fades whole, without moving widgets around.
                        collapse: !isAuto
                        userDirectory: root.widgetsDirectory
                        // Only slides what is in sight: a group entering the screen
                        // is born already in its final place.
                        slideDuration: isActive && opacity > 0 ? root.duration : 0
                        // Fixed on the window, in the final place: only the skin moves
                        // in the morph. Centering on the skin every frame makes the
                        // content shake. When the group changes width, it slides to
                        // the new place. Animates the position relative to a reference
                        // that doesn't change if the window grows.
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

                        // The old content fades out in the first third; the new one
                        // fades in over the rest.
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
                            if (isAlive) // became valid again before being removed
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
                            // On shell startup, no animation.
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
