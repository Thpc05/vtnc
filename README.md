# vtnc

A desktop shell for [Hyprland](https://hypr.land), made with
[Quickshell](https://quickshell.org), 100% local.

The idea is to build your own desktop with **islands** and **widgets**:

- **Island**: an area of the screen that changes size and content.
- **Group**: the set of widgets an island shows.
- **Widget**: a visual piece, such as a clock, launcher or workspaces.

> In development. There is no usable release yet.

To change a widget, write your own or restyle the settings window, see
[docs/widgets.md](docs/widgets.md). Your widgets go in
`~/.config/vtnc/widgets/`, and `vtnc preview <widget>` draws one into a PNG, such
as `vtnc preview vtnc.clock`. The name of a widget says what it needs:
`vtnc.launcher.mini` needs `vtnc.launcher`, which needs the base, `vtnc`.

## Changing the base

The base is what draws the desktop. You can write another one, in
`~/.config/vtnc/bases/<name>/`, and switch to it:

```sh
vtnc get base               # the installed ones, and which is in use
vtnc set base mybase        # switch now, and on every start
vtnc reset base             # back to vtnc's
```

The keybinds, the settings window, the command line and your applications stay.
A base that doesn't open gives the previous one back, or vtnc's on `vtnc start`.
It runs with your permissions, like any program: read one you got from someone
else first. See [docs/bases.md](docs/bases.md).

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
Errors go to stderr, and the command exits with 1 (2 for wrong usage). `set` and
`reset` write the whole file again, so an alignment made by hand is lost.

The settings window changes `vtnc.json` with these same commands. Its "Undo all"
uses `vtnc set --restore <item> <option> <value>`, which puts back a value the
file had even if it is beyond what can be typed, such as a corner radius of 500
written by hand.

## Keybinds from the command line

The same verbs see and change keybinds, written `keybind/<name>`:

```sh
vtnc get keybind                                  # all of them
vtnc get keybind/SUPER+T                          # the options of one
vtnc add keybind/SUPER+T app kitty                # create
vtnc set keybind/SUPER+T key SUPER+Return
vtnc set keybind/SUPER+Return action "vtnc toggle launcher"
vtnc add keybind/SUPER+N command 'notify-send "hello  there"'
vtnc set keybind/launcher key SUPER+space
vtnc reset keybind/launcher key                   # back to the default key
vtnc remove keybind/SUPER+Return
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
A key already used by another vtnc keybind is skipped, and `remove` keeps the ones
you changed.

**Moving your `hyprland.lua` keybinds to vtnc:** add the sets that match them. A
vtnc keybind takes the place of yours on the same key, so `hyprland.lua` needs no
change, and removing the set brings yours back.

## How commands are answered

So that commands stay light, a small process without a window answers them. vtnc
opens it when needed, and opens it again if it crashes or hangs. It stays open
after `vtnc start` until `vtnc stop`; opened by a command with the shell closed,
it closes by itself after a minute unused.

## Installing on Hyprland

Requires Hyprland with a Lua configuration (tested on 0.57.2) and Quickshell. The
commands run from the repository folder. Get it with `git clone`: a zip download
doesn't keep the links inside `shell/`.

1. Copy the templates. The `-n` protects your file in `custom/`:

   ```sh
   mkdir -p ~/.config/hypr/vtnc/custom ~/.local/bin
   cp hypr/*.lua ~/.config/hypr/vtnc/
   cp -n hypr/custom/hyprland.lua ~/.config/hypr/vtnc/custom/
   ```

2. Link the CLI:

   ```sh
   ln -s "$PWD/bin/vtnc" ~/.local/bin/vtnc
   ```

3. At the end of `~/.config/hypr/hyprland.lua`, add:

   ```lua
   require("vtnc.hyprland")
   ```

From then on, tapping `Super` (the left key) opens and closes the launcher, and
`Super + comma` the settings window, in place of whatever was on those keybinds.
The shell now starts along with Hyprland; in the current session, start it with
`vtnc start`. If the terminal can't find the command, add `~/.local/bin` to your
`PATH`.

The settings window is a program of its own: it opens even with the shell closed,
and `vtnc stop` closes both, saving what was still waiting.

`vtnc stop` also closes the programs the shell and its widgets started, but not
the applications you opened with the launcher. It relies on your systemd user
session; without it, vtnc still works and warns that some programs may stay open.

Keybinds are in the settings window (`vtnc open settings`), under Keybinds, and
in [the command line](#keybinds-from-the-command-line). The
ones you add can be changed freely; of the launcher one only the key; the
settings one is fixed. Those of your Hyprland config show there too, where you
can describe them. The window makes its changes with the commands above, and a
new keybind is saved only once it has a key and an action. The commands generate
`~/.config/hypr/vtnc/keybinds.lua`: after copying the templates again, open the
page and use "Apply now" to get yours back.
What you write in `~/.config/hypr/vtnc/custom/` wins over everything.

### How to undo

Remove the `require` from `hyprland.lua` and run `hyprctl reload`: the previous
keybinds come back. Then, if you like, close the shell with `vtnc stop` and delete
the `~/.local/bin/vtnc` link and vtnc's files in `~/.config/hypr/vtnc/`, keeping
the `custom/` folder.
