import QtQuick
import Quickshell
import "core"

ShellRoot {
    Description {
        id: description
    }

    Manager {
        id: groupManager
        config: description.config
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
