import QtQuick
import Quickshell
import Quickshell.Io

// The settings window, a Quickshell config of its own: it doesn't need the base.
// bin/vtnc opens it and asks it to close. An error in the window stops the whole
// config from loading, and the command shows it.
ShellRoot {
    id: root

    // Saves what was still waiting and ends the program. Returns "ok" or what
    // couldn't be saved.
    function quit(): string {
        const failure = window.save();
        // Only next cycle: the answer goes out first, and the window doesn't
        // quit inside its own signal.
        Qt.callLater(Qt.quit);
        return failure === "" ? "ok" : failure;
    }

    SettingsWindow {
        id: window

        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/vtnc/vtnc.json"
        // No command to answer: what wasn't saved goes to the log.
        onClosed: {
            const result = root.quit();
            if (result !== "ok")
                console.warn("vtnc: " + result);
        }
    }

    IpcHandler {
        target: "settings"

        function close(): string {
            return root.quit();
        }
    }
}
