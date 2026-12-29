import QtQuick
import Quickshell
// Without the import Quickshell doesn't register the folder's types. By itself it
// compiles nothing: no type from there is named here.
import "settings"

// Creates the settings window on open and destroys it on close. The files in
// "settings/" are only loaded then: an error there doesn't stop the shell from opening.
Scope {
    id: root

    required property string path // the vtnc.json
    property var window: null
    readonly property bool isOpen: window !== null

    function open() {
        if (window)
            return "ok";
        const component = Qt.createComponent(Qt.resolvedUrl("settings/SettingsWindow.qml"));
        const next = component.status === Component.Ready ? component.createObject(root, { path: path }) : null;
        if (!next) {
            console.warn("vtnc: the settings window didn't open: " + component.errorString());
            return "the settings window has an error and didn't open. See the log: quickshell log -p \"" + Quickshell.shellDir + "\"";
        }
        // Only next cycle: the window doesn't destroy itself inside its own signal.
        next.closed.connect(() => Qt.callLater(root.close));
        window = next;
        return "ok";
    }

    function close() {
        if (!window)
            return;
        window.save(); // what was still waiting to be saved
        window.destroy();
        window = null;
    }
}
