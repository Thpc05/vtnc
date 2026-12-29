-- Opens the shell along with Hyprland. The event doesn't repeat on a "hyprctl reload".

hl.on("hyprland.start", function()
    hl.exec_cmd('"$HOME/.local/bin/vtnc" start')
end)
