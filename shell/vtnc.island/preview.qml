import QtQuick
import Quickshell
import Quickshell.Io
import "common"
import "core"

// "vtnc preview <widget>": draws one widget into a PNG and quits. It is its own
// Quickshell config, run with no screen: no islands, no commands, and nothing is
// written besides the picture. bin/vtnc sets the environment.
ShellRoot {
    id: root

    readonly property string name: Quickshell.env("VTNC_PREVIEW_NAME")
    readonly property string directory: Quickshell.env("VTNC_PREVIEW_CONFIG") // a copy of the user's
    property Item group: null
    property bool failed: false

    FileView {
        id: config
        path: root.directory + "/vtnc.json"
        blockAllReads: true
        printErrors: false
    }

    Snapshot {
        id: snapshot
        out: Quickshell.env("VTNC_PREVIEW_OUT")
        onSettled: root.reveal()
    }

    function number(value, fallback) {
        return Number.isFinite(value) ? Math.round(value) : fallback;
    }

    // On an island like the one of the first group that has the widget, with the
    // options it has there.
    function drawWidget() {
        let data = null;
        try {
            data = JSON.parse(config.text());
        } catch (error) {
            console.warn("vtnc-preview: invalid vtnc.json, using the defaults: " + error.message);
        }
        let home = null;
        let entry = null;
        for (const key in data?.groups ?? {}) {
            const list = data.groups[key]?.widgets;
            entry = Array.isArray(list) ? list.find(widget => widget?.type === name) : undefined;
            if (entry) {
                home = data.groups[key].homeIsland;
                break;
            }
        }
        const island = data?.islands?.[home] ?? Object.values(data?.islands ?? {})[0] ?? {};

        let given = {};
        const text = Quickshell.env("VTNC_PREVIEW_OPTIONS");
        if (text) {
            try {
                given = JSON.parse(text);
            } catch (error) {
                return snapshot.fail("--options isn't valid JSON: " + error.message);
            }
            if (typeof given !== "object" || given === null || Array.isArray(given))
                return snapshot.fail("--options must be a JSON object.");
        }

        const window = canvas.createObject(root);
        const skin = islandComponent.createObject(window.contentItem, {
            color: island.background || "#000000",
            radius: number(island.radius, 20),
            paddingX: number(island.padding?.x, 16),
            paddingY: number(island.padding?.y, 8),
            foreground: island.foreground || "#f2f2f2"
        });
        group = skin.group;
        group.load([Object.assign({}, entry, given, { type: name })]);
        if (failed)
            return snapshot.fail("the widget didn't load.");
        snapshot.take(skin);
    }

    // Drawn even if it doesn't want to show now, or there would be nothing to see.
    function reveal() {
        for (let i = 0; i < group.children.length; i++) {
            const widget = group.children[i].item;
            if (!widget)
                continue;
            if (widget.wantsShow === false) {
                console.warn("vtnc-preview: the widget doesn't want to show right now (\"wantsShow\" is false); drawn anyway.");
                widget.visible = true;
            }
            if (widget.width <= 0 || widget.height <= 0)
                console.warn("vtnc-preview: the widget has no size right now.");
        }
        hideCursors(group);
        group.forceLayout();
    }

    // A blinking text cursor on screen leaves the island's corners opaque in the
    // picture: the text fields lose the focus, and with it the cursor.
    function hideCursors(item) {
        if (item.cursorVisible !== undefined)
            item.focus = false;
        for (let i = 0; i < item.children.length; i++)
            hideCursors(item.children[i]);
    }

    Component {
        id: canvas

        FloatingWindow {
            implicitWidth: 1600
            implicitHeight: 1000
        }
    }

    Component {
        id: islandComponent

        // Like the island's skin. Not a ClippingRectangle: with no screen it draws nothing.
        Rectangle {
            id: skin

            clip: true

            property int paddingX
            property int paddingY
            property color foreground
            readonly property Group group: content

            width: Math.max(1, Math.ceil(content.implicitWidth) + 2 * paddingX)
            height: Math.max(1, Math.ceil(content.implicitHeight) + 2 * paddingY)

            Group {
                id: content

                x: skin.paddingX
                y: skin.paddingY
                foreground: skin.foreground
                collapse: false
                userDirectory: root.directory + "/widgets"
                onFailed: root.failed = true
            }
        }
    }

    // Not in Component.onCompleted: quitting from there is ignored.
    Timer {
        running: true
        interval: 0
        onTriggered: root.drawWidget()
    }
}
