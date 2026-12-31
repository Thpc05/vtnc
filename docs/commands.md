# Commands

Everything the `vtnc` command does. `vtnc help` shows the short version.

A command is `vtnc <verb> [name]`. Errors go to stderr, and the command exits
with 1 (2 for wrong usage).

## Starting and stopping

```sh
vtnc start     # open the shell
vtnc stop      # close it
```

The shell starts along with Hyprland once it is installed (see the
[README](../README.md#install)).

The settings window is a program of its own: it opens even with the shell closed,
and `vtnc stop` closes both, saving what was still waiting.

`vtnc stop` also closes the programs the shell and its widgets started, but not
the applications you opened with the launcher. It relies on your systemd user
session; without it, vtnc still works and warns that some programs may stay open.

## Opening groups and the settings window

`open`, `close` and `toggle` take a group of the shell, which has to be running,
or `settings`, the settings window, which doesn't need it:

```sh
vtnc start
vtnc open date
vtnc close date
vtnc toggle launcher
vtnc open settings
vtnc close settings
```

## Version

```sh
vtnc version
```

It shows the installed number and, in a copy made with `git clone`, the commit,
such as `vtnc 0.6p1 (f48038c)`. Without git, only the number. It doesn't need
the shell or Quickshell.

## Preview

```sh
vtnc preview vtnc.clock
vtnc preview settings
```

`preview` draws a widget or the settings window into a PNG, without showing it,
and prints where it saved it. The options and what a picture doesn't tell are in
[Writing widgets](widgets.md#preview).

## Changing the base

The base is what draws the desktop. You can write another one, in
`~/.config/vtnc/bases/<name>/`, and switch to it (`mybase` here is one you put
there):

```sh
vtnc get base               # the installed ones, and which is in use
vtnc set base mybase        # switch now, and on every start
vtnc reset base             # back to vtnc's
```

The keybinds, the settings window, the command line and your applications stay.
A base that doesn't open gives the previous one back, or vtnc's on `vtnc start`.
It runs with your permissions, like any program: read one you got from someone
else first. See [Writing a base](bases.md).

## Changing options

Options are in the settings window (`vtnc open settings`) and in
`~/.config/vtnc/vtnc.json`. The command line shows and changes the same ones as the
window, with the same rules, with the shell open or closed:

```sh
vtnc get                                 # the items
vtnc get island/bar                      # the options of one, with their values
vtnc get island/bar radius               # only the value
vtnc set island/bar radius 12            # island/bar radius: 20 -> 12
vtnc set group/clock/vtnc.clock format HH:mm:ss
vtnc reset island/bar radius             # back to the default
```

An item is written `island/<name>`, `group/<name>` or `group/<name>/<widget>`, the
widget by its position, from 0, or by its name if the group has only one of it.
`set` and `reset` write the whole file again, so an alignment made by hand is
lost.

The settings window changes `vtnc.json` with these same commands. Its "Undo all"
uses `vtnc set --restore <item> <option> <value>`, which puts back a value the
file had even if it is beyond what can be typed, such as a corner radius of 500
written by hand.

## Keybinds from the command line

The same verbs see and change keybinds, written `keybind/<name>`:

```sh
vtnc get keybind                                  # all of them
vtnc add keybind/SUPER+T app kitty                # create
vtnc get keybind/SUPER+T                          # the options of one
vtnc set keybind/SUPER+T key SUPER+Return
vtnc set keybind/SUPER+Return action "vtnc toggle launcher"
vtnc add keybind/SUPER+N command 'notify-send "hello  there"'
vtnc set keybind/launcher key SUPER+space
vtnc reset keybind/launcher key                   # back to the default key
vtnc remove keybind/SUPER+Return
cp ~/.config/vtnc/keybinds.json saved.json        # keep a copy
vtnc set --restore keybind "$(cat saved.json)"    # put back a saved keybinds.json
```

The name is `launcher`, `settings` or the key; if two of yours use the same key,
or the key is only a number, use the position that `vtnc get keybind` shows, from
0. A key that one of yours shares with a keybind of your Hyprland config names
yours; name the other by its position. The order of the
modifiers and upper or lower case don't matter, and a tap on a modifier is
written alone, such as `SUPER_L`. The options are `key`, `action`,
`description`, `repeat` and `locked`, and what each keybind lets you change is
the same as in the settings window. An app that runs in a terminal also has
`terminal`, the terminal it opens in (`kitty` by default).

`set --restore keybind` takes the whole content of a `keybinds.json` as one
argument, checks it and writes it as it is. Linux limits an argument to 128 KB.
A file in the old format (without `"version": 2`) is refused and left as it is.

An action is `app <name>` (the name of the `.desktop` file, or the name the
launcher shows), `vtnc open|close|toggle <group>`, `hyprland <action> [value]` or
`command <command>`. The command is one argument, so quote it: it is kept exactly
as typed.

A change works right away in Hyprland. Without Hyprland running, it is saved and
works when it opens. If it is saved but Hyprland doesn't get it (its
`keybinds.lua` can't be written, or it doesn't reread it), the command says so and
exits with 1. A key already in use is taken, with a warning; the key of the
settings keybind is refused. For a keybind of your Hyprland config, resetting the
description goes back to the one Hyprland has.

### Keybinds in the settings window

Keybinds are also in the settings window (`vtnc open settings`), under Keybinds.
The ones you add can be changed freely; of the launcher one only the key; the
settings one is fixed. Those of your Hyprland config show there too, where you
can describe them. The window makes its changes with the commands above, and a
new keybind is saved only once it has a key and an action.

The commands generate `~/.config/hypr/vtnc/keybinds.lua` from
`~/.config/vtnc/keybinds.json`: after copying the templates again, open the page
and use "Apply now" to get yours back, or run
`vtnc reset keybind/settings key`, which changes nothing and applies the list.
What you write in `~/.config/hypr/vtnc/custom/` wins over everything.

### Actions of Hyprland

```sh
vtnc add keybind/SUPER+F hyprland fullscreen
vtnc add keybind/SUPER+3 hyprland workspace 3
```

| Action | |
|---|---|
| `close`, `float`, `fullscreen`, `maximize`, `pin`, `center` | the focused window |
| `pseudo`, `split` | in the dwindle layout; `split` only with `preserve_split` on |
| `focus`, `move`, `swap` + `left`, `right`, `up` or `down` | move the focus, the window, or swap it |
| `workspace`, `move-to-workspace` + a number, `next` or `previous` | go to a workspace, or take the window there; `next` and `previous` are among the workspaces that already exist |
| `scratchpad`, `move-to-scratchpad` | the hidden workspace |

For anything else, use `command` or your `custom` folder.

### Ready-made sets

Sets of common keybinds, added only if you ask, in the settings window
(Keybinds, then Ready-made) or here:

```sh
vtnc get ready-keybinds                    # the sets, and whether they are added
vtnc get ready-keybinds/workspaces         # its keys, and which are in use
vtnc add ready-keybinds/workspaces
vtnc remove ready-keybinds/workspaces
```

The sets are `windows`, `focus`, `move-windows`, `workspaces`, `scratchpad`,
`volume-and-brightness` (needs `wpctl` and `brightnessctl`) and `media` (needs
`playerctl`). Their keybinds are ordinary ones: change or remove each as you like.
A key already used by another vtnc keybind is skipped. `remove` keeps the ones you
changed, but takes any that is the same as in the set, even one you made by hand.

**Moving your `hyprland.lua` keybinds to vtnc:** add the sets that match them. A
vtnc keybind takes the place of yours on the same key, so `hyprland.lua` needs no
change, and removing the set brings yours back.

## How commands are answered

`get`, `set`, `reset`, `add` and `remove` don't need the shell running. So that
commands stay light, a small process without a window answers them. vtnc opens it
when needed, and opens it again if it crashes or hangs. It stays open after
`vtnc start` until `vtnc stop`; opened by a command with the shell closed, it
closes by itself after a minute unused.
