import QtQuick
import "common/Keybinds.js" as Keybinds
import "common/Theme.js" as Theme

// The action editor of a "free" keybind: its type and what the type needs.
Column {
    id: root

    required property string type // "app", "vtnc", "hyprland" or "command"
    required property var action
    required property var openable // names of the groups that commands open
    signal typeChosen(string type)
    signal changed(var changes) // to save now; may be a function of the current action
    signal typed(string key, var value) // to save on Enter or on leaving
    signal dropped
    signal committed

    spacing: Theme.gap

    function pickApp(app) {
        const chosen = { type: "app", id: app.id, name: app.name, command: [...app.command], directory: app.workingDirectory };
        // A terminal app needs one: the same default as the launcher. A function:
        // a terminal still being typed is saved before this.
        changed(current => Object.assign(chosen, { terminal: app.runInTerminal ? current.terminal || "kitty" : "" }));
    }

    Option {
        width: parent.width
        option: ({
            name: "Type", type: "choice", default: "app", choices: [
                { value: "app", name: "Open an app" },
                { value: "vtnc", name: "vtnc command" },
                { value: "hyprland", name: "Hyprland action" },
                { value: "command", name: "Custom command" }
            ]
        })
        stored: root.type
        onEdited: value => root.typeChosen(value)
    }

    Loader {
        width: parent.width
        sourceComponent: root.type === "app" ? appAction : root.type === "vtnc" ? vtncAction
            : root.type === "hyprland" ? hyprlandAction : root.type === "command" ? commandAction : null
    }

    Component {
        id: appAction

        Column {
            spacing: 10

            Text {
                width: parent.width
                text: Keybinds.run(root.action) && root.action.type === "app" ? Keybinds.describe(root.action) : "Choose an app."
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.text
                font.pixelSize: Theme.textSize
            }

            AppPicker {
                width: parent.width
                current: root.action.type === "app" ? root.action.id ?? "" : ""
                onPicked: entry => root.pickApp(entry)
            }

            Option {
                width: parent.width
                visible: root.action.type === "app" && !!root.action.terminal
                option: ({ name: "Terminal", type: "text", default: "", help: "This app runs in a terminal. Enter saves." })
                stored: root.action.terminal
                onEdited: value => root.typed("terminal", value)
                onDropped: root.dropped()
                onCommitted: root.committed()
            }
        }
    }

    Component {
        id: vtncAction

        Column {
            spacing: Theme.gap

            Option {
                width: parent.width
                option: ({
                    name: "What to do", type: "choice", default: "toggle", choices: [
                        { value: "toggle", name: "Open or close" },
                        { value: "open", name: "Open" },
                        { value: "close", name: "Close" }
                    ]
                })
                stored: root.action.verb
                onEdited: value => root.changed({ type: "vtnc", verb: value })
            }

            Option {
                width: parent.width
                option: ({
                    name: "Which one", type: "choice", default: "",
                    choices: [{ value: "", name: "Choose…" }, { value: "settings", name: "Settings" }]
                        .concat(root.openable.map(name => ({ value: name, name: "Group " + name })))
                })
                stored: root.action.group
                onEdited: value => root.changed({ type: "vtnc", verb: root.action.verb ?? "toggle", group: value })
            }
        }
    }

    Component {
        id: hyprlandAction

        Column {
            id: chooser

            readonly property var found: root.action.type === "hyprland" ? Keybinds.dispatch(root.action.dispatch) : null
            readonly property string takes: found?.takes ?? ""

            // 1 to 10, and whatever other number the file has.
            function values(kind) {
                const named = value => ({ value: value, name: value.charAt(0).toUpperCase() + value.slice(1) });
                const list = [{ value: "", name: "Choose…" }];
                if (kind === "direction")
                    return list.concat(Keybinds.DIRECTIONS.map(named));
                const numbers = Array.from({ length: 10 }, (unused, i) => i + 1);
                const other = root.action.value;
                if (Keybinds.takes(kind, other) && typeof other === "number" && other > 10)
                    numbers.push(other);
                return list.concat([named("next"), named("previous")], numbers.map(n => ({ value: n, name: "Workspace " + n })));
            }

            spacing: Theme.gap

            Option {
                width: parent.width
                option: ({
                    name: "What to do", type: "choice", default: "", help: chooser.found?.help ?? "",
                    choices: [{ value: "", name: "Choose…" }]
                        .concat(Keybinds.DISPATCHES.map(one => ({ value: one.id, name: one.name })))
                })
                stored: root.action.type === "hyprland" ? root.action.dispatch : undefined
                // The value stays if the new action takes the same kind.
                onEdited: value => root.changed(current => ({
                    type: "hyprland", dispatch: value,
                    value: Keybinds.dispatch(value)?.takes === chooser.takes && chooser.takes !== "" ? current.value : undefined
                }))
            }

            // Kept apart: a new list of choices needs a new control.
            Loader {
                width: parent.width
                visible: active
                active: chooser.takes !== ""
                sourceComponent: Option {
                    option: ({
                        name: chooser.takes === "direction" ? "Direction" : "Workspace", type: "choice", default: "",
                        help: chooser.takes === "workspace" ? "Next and previous are among the workspaces that already exist." : "",
                        choices: chooser.values(chooser.takes)
                    })
                    stored: root.action.value
                    onEdited: value => root.changed({ type: "hyprland", value: value })
                }
            }
        }
    }

    Component {
        id: commandAction

        Option {
            option: ({ name: "Command", type: "text", default: "", help: "Runs as in a terminal. Enter saves." })
            // An app's command, a list, stays until the new one is typed.
            stored: root.action.type === "command" && typeof root.action.command === "string" ? root.action.command : undefined
            onEdited: value => root.typed("command", value)
            onDropped: root.dropped()
            onCommitted: root.committed()
        }
    }
}
