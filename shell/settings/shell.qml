import QtQuick
import Quickshell
import Quickshell.Io

// The settings window, a Quickshell config of its own: it doesn't need the base.
// bin/vtnc opens it and asks it to close. An error in the window stops the whole
// config from loading, and the command shows it.
// Closing hides the window at once; the program ends after its last "vtnc" command.
ShellRoot {
    id: root

    property bool closing: false
    property bool saved: true // false: a typed keybind change couldn't be sent
    property bool asked: false // a command is closing it and takes the result
    property bool answered: false // the result was given: the program is ending

    function leave() {
        if (closing)
            return;
        // In this order: "end", which may run as soon as "closing" is set, needs
        // "saved", and hiding the window may save a field before "finish" sees it.
        saved = window.finish();
        closing = true;
        window.visible = false;
    }

    // Ends the program if nothing is being saved and no command waits for the result.
    function end() {
        if (!closing || answered || window.saving || waiting.running)
            return;
        answered = true;
        // No command to answer: what wasn't saved goes to the log.
        const failure = window.unsaved(saved);
        if (failure !== "")
            console.warn("vtnc: " + failure);
        // Only next cycle: the window doesn't quit inside its own signal.
        Qt.callLater(Qt.quit);
    }

    // A command that was told "saving" asks again; one that stops asking is gone.
    Timer {
        id: waiting
        interval: 2000
        onTriggered: {
            root.asked = false;
            root.end();
        }
    }

    SettingsWindow {
        id: window

        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/vtnc/vtnc.json"
        otherBase: openBase.other
        onFocused: openBase.check()
        onSavingChanged: root.end()
        onClosed: {
            root.leave();
            root.end();
        }
    }

    // Not in the preview, which draws only your files.
    OpenBase {
        id: openBase
        path: window.path.substring(0, window.path.lastIndexOf("/")) + "/base"
    }

    // Nothing here waits for a command: an answer goes out at once.
    IpcHandler {
        target: "settings"

        // "close" answers like "result", or "closing" when another command asked
        // first. "result": "saving" (ask again), "ok" or what couldn't be saved.
        function close(): string {
            if (root.asked || root.answered)
                return "closing";
            root.asked = true;
            root.leave();
            return result();
        }

        function result(): string {
            if (window.saving) {
                waiting.restart();
                return "saving";
            }
            root.answered = true;
            const failure = window.unsaved(root.saved);
            // Only next cycle: the answer goes out first.
            Qt.callLater(Qt.quit);
            return failure === "" ? "ok" : failure;
        }

        function state(): string {
            return root.closing ? "closing" : "open";
        }
    }
}
