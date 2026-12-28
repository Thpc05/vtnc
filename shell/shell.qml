import QtQuick
import Quickshell
import "core"

ShellRoot {
    Description {
        id: description
    }

    Variants {
        model: description.islands

        Island {
            required property var modelData
            island: modelData
        }
    }
}
