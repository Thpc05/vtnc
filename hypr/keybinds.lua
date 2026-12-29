-- Atalhos do vtnc. Cada um substitui o que já existir na mesma tecla.
-- ARQUIVO GERADO pela janela de settings a partir de ~/.config/vtnc/keybinds.json:
-- não edite aqui, a próxima mudança apaga. Os seus atalhos à mão vão em "custom".

-- O Hyprland não herda necessariamente o PATH do terminal; o shell expande o HOME.
local vtnc = '"$HOME/.local/bin/vtnc"'

-- "bare" é um modificador sozinho: vale ao soltar e também sem o modificador.
local binds = {
    { mods = { "SUPER" }, key = "SUPER_L", bare = true, vtnc = "toggle launcher" },
}

-- Todas as ordens dos modificadores: o unbind compara o texto da combinação.
local function orders(list)
    if #list == 0 then
        return { {} }
    end
    local result = {}
    for i, first in ipairs(list) do
        local rest = { table.unpack(list) }
        table.remove(rest, i)
        for _, tail in ipairs(orders(rest)) do
            table.insert(tail, 1, first)
            table.insert(result, tail)
        end
    end
    return result
end

local function combo(mods, key)
    local parts = { table.unpack(mods) }
    table.insert(parts, key)
    return table.concat(parts, " + ")
end

-- O unbind ignora maiúsculas, mas não os outros nomes de um modificador ou tecla.
local aliases = { SUPER = { "SUPER", "WIN", "LOGO", "MOD4", "META" }, CTRL = { "CTRL", "CONTROL" }, ALT = { "ALT", "MOD1" } }
local synonyms = {
    page_up = { "Page_Up", "Prior" }, prior = { "Page_Up", "Prior" },
    page_down = { "Page_Down", "Next" }, next = { "Page_Down", "Next" },
}

-- Cada modo de escrever os modificadores nesta ordem.
local function spellings(mods)
    local result = { {} }
    for _, mod in ipairs(mods) do
        local longer = {}
        for _, start in ipairs(result) do
            for _, name in ipairs(aliases[mod] or { mod }) do
                local parts = { table.unpack(start) }
                table.insert(parts, name)
                table.insert(longer, parts)
            end
        end
        result = longer
    end
    return result
end

-- Todos os unbind antes de todos os bind: um unbind remove todos os binds da tecla.
for _, bind in ipairs(binds) do
    for _, order in ipairs(orders(bind.mods)) do
        for _, mods in ipairs(spellings(order)) do
            for _, key in ipairs(synonyms[bind.key:lower()] or { bind.key }) do
                hl.unbind(combo(mods, key))
            end
        end
    end
    if bind.bare then
        hl.unbind(bind.key)
    end
end

-- Os binds feitos, para o "custom" poder ficar com a tecla (ver hyprland.lua).
local made = {}
for _, bind in ipairs(binds) do
    local keys = combo(bind.mods, bind.key)
    local command = bind.vtnc and vtnc .. " " .. bind.vtnc or bind.command
    -- A descrição é como a janela de settings reconhece os binds do vtnc.
    local handle = hl.bind(keys, hl.dsp.exec_cmd(command), { release = bind.bare, description = "vtnc: " .. keys })
    if handle then
        table.insert(made, { handle = handle, bare = bind.bare })
    end
end

return { vtnc_binds = made }
