.pragma library
// Regras dos atalhos, sem tela nem arquivo: o que um atalho quer dizer, como a
// tecla capturada se chama no Hyprland e o keybinds.lua gerado da lista.

// Na ordem em que aparecem; "bit" é o do "modmask" do hyprctl.
var MODS = [
    { name: "SUPER", label: "Super", bit: 64, aliases: ["SUPER", "WIN", "LOGO", "MOD4", "META"] },
    { name: "CTRL", label: "Ctrl", bit: 4, aliases: ["CTRL", "CONTROL"] },
    { name: "ALT", label: "Alt", bit: 8, aliases: ["ALT", "MOD1"] },
    { name: "SHIFT", label: "Shift", bit: 1, aliases: ["SHIFT"] }
];
// Um modificador sozinho: o bind vale ao soltar ("tocar").
var LONE = /^(super|shift|control|alt)_[lr]$/i;

function isObject(value) {
    return typeof value === "object" && value !== null && !Array.isArray(value);
}

function isText(value) {
    return typeof value === "string" && value.trim() !== "";
}

function modifier(name) {
    return MODS.find(mod => mod.aliases.indexOf(String(name).toUpperCase()) >= 0) ?? null;
}

// A tecla de um atalho como { mods, key, mask }, ou null se não serve.
function combo(entry) {
    if (!isObject(entry) || typeof entry.key !== "string" || !/^(code:[1-9]\d{0,2}|[A-Za-z0-9_]+)$/.test(entry.key))
        return null;
    const given = entry.mods === undefined ? [] : entry.mods;
    if (!Array.isArray(given) || !given.every(name => modifier(name)))
        return null;
    const mods = MODS.filter(mod => given.some(name => modifier(name) === mod));
    return { mods: mods.map(mod => mod.name), key: entry.key, mask: mods.reduce((sum, mod) => sum + mod.bit, 0) };
}

// O mesmo keysym com outro nome.
var SYNONYMS = { prior: "page_up", next: "page_down" };

function canonical(key) {
    const lower = key.toLowerCase();
    return SYNONYMS[lower] ?? lower;
}

// Se a combinação "a" ({ mask, key }) dispara junto com "b". Um modificador
// sozinho também vale escrito sem o modificador.
function same(a, b) {
    if (canonical(a.key) !== canonical(b.key))
        return false;
    return a.mask === b.mask || (LONE.test(a.key) && (a.mask === 0 || b.mask === 0));
}

function keyLabel(key) {
    if (LONE.test(key)) {
        const family = modifier(key.split("_")[0]).label;
        return /r$/i.test(key) ? family + " direito" : family;
    }
    return key.indexOf("code:") === 0 ? "tecla " + key.substring(5) : key;
}

function label(entry) {
    const found = combo(entry);
    if (!found)
        return isObject(entry) && entry.key ? "Tecla inválida" : "Sem tecla";
    const mods = MODS.filter(mod => found.mods.indexOf(mod.name) >= 0).map(mod => mod.label);
    if (LONE.test(found.key)) {
        const family = modifier(found.key.split("_")[0]).label;
        return mods.filter(name => name !== family).concat([keyLabel(found.key)]).join(" + ") + " (tocar)";
    }
    return mods.concat([keyLabel(found.key)]).join(" + ");
}

// Uma palavra para o shell, com aspas só se precisar.
function quote(word) {
    return /^[A-Za-z0-9_@%+=:,.\/-]+$/.test(word) ? word : "'" + word.replace(/'/g, "'\\''") + "'";
}

// O que o atalho roda: { vtnc: argumentos } ou { command }, ou null se a ação
// está incompleta.
function run(action) {
    if (!isObject(action))
        return null;
    if (action.type === "vtnc") {
        if (["open", "close", "toggle"].indexOf(action.verb) < 0 || !isText(action.group) || action.group.charAt(0) === "-")
            return null;
        return { vtnc: action.verb + " " + quote(action.group) };
    }
    if (action.type === "app") {
        const command = action.command;
        if (!Array.isArray(command) || command.length === 0 || !command.every(part => typeof part === "string"))
            return null;
        const terminal = isText(action.terminal) ? action.terminal.trim().split(/\s+/) : [];
        const line = terminal.concat(command).map(quote).join(" ");
        return { command: isText(action.directory) ? "cd " + quote(action.directory) + " && exec " + line : line };
    }
    if (action.type === "command" && isText(action.command))
        return { command: action.command };
    return null;
}

function describe(action) {
    if (!run(action))
        return "Sem ação";
    if (action.type === "app")
        return "Abrir " + (isText(action.name) ? action.name : action.command[0]);
    if (action.type === "command")
        return "Comando: " + action.command;
    const verb = { open: "Abrir", close: "Fechar", toggle: "Abrir ou fechar" }[action.verb];
    return verb + (action.group === "settings" ? " os settings" : " o group " + action.group);
}

function luaString(text) {
    const short = { "\\": "\\\\", "\"": "\\\"", "\n": "\\n", "\r": "\\r", "\t": "\\t" };
    return "\"" + text.replace(/[\\"\x00-\x1f\x7f]/g, c => short[c] ?? "\\" + ("00" + c.charCodeAt(0)).slice(-3)) + "\"";
}

// O keybinds.lua inteiro. Só a tabela muda; o resto é fixo. Um atalho
// incompleto ou inválido fica de fora.
function generate(list) {
    const rows = [];
    for (const entry of list) {
        const found = combo(entry);
        const what = found ? run(entry.action) : null;
        if (!what)
            continue;
        const fields = ["mods = " + (found.mods.length > 0 ? "{ " + found.mods.map(luaString).join(", ") + " }" : "{}"),
            "key = " + luaString(found.key)];
        if (LONE.test(found.key))
            fields.push("bare = true");
        fields.push(what.vtnc !== undefined ? "vtnc = " + luaString(what.vtnc) : "command = " + luaString(what.command));
        rows.push("    { " + fields.join(", ") + " },\n");
    }
    return HEAD + rows.join("") + TAIL;
}

var HEAD = `-- Atalhos do vtnc. Cada um substitui o que já existir na mesma tecla.
-- ARQUIVO GERADO pela janela de settings a partir de ~/.config/vtnc/keybinds.json:
-- não edite aqui, a próxima mudança apaga. Os seus atalhos à mão vão em "custom".

-- O Hyprland não herda necessariamente o PATH do terminal; o shell expande o HOME.
local vtnc = '"$HOME/.local/bin/vtnc"'

-- "bare" é um modificador sozinho: vale ao soltar e também sem o modificador.
local binds = {
`;

var TAIL = `}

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
`;

// O nome de uma tecla capturada, como o Hyprland a escreve: o keysym sem Shift
// quando é certo, senão o código físico. null se não há como dizer qual é.
function keyName(key, scan, shift, keypad) {
    // AltGr só muda o que as outras teclas escrevem.
    if (key === Qt.Key_AltGr)
        return null;
    const code = scan > 0 ? "code:" + scan : null;
    if (keypad)
        return code;
    if (key >= Qt.Key_A && key <= Qt.Key_Z)
        return String.fromCharCode(key);
    if (key >= Qt.Key_F1 && key <= Qt.Key_F35)
        return "F" + (key - Qt.Key_F1 + 1);
    const named = [
        [Qt.Key_Return, "Return"], [Qt.Key_Tab, "Tab"], [Qt.Key_Backtab, "Tab"], [Qt.Key_Space, "space"],
        [Qt.Key_Escape, "Escape"], [Qt.Key_Backspace, "BackSpace"], [Qt.Key_Delete, "Delete"], [Qt.Key_Insert, "Insert"],
        [Qt.Key_Home, "Home"], [Qt.Key_End, "End"], [Qt.Key_PageUp, "Page_Up"], [Qt.Key_PageDown, "Page_Down"],
        [Qt.Key_Left, "Left"], [Qt.Key_Right, "Right"], [Qt.Key_Up, "Up"], [Qt.Key_Down, "Down"],
        [Qt.Key_Print, "Print"], [Qt.Key_Pause, "Pause"], [Qt.Key_Menu, "Menu"], [Qt.Key_CapsLock, "Caps_Lock"],
        [Qt.Key_VolumeUp, "XF86AudioRaiseVolume"], [Qt.Key_VolumeDown, "XF86AudioLowerVolume"],
        [Qt.Key_VolumeMute, "XF86AudioMute"], [Qt.Key_MicMute, "XF86AudioMicMute"],
        [Qt.Key_MediaPlay, "XF86AudioPlay"], [Qt.Key_MediaPause, "XF86AudioPause"], [Qt.Key_MediaStop, "XF86AudioStop"],
        [Qt.Key_MediaNext, "XF86AudioNext"], [Qt.Key_MediaPrevious, "XF86AudioPrev"],
        [Qt.Key_MonBrightnessUp, "XF86MonBrightnessUp"], [Qt.Key_MonBrightnessDown, "XF86MonBrightnessDown"]
    ].find(pair => pair[0] === key);
    if (named)
        return named[1];
    // A fileira de números (códigos 10 a 19): "1" a "0". Com Shift o símbolo
    // muda com o layout (e pode ser tecla morta), então vale o lugar.
    if (scan >= 10 && scan <= 19) {
        const digit = (scan - 9) % 10;
        if (shift || key === Qt.Key_0 + digit)
            return String(digit);
    }
    // Com Shift, ou a "ç": [símbolo, código onde us ou br o têm, nome sem Shift].
    const placed = [
        [Qt.Key_AsciiTilde, 49, "grave"], [Qt.Key_QuoteDbl, 49, "apostrophe"], [Qt.Key_QuoteDbl, 48, "apostrophe"],
        [Qt.Key_Underscore, 20, "minus"], [Qt.Key_Plus, 21, "equal"],
        [Qt.Key_BraceLeft, 34, "bracketleft"], [Qt.Key_BraceRight, 35, "bracketright"],
        [Qt.Key_BraceLeft, 35, "bracketleft"], [Qt.Key_BraceRight, 51, "bracketright"],
        [Qt.Key_Bar, 51, "backslash"], [Qt.Key_Bar, 94, "backslash"],
        [Qt.Key_Colon, 47, "semicolon"], [Qt.Key_Colon, 61, "semicolon"],
        [Qt.Key_Less, 59, "comma"], [Qt.Key_Greater, 60, "period"],
        [Qt.Key_Question, 61, "slash"], [Qt.Key_Question, 97, "slash"],
        [Qt.Key_Ccedilla, 47, "ccedilla"]
    ].find(row => row[0] === key && row[1] === scan);
    if (placed)
        return placed[2];
    if (!shift) {
        const symbol = [
            [Qt.Key_Comma, "comma"], [Qt.Key_Period, "period"], [Qt.Key_Minus, "minus"], [Qt.Key_Equal, "equal"],
            [Qt.Key_Semicolon, "semicolon"], [Qt.Key_Slash, "slash"], [Qt.Key_Backslash, "backslash"],
            [Qt.Key_BracketLeft, "bracketleft"], [Qt.Key_BracketRight, "bracketright"],
            [Qt.Key_Apostrophe, "apostrophe"], [Qt.Key_QuoteLeft, "grave"]
        ].find(pair => pair[0] === key);
        if (symbol)
            return symbol[1];
    }
    return code;
}

// Se a tecla é um modificador: { mod, key } ("key" é o nome dele sozinho).
function modifierKey(key, scan) {
    const found = [
        [[Qt.Key_Meta, Qt.Key_Super_L, Qt.Key_Super_R], "SUPER", "SUPER", [134]],
        [[Qt.Key_Control], "CTRL", "Control", [105]],
        [[Qt.Key_Alt], "ALT", "Alt", [108]],
        [[Qt.Key_Shift], "SHIFT", "Shift", [62]]
    ].find(row => row[0].indexOf(key) >= 0);
    if (!found)
        return null;
    return { mod: found[1], key: found[2] + (found[3].indexOf(scan) >= 0 || key === Qt.Key_Super_R ? "_R" : "_L") };
}
