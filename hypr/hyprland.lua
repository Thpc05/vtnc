-- Entrada do vtnc no Hyprland, um arquivo por assunto.
-- O Hyprland isola o erro de cada require: um arquivo com erro não impede os outros.

local keybinds = require("vtnc.keybinds")
require("vtnc.autostart")

-- O custom vence: enquanto ele carrega, cada bind dele tira o do vtnc que usa a
-- mesma tecla. Sem isso os dois disparariam.
local mine = type(keybinds) == "table" and keybinds.vtnc_binds or {}
local bind = hl.bind

-- O mesmo keysym com outro nome.
local synonyms = { prior = "page_up", next = "page_down" }

local function name(key)
    local lower = (key or ""):lower()
    return synonyms[lower] or lower
end

local function yield(theirs)
    for i = #mine, 1, -1 do
        local own = mine[i].handle
        if own.key == nil then
            table.remove(mine, i) -- o custom já o tirou com um unbind
        elseif theirs.submap == own.submap and theirs.keycode == own.keycode and name(theirs.key) == name(own.key)
            -- Um modificador sozinho também vale escrito sem o modificador.
            and (theirs.modmask == own.modmask or (mine[i].bare and theirs.modmask == 0)) then
            own:remove()
            table.remove(mine, i)
        end
    end
end

hl.bind = function(...)
    local theirs = bind(...)
    if theirs then
        pcall(yield, theirs) -- nunca atrapalha o bind do custom
    end
    return theirs
end

require("vtnc.custom.hyprland")
hl.bind = bind
