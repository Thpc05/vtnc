import QtQuick
import Quickshell
import Quickshell.Io
import "core"
// Without the import Quickshell doesn't register the folder's types.
import "settings"

// "vtnc preview": draws one widget, or the settings window, into a PNG and quits.
// It is its own Quickshell config, run with no screen: no islands, no commands,
// and nothing is written besides the picture. bin/vtnc sets the environment.
ShellRoot {
    id: root

    readonly property string name: Quickshell.env("VTNC_PREVIEW_NAME")
    readonly property string out: Quickshell.env("VTNC_PREVIEW_OUT")
    readonly property string directory: Quickshell.env("VTNC_PREVIEW_CONFIG") // a copy of the user's
    property Item shot: null // what the picture is of
    property Item group: null
    property bool failed: false

    FileView {
        id: config
        path: root.directory + "/vtnc.json"
        blockAllReads: true
        printErrors: false
    }

    function fail(message) {
        console.warn("vtnc-preview: " + message);
        Qt.quit();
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
                return fail("--options isn't valid JSON: " + error.message);
            }
            if (typeof given !== "object" || given === null || Array.isArray(given))
                return fail("--options must be a JSON object.");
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
            return fail("the widget didn't load.");
        shot = skin;
    }

    function drawSettings() {
        const component = Qt.createComponent(Qt.resolvedUrl("settings/SettingsWindow.qml"));
        const properties = { path: directory + "/vtnc.json" };
        const size = Quickshell.env("VTNC_PREVIEW_SIZE"); // "480x620"
        if (size) {
            const parts = size.split("x").map(Number);
            properties.implicitWidth = parts[0];
            properties.implicitHeight = parts[1];
        }
        const window = component.status === Component.Ready ? component.createObject(root, properties) : null;
        if (!window)
            return fail("the settings window didn't load. " + component.errorString());

        const page = Quickshell.env("VTNC_PREVIEW_PAGE");
        if (page) {
            // "group/clock/1" is the node ["group", "clock", 1].
            const parts = page.split("/");
            if (parts[0] === "group" && parts.length === 3)
                parts[2] = Number(parts[2]);
            const id = JSON.stringify(parts);
            if (!window.index[id])
                return fail("there is no page \"" + page + "\". Pages: "
                    + Object.keys(window.index).map(key => JSON.parse(key).join("/")).join(", "));
            window.pick(id);
        }

        const scene = Array.from(window.contentItem.children).find(item => item.objectName === "scene");
        if (!scene)
            return fail("the settings window has no item named \"scene\".");
        // The window color isn't part of the item.
        background.createObject(scene, { color: window.color });
        shot = scene;
    }

    // Drawn even if it doesn't want to show now, or there would be nothing to see.
    function reveal() {
        for (let i = 0; group && i < group.children.length; i++) {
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
        if (group)
            hideCursors(group);
        group?.forceLayout();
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
        id: background

        Rectangle {
            anchors.fill: parent
            z: -1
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
        onTriggered: {
            if (root.name === "settings")
                root.drawSettings();
            else
                root.drawWidget();
            if (root.shot)
                wait.start();
        }
    }

    // Services (battery, network, sound) take a moment to answer.
    Timer {
        id: wait
        interval: 1800
        onTriggered: {
            root.reveal();
            grab.start();
        }
    }

    Timer {
        id: grab
        interval: 100
        onTriggered: {
            const started = root.shot.grabToImage(result => {
                if (!result.saveToFile(root.out))
                    console.warn("vtnc-preview: couldn't save the picture.");
                Qt.quit();
            });
            if (!started)
                root.fail("couldn't draw the picture.");
        }
    }
}
