# Writing widgets

For whoever, person or agent, changes how vtnc looks or adds to it.

vtnc is a shell for Hyprland made with [Quickshell](https://quickshell.org)
(tested with 0.3.2 and Qt 6.12). An **island** is an area of the screen, a
**group** is the list of widgets an island shows, and a **widget** is a QML file.

## Start in three steps

From the repository folder:

1. Copy the example to your widgets folder:

   ```sh
   mkdir -p ~/.config/vtnc/widgets
   cp -r docs/example-widget ~/.config/vtnc/widgets/vtnc.greeting
   ```

2. See it, without touching the running shell:

   ```sh
   vtnc preview vtnc.greeting
   ```

   The command prints where it saved the PNG. Edit, preview again, repeat.

3. Put it on screen: add `{ "type": "vtnc.greeting" }` to the `widgets` list of a group
   in `~/.config/vtnc/vtnc.json`.

## Names

The name of a widget says what it needs: without its last part, a name is the
widget's parent.

| Name | Needs |
|---|---|
| `vtnc.weather` | only the base, `vtnc` |
| `vtnc.launcher2` | only the base: another launcher, apart from `vtnc.launcher` |
| `vtnc.launcher.mini` | `vtnc.launcher`, to use its code or to fall back to it |
| `vtnc.launcher.mini.dark` | `vtnc.launcher.mini` and `vtnc.launcher` |

- Two or more parts of lowercase letters and digits, separated by dots. The first
  is the base, `vtnc`; widgets of another base don't load.
- The name is the folder, the `type` in `vtnc.json` and what `vtnc preview` takes.
- Every parent must be installed, yours or vtnc's; otherwise the widget doesn't
  load.
- If a widget has an error, isn't installed or lacks a parent, the shell shows
  the nearest parent that works, with the same options, and says why in the log:
  `quickshell log -p <repository>/shell/vtnc`. With no parent, it shows nothing.
- vtnc's names are taken: yours with one of them is ignored.

## Where widgets live

| Folder | What it is |
|---|---|
| `shell/vtnc/widgets/<name>/Widget.qml` | vtnc's widgets |
| `$XDG_CONFIG_HOME/vtnc/widgets/<name>/Widget.qml` | yours (`XDG_CONFIG_HOME` is usually `~/.config`) |

- `options.json`, next to `Widget.qml`, is optional.
- Other files can sit next to it: `.js` files (`import "util.js" as Util`),
  images and other QML files. In **your** folder those work by type name
  (`Part {}` for `Part.qml`), also from subfolders (`import "parts"`). In
  `shell/vtnc/widgets/` they don't: the shell doesn't register the types of those
  folders, so load them by file name (`Loader { source: "Part.qml" }`), as the
  launcher does. A copy of one of vtnc's widgets works in your folder either way.
- vtnc never creates this folder.

## Changing one of vtnc's widgets

Copy its folder under a new name and edit the copy:

```sh
mkdir -p ~/.config/vtnc/widgets
cp -r shell/vtnc/widgets/vtnc.clock ~/.config/vtnc/widgets/vtnc.clock2
```

Then write `vtnc.clock2` as the `type`, in `vtnc.json`, of the groups that should
show it. The other groups keep `vtnc.clock`.

## Using a parent's code

A widget that declares `property var folderOf` can ask where a parent is:
`folderOf("vtnc.launcher")` gives the folder of `vtnc.launcher` as a URL, without
a slash at the end. It answers `""` for a widget that isn't a parent.

One file of the parent, such as the search of the launcher, with your own looks:

```qml
Loader {
    id: search
    source: root.folderOf("vtnc.launcher") + "/AppSearch.qml"
}
```

The whole parent, inside your widget. Hand it what it declares of what the group
handed you; if it declares `folderOf`, hand yours on too, so it can reach its own
parents (handing a property it doesn't declare only logs a warning). What it
asks of the group (`closeRequested`, `wantsKeyboard`, `wantsShow`) is yours to
pass on. A `vtnc.launcher.framed`, the launcher with a border:

```qml
import QtQuick

Rectangle {
    id: root

    required property var options
    required property color foreground
    required property var theme
    property var folderOf

    readonly property bool wantsKeyboard: true
    signal closeRequested

    implicitWidth: inner.width + 2 * theme.padding
    implicitHeight: inner.height + 2 * theme.padding
    color: "transparent"
    border.color: foreground
    radius: theme.cornerRadius

    Loader {
        id: inner
        anchors.centerIn: parent
        Component.onCompleted: setSource(root.folderOf("vtnc.launcher") + "/Widget.qml", {
            options: root.options,
            foreground: Qt.binding(() => root.foreground),
            theme: root.theme
        })
    }

    Connections {
        target: inner.item
        function onCloseRequested() {
            root.closeRequested();
        }
    }
}
```

The shell only shows the parent in your place when your `Widget.qml` itself
doesn't load: an error in what it loads later only shows in the log.

Depend on a parent to follow its changes. A change in it can also break your
widget: for something that stays as it is, copy the folder under a name that only
needs the base.

## Widgets made before the names

A widget used to be `<type>/<Type>.qml`, and one of yours with the name of one of
vtnc's took its place. vtnc converts its own names in `vtnc.json`, not your
widgets. Rename the folder and the file, and write the new name in `vtnc.json`:

```sh
cd ~/.config/vtnc/widgets
mv greeting vtnc.greeting
mv vtnc.greeting/Greeting.qml vtnc.greeting/Widget.qml
```

One that replaced vtnc's needs a name of its own, such as `vtnc.clock2`. Its
`type` in `vtnc.json` was converted to `vtnc.clock`: change it where you want
yours.

## The contract with the group

The root of the file must be an `Item` (a `Text`, a `Row` and so on are fine).
Declare what you want to use; everything not declared is left out.

| Member | Who sets it | Meaning |
|---|---|---|
| `required property var options` | group | This widget's object in `vtnc.json`, `type` included. Only what was written there: apply your own defaults and check the types. |
| `required property color foreground` | group | The island's color for text and icons. Follows changes. |
| `property var theme` | group | Optional. See [Theme](#theme). Read only. |
| `property var folderOf` | group | Optional. A function: the folder of one of this widget's parents. See [Using a parent's code](#using-a-parents-code). |
| `property int slideDuration` | group | Optional. Time, in ms, to animate things that move inside the widget; 0 means don't animate. |
| `readonly property bool wantsShow` | widget | Optional; without it the widget always shows. While `false`, the group gives it no space. |
| `readonly property bool wantsKeyboard` | widget | Optional. The group asks for the keyboard while it is the current one: the group opened by a command, or the default group when nothing is open. See the warning below. |
| `signal closeRequested` | widget | Optional. Asks to close the group. Ignored for the island's default group. |
| `implicitWidth`, `implicitHeight` | widget | The size. The island morphs to fit the group. Without a size the widget takes no space. |
| `visible`, `enabled` | both | See below. |

- **Visibility.** A widget with `wantsShow` should also set `visible: wantsShow`:
  in an `autoOpen` group widgets keep their space, and only your `visible` hides
  the drawing. A group with `"autoOpen": true` opens by itself while one of its
  widgets has `wantsShow` true.
- **Enabled.** The group disables itself, and so its widgets, when it isn't the
  one in use. A group out of sight is only transparent: its widgets are alive and
  their timers run.
- **Life.** Widgets of the island's default group and of `autoOpen` groups live as
  long as the shell; those of other groups are created when the group opens and
  destroyed after it closes. Any change to the group's `widgets` list recreates
  all of its widgets.
- **Never ask for the keyboard in an island's default group.** The default group
  is the one in use while nothing else is open, so a widget with
  `wantsKeyboard` there takes the keyboard as soon as the shell starts, and
  `closeRequested` doesn't give it back. Put it in a group opened by a command.
- **Keyboard.** Call `forceActiveFocus()` on your input when it is created and
  again in `onEnabledChanged` when `enabled` is true, or it loses the focus when
  the group comes back. See `vtnc.launcher/Widget.qml`.
- **Size.** One line of text is as tall as `theme.fontSize` text. Widgets are
  centered vertically in the group.

`shell/vtnc/core/Group.qml` is the whole of the group's side.

## Programs a widget starts

`vtnc stop` closes everything the shell started, also what detached from it
(`Quickshell.execDetached`, `setsid`): your helpers need no cleanup of their own.
What a widget asks another service to start, such as Hyprland or D-Bus, isn't
reached. This uses systemd; without it, detached programs stay open.

An application you open **for the user** must stay. Start it through `open-app`,
which the launcher uses too:

```qml
Quickshell.execDetached([Quickshell.shellPath("common/open-app"), "firefox"])
```

Open the settings window from a widget this way too, or a `vtnc start` after a
crash of the shell closes it without saving what was pending:

```qml
Quickshell.execDetached([Quickshell.shellPath("common/open-app"),
    Quickshell.env("HOME") + "/.local/bin/vtnc", "open", "settings"])
```

The same goes for stopping or restarting vtnc from a widget: use `execDetached`
with `open-app`. A `Process` closes with the shell before the command ends, and
without `open-app` `vtnc stop` closes the command too. To restart (to only stop,
leave the `start` out):

```qml
Quickshell.execDetached([Quickshell.shellPath("common/open-app"), "sh", "-c",
    "\"$HOME/.local/bin/vtnc\" stop && \"$HOME/.local/bin/vtnc\" start"])
```

A copy of the launcher made before `open-app` still opens applications directly,
so `vtnc stop` closes them: take its `open` function from the current
`AppSearch.qml`.

## Seeing and changing options from a widget

A widget uses the same commands as the user: `vtnc get`, `set` and `reset`. Run
them with a `Process`, with the command as a list (no shell, so no quoting), read
the answer from stdout and check the exit code: 0 done, 1 refused (stderr says
why), 2 wrong usage.

This one shows the corners of the bar, and the wheel changes them:

```qml
import QtQuick
import Quickshell
import Quickshell.Io

// Turn the wheel over the number to change the corners of the bar.
Text {
    id: root

    required property var options
    required property color foreground

    readonly property string vtnc: Quickshell.env("HOME") + "/.local/bin/vtnc"
    property int corners: 0 // wanted, and shown
    property int saved: 0 // the last one sent
    property bool ready: false // whether "corners" was read

    text: corners
    color: foreground

    // One command at a time, at most one every 150 ms. What changes meanwhile is
    // sent afterwards, so the last value is never lost.
    function save() {
        if (!ready || change.running || pause.running || corners === saved)
            return;
        saved = corners;
        change.exec([vtnc, "set", "island/bar", "radius", String(saved)]);
        pause.start();
    }

    // "get" answers only the value.
    Process {
        id: read
        command: [root.vtnc, "get", "island/bar", "radius"]
        running: true
        stdout: StdioCollector {
            id: answer
        }
        onExited: code => {
            if (code !== 0)
                return;
            root.corners = root.saved = Number(answer.text);
            root.ready = true;
        }
    }

    // The exit code is 0 if it was saved; if not, stderr says why.
    Process {
        id: change
        stderr: StdioCollector {
            id: problem
        }
        onExited: code => {
            if (code === 0) {
                root.save();
                return;
            }
            // Refused: read the value again, so the number shown is the real one.
            console.warn(problem.text.trim());
            root.ready = false;
            read.running = true;
        }
    }

    Timer {
        id: pause
        interval: 150
        onTriggered: root.save()
    }

    MouseArea {
        anchors.fill: parent
        onWheel: wheel => {
            if (!root.ready)
                return;
            root.corners = Math.max(0, root.corners + (wheel.angleDelta.y > 0 ? 1 : -1));
            root.save();
        }
    }
}
```

While something is dragged or scrolled, send at most one command every 150 ms, as
above: each one starts a program.

Keybinds answer to the same commands, written `keybind/<name>`, plus `add` and
`remove` (see [the README](../README.md#keybinds-from-the-command-line)). Create
or change one only when the user asks for it on your widget. For them, exit code 1
also means saved but not applied to Hyprland: stderr says which.

## `options.json`

It tells what can be configured. The settings window builds the page from it, and
`vtnc get`, `set` and `reset` take the same options; values go into the widget's
object in `vtnc.json`.

```sh
vtnc set group/clock/vtnc.greeting message "Good morning"
```

```json
{
  "options": [
    {"key": "message", "name": "Message", "help": "What it says.", "type": "text", "default": "Hello", "section": "Display"}
  ]
}
```

| Field | |
|---|---|
| `key` | Required. Letters and digits; dots make nested objects (`colors.text` is `options.colors.text`). No part of it may be `type`, at any level (`source.type` neither): in `vtnc.json`, `type` names a widget. |
| `name` | Required. The label. |
| `type` | Required. One of those below. |
| `default` | Required, and valid for the type. Shown while `vtnc.json` doesn't have the key; `vtnc get` also shows it for an invalid value, while the window shows that value and says so. |
| `help` | A line under the control, and in `vtnc get`. |
| `section` | Title of the card it goes in (default "Options"). |

| `type` | Value in `vtnc.json` | Extra fields |
|---|---|---|
| `boolean` | `true` or `false` | |
| `number` | a number | `min`, `max`: what the widget accepts; with both, a slider, otherwise − and + buttons. `step` (default 1). `integer: true`. `typeMin`, `typeMax`: what the window lets the user enter. |
| `text` | a string | `optional: true` allows clearing the field. |
| `color` | `"#rgb"`, `"#rrggbb"`, `"#aarrggbb"`, a color name, or empty (use your default) | |
| `command` | a string, or a list of strings (program and arguments) | |
| `choice` | one of the values | `choices: [{"value": "a", "name": "Label A"}, ...]`, required. |
| `monitor` | a screen name, or `""` for the focused one | |

An entry that breaks these rules is left out of the page; a file that isn't valid
JSON leaves the widget without options and logs a warning.

The window shows the options of your widget as long as your QML compiles, and
those of the parent that stands in if it doesn't. An
error that only happens when the widget is created (a `required property` the
group doesn't set, a root that isn't an `Item`) is not seen by the window, which
runs apart from the shell: the page shows your options although the shell uses
the parent. `vtnc preview <widget>` catches these errors. The defaults in
`options.json` only feed the window: the widget needs the same ones in its code.

## Theme

`shell/common/Theme.js` has the colors, font sizes, corners and spaces of the
widgets and of the settings window. Widgets that declare `property var theme` get
its `widget` part:

| Name | Default | Use |
|---|---|---|
| `theme.fontSize` | 15 | Text. |
| `theme.cornerRadius` | 12 | Fields and list rows. |
| `theme.cornerRadiusSmall` | 6 | Highlights and small boxes. |
| `theme.spacing` | 8 | Between the parts of a widget. |
| `theme.iconSpacing` | 6 | Between an icon and its text. |
| `theme.padding` | 12 | Inside fields and rows. |
| `theme.warningColor` | `#e03131` | Something is running out. |
| `theme.urgentColor` | `#ff9e64` | Something wants attention. |

Text and icons use `foreground`, not the theme. The island's colors, corners and
padding are in `vtnc.json`. There is no user theme yet: editing `Theme.js`
changes the project for everything.

## Preview

```sh
vtnc preview <widget>   [file.png] [--options '{"showPercent":true}']
vtnc preview settings   [file.png] [--page island/bar/appearance] [--size 480x620]
```

It draws with no screen, with or without the shell running, from a copy of your
files. A widget is drawn on an island with the colors of your `vtnc.json` and the
options of its first appearance in a group; `--options` goes on top. Without
`file.png` the picture goes to `$XDG_RUNTIME_DIR/vtnc-preview/<name>.png` (a new
folder in `$TMPDIR` if there is no runtime folder). A link is never written
through. It exits with an error and the QML message if the widget doesn't load; warnings
(such as a binding that fails) are printed too, so read them.

`--page` takes `keybinds`, `keybinds/apps`, `keybinds/ready`, `island/<name>/appearance`,
`group/<name>`, `group/<name>/<position from 0>`; a wrong one lists them all.
`--size` is the size of the settings window.

In a preview `XDG_CONFIG_HOME` is a temporary folder with copies of vtnc's files
(and your fontconfig), so a widget doesn't find other programs' settings there.

What a picture doesn't tell:

- Widgets show what the session gives at that moment (battery, network, sound,
  workspaces). From a terminal outside the session some come out empty.
- No animations, hover, pressed states, text cursor or keyboard navigation; no
  open lists or popups in the settings window.
- App icons (the launcher) need a Wayland session and Qt's GTK theme plugin;
  without them most apps show their initial.
- Screens aren't known: a monitor set in `vtnc.json` shows as "(off)" in the
  settings window.
- A widget with `wantsShow` false is drawn anyway, and the command says so. The
  `vtnc.osd` appears only in its starting state: empty bar.
- The island is drawn at its final size, without morph; content outside its
  rounded corners isn't clipped as on screen.
- The widget runs for real for about two seconds, with your permissions: what it
  does on its own (start a program, write a file) happens.

## When a change shows up

| You changed | |
|---|---|
| `vtnc.json` | Right away. |
| A widget's `.qml` or `.js` | Restart: `vtnc stop && vtnc start`. The running shell keeps the code it loaded. |
| `options.json` | The next time the settings window opens; in `vtnc get`, `set` and `reset`, right away. |
| `shell/settings/` | The next time the settings window opens: close it, if it is open, and open it again. |
| `shell/common/` | Restart: `vtnc stop && vtnc start`, which also closes the settings window. `vtnc get`, `set`, `reset`, `add` and `remove` use it right away. |
| Added or removed a widget folder | Restart to be sure. |

A running program may reload by itself when one of its files is saved, but don't
count on it. The preview always reads the current files.

## Rules

A widget must not:

- control the island (size, position, window): set your own implicit size and let
  the island follow;
- open, close or switch groups: emit `closeRequested`, nothing else;
- write to vtnc's files (`vtnc.json`, `keybinds.json`, the repository,
  `~/.config/hypr/vtnc/`) or run `hyprctl reload`. To change an option,
  [use the commands](#seeing-and-changing-options-from-a-widget).

**A widget is code.** It runs inside the shell with your user's permissions: it
can read and write your files, run programs and use the network. Read a widget
from someone else before copying it into your folder.

## The launcher

`vtnc.launcher/AppSearch.qml` is the search (app list, order, filter, terminal,
opening) and has nothing visual. Its `Widget.qml` is the looks, the keyboard and
the mouse. To redesign it, either copy the folder and change only `Widget.qml`, or
make a `vtnc.launcher.<yours>` that loads the search with `folderOf`. In both,
keep the keys (up, down, Enter, Esc) and a fixed size.

## Changing how the settings window looks

The window isn't a widget: there is no user copy, you edit the project. Colors,
sizes, corners and spaces are in `shell/common/Theme.js`; try that first. See the result
with `vtnc preview settings --page ...`, also in a narrow window
(`--size 480x620`): the pages change when their side of it is below 500 pixels. Files are in `shell/settings/`:

| Drawing (free to restyle) | |
|---|---|
| `SettingsWindow.qml` | Layout: tree, page, warning, footer. Its functions build the tree: leave them. |
| `Tree.qml` | The tree, with its keyboard navigation. |
| `Page.qml`, `Option.qml`, `ValueField.qml`, `ActionButton.qml` | Option pages and controls. |
| `KeybindPage.qml`, `KeybindList.qml`, `KeybindReady.qml`, `KeybindCard.qml`, `LevelTag.qml` | Keybind pages. |
| `KeybindDetail.qml`, `KeybindAction.qml`, `KeyCapture.qml`, `AppPicker.qml` | One keybind. They mix looks with rules (what each level may change, key capture): change the looks only. |

| Logic (don't touch to restyle) | |
|---|---|
| `Editor.qml` | The changes: shows them at once, sends them with `vtnc set` and `reset`, "Undo all". |
| `../common/Store.qml` | Reads `vtnc.json`. For the commands, also writes one option. |
| `../common/Values.js` | What a valid value is. |
| `../common/Schema.qml` | Reads the `options.json` files. |
| `../common/Keybinds.js`, `../common/KeybindFile.qml` | Keybind rules and their files, for the window and the commands. Only the commands write. |
| `KeybindStore.qml` | What the window adds: Hyprland's keybinds, the new keybind not yet saved, the changes (ready-made sets too) sent with `vtnc add`, `set`, `reset` and `remove`, "Undo all". |
| `Command.qml` | Runs one `vtnc` command of the window. |
| `Inhibitor.qml` | Pauses Hyprland's keybinds during capture. |

Keep `objectName: "scene"` in `SettingsWindow.qml` (the preview uses it), the
`Keys` handlers and `activeFocusOnTab`.
