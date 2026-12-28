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
        // Por nome: a island que continua na descrição não é recriada.
        model: groupManager.islands.map(island => island.name)

        Island {
            required property var modelData
            name: modelData
            manager: groupManager
        }
    }
}
