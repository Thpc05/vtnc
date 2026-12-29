-- vtnc's entry point in Hyprland, one file per subject.
-- Hyprland isolates each require's error: a broken file doesn't stop the others.

local keybinds = require("vtnc.keybinds")
require("vtnc.autostart")

-- custom wins: while it loads, each of its binds removes the vtnc one that uses
-- the same key. Without this both would fire.
local mine = type(keybinds) == "table" and keybinds.vtnc_binds or {}
local bind = hl.bind

-- The same keysym under another name.
local synonyms = { prior = "page_up", next = "page_down" }

local function name(key)
    local lower = (key or ""):lower()
    return synonyms[lower] or lower
end

local function yield(theirs)
    for i = #mine, 1, -1 do
        local own = mine[i].handle
        if own.key == nil then
            table.remove(mine, i) -- custom already removed it with an unbind
        elseif theirs.submap == own.submap and theirs.keycode == own.keycode and name(theirs.key) == name(own.key)
            -- A lone modifier also counts when written without the modifier.
            and (theirs.modmask == own.modmask or (mine[i].bare and theirs.modmask == 0)) then
            own:remove()
            table.remove(mine, i)
        end
    end
end

hl.bind = function(...)
    local theirs = bind(...)
    if theirs then
        pcall(yield, theirs) -- never gets in the way of custom's bind
    end
    return theirs
end

require("vtnc.custom.hyprland")
hl.bind = bind
