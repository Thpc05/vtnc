-- Atalhos do vtnc. Cada um substitui o que já existir na mesma tecla.

-- O Hyprland não herda necessariamente o PATH do terminal; o shell expande o HOME.
local vtnc = '"$HOME/.local/bin/vtnc"'

local binds = {
    -- Tocar em Super. "bare" é a mesma tecla escrita sem o modificador.
    { mods = { "SUPER" }, key = "SUPER_L", bare = true, args = "toggle launcher", options = { release = true } },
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

-- Todos os unbind antes de todos os bind: um unbind remove todos os binds da tecla.
for _, bind in ipairs(binds) do
    for _, mods in ipairs(orders(bind.mods)) do
        hl.unbind(combo(mods, bind.key))
    end
    if bind.bare then
        hl.unbind(bind.key)
    end
end

for _, bind in ipairs(binds) do
    hl.bind(combo(bind.mods, bind.key), hl.dsp.exec_cmd(vtnc .. " " .. bind.args), bind.options)
end
