# vtnc

A desktop shell for [Hyprland](https://hypr.land), made with
[Quickshell](https://quickshell.org), 100% local.

The idea is to build your own desktop with **islands** and **widgets**:

- **Island**: an area of the screen that changes size and content.
- **Group**: the set of widgets an island shows.
- **Widget**: a visual piece, such as a clock, launcher or workspaces.

> In development. 0.6p1 is a pre-release: things may still change.

## Requirements

- Hyprland with a Lua configuration (tested on 0.57.2).
- Quickshell (tested on 0.3.2).
- git, to get vtnc and update it.

The widgets read PipeWire (sound), NetworkManager (network), UPower (battery) and
BlueZ (Bluetooth). Without one of them, the rest of vtnc still works.

## Install

1. Get vtnc. Use `git clone`: a zip download doesn't keep the links inside
   `shell/`. vtnc runs from this folder, so keep it. The next commands run from it:

   ```sh
   git clone https://github.com/Thpc05/vtnc.git
   cd vtnc
   ```

2. Copy the templates. The `-n` protects your file in `custom/`:

   ```sh
   mkdir -p ~/.config/hypr/vtnc/custom ~/.local/bin
   cp hypr/*.lua ~/.config/hypr/vtnc/
   cp -n hypr/custom/hyprland.lua ~/.config/hypr/vtnc/custom/
   ```

3. Link the CLI:

   ```sh
   ln -s "$PWD/bin/vtnc" ~/.local/bin/vtnc
   ```

4. At the end of `~/.config/hypr/hyprland.lua`, add:

   ```lua
   require("vtnc.hyprland")
   ```

## First steps

The shell now starts along with Hyprland. In the current session, load the
keybinds and start it with:

```sh
hyprctl reload
vtnc start
```

If the terminal can't find the command, add `~/.local/bin` to your `PATH`.

From then on, tapping `Super` (the left key) opens and closes the launcher, and
`Super + comma` the settings window, in place of whatever was on those keybinds.

```sh
vtnc open settings     # options and keybinds
vtnc toggle date       # the date on the bar; run it again to close
vtnc help              # the short help
```

## Updating

From the repository folder:

```sh
git pull
cp hypr/*.lua ~/.config/hypr/vtnc/     # the templates may have changed
vtnc reset keybind/settings key        # puts your keybinds back in keybinds.lua
hyprctl reload
vtnc stop && vtnc start                # the running shell keeps the old code
vtnc version
```

The copy replaces what you edited in `~/.config/hypr/vtnc/`, except the `custom/`
folder: keep your changes there. The third command answers "already the default"
even when it puts your keybinds back. `vtnc stop` also closes the programs the
shell started, but not the applications you opened with the launcher. A base or
widget you copied from vtnc's doesn't get the updates.

## Going back

Remove the `require` from `hyprland.lua` and run `hyprctl reload`: the previous
keybinds come back. Then, if you like, close the shell with `vtnc stop` and delete
the `~/.local/bin/vtnc` link and vtnc's files in `~/.config/hypr/vtnc/`, keeping
the `custom/` folder. Your vtnc settings stay in `~/.config/vtnc/`.

## More

- [Commands](docs/commands.md): options, keybinds, ready-made sets and the rest of
  what `vtnc` does.
- [Writing widgets](docs/widgets.md): change a widget, write your own or restyle
  the settings window.
- [Writing a base](docs/bases.md): replace what draws the desktop.
