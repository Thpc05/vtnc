-- Abre a shell junto com o Hyprland. O evento não se repete num "hyprctl reload".

hl.on("hyprland.start", function()
    hl.exec_cmd('"$HOME/.local/bin/vtnc" start')
end)
