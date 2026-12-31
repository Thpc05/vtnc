# Writing a base

The base is the program that draws the desktop. vtnc's own is `vtnc`; you can
write another and switch to it, keeping vtnc's keybinds, settings window and
command line.

A base is a [Quickshell](https://quickshell.org) config: a folder
`~/.config/vtnc/bases/<name>/` with a `shell.qml`. The name is lowercase letters
and digits, starting with a letter, and can't be `vtnc`. (With `XDG_CONFIG_HOME`
set, the folder is in there instead of `~/.config`.)

```sh
vtnc get base            # the installed ones, and which is in use
vtnc set base mybase     # switch now, and on every start
vtnc reset base          # back to vtnc's
```

**A base runs with your permissions, like any program.** Read one you got from
someone else before switching to it.

## What it has to answer

An `IpcHandler` with the target `vtnc` and three functions, each taking the name
of a group and returning a string:

```qml
function open(group: string): string
function close(group: string): string
function toggle(group: string): string
```

Return `"ok"`, or the error to show. `vtnc open`, `close` and `toggle` call them
on whichever base is open, so your keybinds keep working. What a "group" is, is up
to the base. vtnc's launcher keybind runs `vtnc toggle launcher`: a base without
one just returns an error. `settings` never reaches the base.

## The test when it opens

A base from outside has to

1. load, within 10 seconds;
2. have the three functions, within 5 more seconds (none is called);
3. still be running 2 seconds after that.

If it fails on `vtnc set base`, the previous base comes back, your choice doesn't
change, and the command shows why. If the chosen base fails on `vtnc start`,
vtnc's opens instead, with a notice on the screen; the choice is kept.

The test can't tell that a base freezes later, covers the screen or draws the
wrong thing: see [the way back](#the-way-back).

## The smallest base

A bar with a clock, which `vtnc open clock` makes taller. Save it as
`~/.config/vtnc/bases/mini/shell.qml` and run `vtnc set base mini`.

```qml
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    property bool tall: false

    function show(group: string, on: bool): string {
        if (group !== "clock")
            return "there is no group \"" + group + "\"";
        root.tall = on;
        return "ok";
    }

    // One bar on each monitor.
    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData
            anchors {
                top: true
                left: true
                right: true
            }
            implicitHeight: root.tall ? 60 : 30
            color: "#1e1e2e"

            Text {
                anchors.centerIn: parent
                color: "white"
                text: Qt.formatDateTime(clock.date, "HH:mm")
            }
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    IpcHandler {
        target: "vtnc"

        function open(group: string): string {
            return root.show(group, true);
        }

        function close(group: string): string {
            return root.show(group, false);
        }

        function toggle(group: string): string {
            return root.show(group, !root.tall);
        }
    }
}
```

## What vtnc takes care of

- Closing: `vtnc stop` and a change of base close the base and everything it
  started, also what detached from it. This uses systemd; without it, detached
  programs stay open.
- One base at a time: the old one closes before the new one opens.
- The keybinds, the settings window and the command line are separate programs,
  and stay.

The options in `vtnc get` and in the settings window (islands, groups and
widgets) are those of vtnc's base. A base has no options there yet.

## Opening applications

An application you open **for the user** must stay open when the base closes.
Start it through `open-app`, whose path vtnc gives a base from outside in
`VTNC_OPEN_APP`:

```qml
Quickshell.execDetached([Quickshell.env("VTNC_OPEN_APP"), "firefox"])
```

Use it too to run `vtnc stop` from the base, or the command closes along with it.
`vtnc set base` takes care of that by itself.

## Starting from a copy of vtnc's

Quickshell doesn't import from outside a config's folder, so a base can't use
vtnc's code: copy it. From the repository folder:

```sh
mkdir -p ~/.config/vtnc/bases
cp -rL shell/vtnc ~/.config/vtnc/bases/mine
vtnc set base mine
```

`-L` is needed: `common` in there is a link. The copy reads the same
`vtnc.json` and your widgets, so the settings window still changes what it shows,
though it says that another base is in use. Widget names keep starting with
`vtnc.`. The copy doesn't get vtnc's updates, and `vtnc preview` still draws with
vtnc's base.

## The way back

`vtnc reset base` returns to vtnc's, also when the base in use is frozen. The
keybinds are Hyprland's, not the base's, so yours still open a terminal. If you
can't see it, go to a console (such as `Ctrl+Alt+F3`), log in, run
`vtnc reset base` and restart the computer: from outside the session the command
only saves the choice. The choice is the name in `~/.config/vtnc/base`, which
you can also edit or delete.
