import QtQuick
import Quickshell
import Quickshell.Io

// One "vtnc" command at a time, for the changes of the window: "done" gives the
// exit code and what it wrote to stderr, without the "vtnc: " of its lines.
Process {
    id: root

    signal done(int code, string message)

    // Leaves out of the messages what the window already asks about or shows.
    environment: ({ VTNC_FROM_SETTINGS: "1" })
    // Both are read: the command writes its answer to them.
    stdout: StdioCollector {}
    stderr: StdioCollector {
        id: errors
    }
    onExited: code => root.done(code, errors.text.replace(/^vtnc: /gm, "").trim())

    function run(words) {
        // Through bash: a script that can't run still ends with "exited".
        command = ["bash", Quickshell.shellPath("../../bin/vtnc")].concat(words);
        running = true;
    }
}
