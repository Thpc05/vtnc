-- vtnc keybinds. Each one replaces what already exists on the same key.
-- GENERATED FILE, written by vtnc from ~/.config/vtnc/keybinds.json:
-- don't edit here, the next change erases it. Your handwritten keybinds go in "custom".

-- Hyprland doesn't necessarily inherit the terminal's PATH; the shell expands HOME.
local vtnc = '"$HOME/.local/bin/vtnc"'

-- "bare" is a lone modifier: fires on release and also without the modifier.
local binds = {
    { mods = { "SUPER" }, key = "SUPER_L", bare = true, vtnc = "toggle launcher" },
    { mods = { "SUPER" }, key = "comma", vtnc = "toggle settings" },
}

-- All orders of the modifiers: unbind compares the combination's text.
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

-- unbind ignores case, but not the other names of a modifier or key.
local aliases = { SUPER = { "SUPER", "WIN", "LOGO", "MOD4", "META" }, CTRL = { "CTRL", "CONTROL" }, ALT = { "ALT", "MOD1" } }
local synonyms = {
    page_up = { "Page_Up", "Prior" }, prior = { "Page_Up", "Prior" },
    page_down = { "Page_Down", "Next" }, next = { "Page_Down", "Next" },
}

-- Each way of writing the modifiers in this order.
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

-- Each action is made before its key is freed: one this Hyprland doesn't have is
-- left out, and the key stays with whoever had it.
local ready = {}
for _, bind in ipairs(binds) do
    local ok, action = pcall(bind.hypr or function()
        return hl.dsp.exec_cmd(bind.vtnc and vtnc .. " " .. bind.vtnc or bind.command)
    end)
    if ok and action then
        bind.action = action
        table.insert(ready, bind)
    end
end

-- All unbinds before all binds: an unbind removes every bind of the key.
for _, bind in ipairs(ready) do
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

-- The binds made, so "custom" can take the key (see hyprland.lua).
local made = {}
for _, bind in ipairs(ready) do
    local keys = combo(bind.mods, bind.key)
    -- The description is how the settings window recognizes vtnc's binds.
    local handle = hl.bind(keys, bind.action, {
        release = bind.bare,
        repeating = bind.repeating,
        locked = bind.locked,
        description = "vtnc: " .. keys,
    })
    if handle then
        table.insert(made, { handle = handle, bare = bind.bare })
    end
end

return { vtnc_binds = made }
