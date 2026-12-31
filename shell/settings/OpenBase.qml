import QtQuick
import Quickshell
import Quickshell.Io

// Which base is open, when it isn't vtnc's: asked to "vtnc get base" when the
// window opens or gets the focus, and when the file with the chosen base is
// written, even with the same name.
Scope {
    id: root

    required property string path // the file with the chosen base

    property string other: "" // "" for "vtnc", or with no shell open
    property bool again: false // a change while the question ran

    // Watching only. It also tells when the file is created or swapped, and
    // nothing about the other files of the folder.
    FileView {
        path: root.path
        preload: false
        printErrors: false
        watchChanges: true
        onFileChanged: changed.restart()
    }

    Timer {
        id: changed
        interval: 100
        onTriggered: root.check()
    }

    Process {
        id: command
        command: ["bash", Quickshell.shellPath("../../bin/vtnc"), "get", "base"]
        stdout: StdioCollector {
            onStreamFinished: {
                const line = /^([a-z][a-z0-9]*)  \(in use/m.exec(text);
                root.other = line && line[1] !== "vtnc" ? line[1] : "";
            }
        }
        onExited: {
            if (!root.again)
                return;
            root.again = false;
            // A process can't be started again from its own "exited": next cycle.
            Qt.callLater(root.check);
        }
    }

    Component.onCompleted: check()

    function check() {
        if (command.running)
            again = true;
        else
            command.running = true;
    }
}
