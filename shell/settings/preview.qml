import QtQuick
import Quickshell
import "common"

// "vtnc preview settings": draws the settings window into a PNG and quits. It is
// its own Quickshell config, run with no screen: nothing is written besides the
// picture. bin/vtnc sets the environment.
ShellRoot {
    id: root

    readonly property string directory: Quickshell.env("VTNC_PREVIEW_CONFIG") // a copy of the user's

    Snapshot {
        id: snapshot
        out: Quickshell.env("VTNC_PREVIEW_OUT")
    }

    function draw() {
        const component = Qt.createComponent(Qt.resolvedUrl("SettingsWindow.qml"));
        const properties = { path: directory + "/vtnc.json" };
        const size = Quickshell.env("VTNC_PREVIEW_SIZE"); // "480x620"
        if (size) {
            const parts = size.split("x").map(Number);
            properties.implicitWidth = parts[0];
            properties.implicitHeight = parts[1];
        }
        const window = component.status === Component.Ready ? component.createObject(root, properties) : null;
        if (!window)
            return snapshot.fail("the settings window didn't load. " + component.errorString());

        const page = Quickshell.env("VTNC_PREVIEW_PAGE");
        if (page) {
            // "group/clock/1" is the node ["group", "clock", 1].
            const parts = page.split("/");
            if (parts[0] === "group" && parts.length === 3)
                parts[2] = Number(parts[2]);
            const id = JSON.stringify(parts);
            if (!window.index[id])
                return snapshot.fail("there is no page \"" + page + "\". Pages: "
                    + Object.keys(window.index).map(key => JSON.parse(key).join("/")).join(", "));
            window.pick(id);
        }

        const scene = Array.from(window.contentItem.children).find(item => item.objectName === "scene");
        if (!scene)
            return snapshot.fail("the settings window has no item named \"scene\".");
        // The window color isn't part of the item.
        background.createObject(scene, { color: window.color });
        snapshot.take(scene);
    }

    Component {
        id: background

        Rectangle {
            anchors.fill: parent
            z: -1
        }
    }

    // Not in Component.onCompleted: quitting from there is ignored.
    Timer {
        running: true
        interval: 0
        onTriggered: root.draw()
    }
}
