import QtQuick
import Quickshell
import "core"

ShellRoot {
    Description {
        id: description
    }

    SettingsHost {
        id: settingsHost
        path: description.path
    }

    Manager {
        id: groupManager
        config: description.config
        settings: settingsHost
    }

    Variants {
        // By name: an island that stays in the description isn't recreated.
        model: groupManager.islands.map(island => island.name)

        Island {
            required property var modelData
            name: modelData
            manager: groupManager
            widgetsDirectory: description.directory + "/widgets"
        }
    }
}
