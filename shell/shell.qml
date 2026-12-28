import QtQuick
import Quickshell
import "core"

ShellRoot {
    Description {
        id: description
    }

    Manager {
        id: groupManager
        islands: description.islands
        groups: description.groups
    }

    Variants {
        model: description.islands

        Island {
            required property var modelData
            island: modelData
            manager: groupManager
        }
    }
}
