.pragma library
// Keybind rules, without screen or file: what a keybind means, its group and level,
// the name the commands take, what the captured key is called in Hyprland and the
// keybinds.lua generated from the list.

// In the order they show up; "bit" is the one in hyprctl's "modmask".
var MODS = [
    { name: "SUPER", label: "Super", bit: 64, aliases: ["SUPER", "WIN", "LOGO", "MOD4", "META"] },
    { name: "CTRL", label: "Ctrl", bit: 4, aliases: ["CTRL", "CONTROL"] },
    { name: "ALT", label: "Alt", bit: 8, aliases: ["ALT", "MOD1"] },
    { name: "SHIFT", label: "Shift", bit: 1, aliases: ["SHIFT"] }
];
// A lone modifier: the bind fires on release ("tap").
var LONE = /^(super|shift|control|alt)_[lr]$/i;
// In the order they show up. "add": the action type of a keybind added there.
var GROUPS = [
    { id: "hyprland", name: "Hyprland", add: "hyprland" },
    { id: "vtnc", name: "vtnc", add: "vtnc" },
    { id: "apps", name: "Apps", add: "app" },
    { id: "others", name: "Others", add: "command" }
];

// The actions of Hyprland a keybind may run: the only source of the Lua written for
// them. "takes": the kind of value; "lua": the call, made from a checked value.
var DIRECTIONS = ["left", "right", "up", "down"];
var LAST_WORKSPACE = 999;
var STEPS = { next: "\"e+1\"", previous: "\"e-1\"" }; // among the existing workspaces
var DISPATCHES = [
    { id: "close", name: "Close window", lua: "hl.dsp.window.close()" },
    { id: "float", name: "Float or tile window", lua: "hl.dsp.window.float({ action = \"toggle\" })" },
    { id: "fullscreen", name: "Fullscreen", lua: "hl.dsp.window.fullscreen({ mode = \"fullscreen\" })" },
    { id: "maximize", name: "Maximize", lua: "hl.dsp.window.fullscreen({ mode = \"maximized\" })" },
    { id: "pin", name: "Pin floating window", lua: "hl.dsp.window.pin()" },
    { id: "center", name: "Center floating window", lua: "hl.dsp.window.center()" },
    { id: "pseudo", name: "Pseudotile window", lua: "hl.dsp.window.pseudo()", help: "Only in the dwindle layout." },
    { id: "split", name: "Toggle split direction", lua: "hl.dsp.layout(\"togglesplit\")", help: "Only in the dwindle layout, with preserve_split on." },
    { id: "focus", name: "Move focus", takes: "direction", title: value => "Focus " + value,
        lua: value => "hl.dsp.focus({ direction = \"" + value + "\" })" },
    { id: "move", name: "Move window", takes: "direction", title: value => "Move window " + value,
        lua: value => "hl.dsp.window.move({ direction = \"" + value + "\" })" },
    { id: "swap", name: "Swap window", takes: "direction", title: value => "Swap window " + value,
        lua: value => "hl.dsp.window.swap({ direction = \"" + value + "\" })" },
    { id: "workspace", name: "Go to workspace", takes: "workspace",
        title: value => typeof value === "number" ? "Workspace " + value : value === "next" ? "Next workspace" : "Previous workspace",
        lua: value => "hl.dsp.focus({ workspace = " + (STEPS[value] ?? value) + " })" },
    { id: "move-to-workspace", name: "Move window to workspace", takes: "workspace",
        title: value => "Move window to " + (typeof value === "number" ? "workspace " + value : "the " + value + " workspace"),
        lua: value => "hl.dsp.window.move({ workspace = " + (STEPS[value] ?? value) + " })" },
    { id: "scratchpad", name: "Show or hide the scratchpad", lua: "hl.dsp.workspace.toggle_special(\"magic\")" },
    { id: "move-to-scratchpad", name: "Move window to the scratchpad", lua: "hl.dsp.window.move({ workspace = \"special:magic\" })" }
];

function dispatch(id) {
    return DISPATCHES.find(found => found.id === id) ?? null;
}

function takes(kind, value) {
    if (kind === "direction")
        return DIRECTIONS.indexOf(value) >= 0;
    return value === "next" || value === "previous" || (Number.isInteger(value) && value >= 1 && value <= LAST_WORKSPACE);
}

// The values a kind accepts, in words.
function accepted(kind) {
    return kind === "direction" ? DIRECTIONS.join(", ") : "a number from 1 to " + LAST_WORKSPACE + ", next or previous";
}

// "focus left", as the commands take it: { dispatch, value } or { error }.
function parseDispatch(text) {
    const words = text.split(/\s+/).filter(word => word !== "");
    const found = dispatch(words[0]);
    if (!found)
        return { error: "an action of Hyprland is one of: "
            + DISPATCHES.map(one => one.id + (one.takes ? " <" + one.takes + ">" : "")).join(", ") + "." };
    if (!found.takes)
        return words.length === 1 ? { dispatch: found.id } : { error: "\"" + found.id + "\" takes no value." };
    const value = found.takes === "workspace" && /^[1-9][0-9]*$/.test(words[1]) ? Number(words[1]) : words[1];
    if (words.length !== 2 || !takes(found.takes, value))
        return { error: "\"" + found.id + "\" takes " + accepted(found.takes) + "." };
    return { dispatch: found.id, value: value };
}

function isObject(value) {
    return typeof value === "object" && value !== null && !Array.isArray(value);
}

function isText(value) {
    return typeof value === "string" && value.trim() !== "";
}

function modifier(name) {
    return MODS.find(mod => mod.aliases.indexOf(String(name).toUpperCase()) >= 0) ?? null;
}

// The key of a keybind as { mods, key, mask }, or null if it won't do.
function combo(entry) {
    if (!isObject(entry) || typeof entry.key !== "string" || !/^(code:[1-9]\d{0,2}|[A-Za-z0-9_]+)$/.test(entry.key))
        return null;
    const given = entry.mods === undefined ? [] : entry.mods;
    if (!Array.isArray(given) || !given.every(name => modifier(name)))
        return null;
    const mods = MODS.filter(mod => given.some(name => modifier(name) === mod));
    return { mods: mods.map(mod => mod.name), key: entry.key, mask: mods.reduce((sum, mod) => sum + mod.bit, 0) };
}

// The same keysym under another name.
var SYNONYMS = { prior: "page_up", next: "page_down" };

function canonical(key) {
    const lower = key.toLowerCase();
    return SYNONYMS[lower] ?? lower;
}

// Whether combination "a" ({ mask, key }) fires together with "b". A lone
// modifier also counts when written without the modifier.
function same(a, b) {
    if (canonical(a.key) !== canonical(b.key))
        return false;
    return a.mask === b.mask || (LONE.test(a.key) && (a.mask === 0 || b.mask === 0));
}

function keyLabel(key) {
    if (LONE.test(key)) {
        const family = modifier(key.split("_")[0]).label;
        return /r$/i.test(key) ? "Right " + family : family;
    }
    return key.indexOf("code:") === 0 ? "key " + key.substring(5) : key;
}

// "mods" are labels. A lone modifier is a tap, and doesn't repeat its own name.
function join(mods, key, tap) {
    const family = LONE.test(key) ? modifier(key.split("_")[0]).label : "";
    return mods.filter(name => name !== family).concat([keyLabel(key)]).join(" + ") + (tap ? " (tap)" : "");
}

function label(entry) {
    // From the Hyprland config: any key and modifiers hyprctl reports.
    if (entry?.level === "config")
        return join(MODS.filter(mod => entry.modmask & mod.bit).map(mod => mod.label), entry.key, entry.tap);
    const found = combo(entry);
    if (!found)
        return isObject(entry) && entry.key ? "Invalid key" : "No key";
    return join(MODS.filter(mod => found.mods.indexOf(mod.name) >= 0).map(mod => mod.label), found.key, LONE.test(found.key));
}

// A word for the shell, quoted only if needed.
function quote(word) {
    return /^[A-Za-z0-9_@%+=:,.\/-]+$/.test(word) ? word : "'" + word.replace(/'/g, "'\\''") + "'";
}

// What the keybind runs: { vtnc: arguments }, { command } or { lua } (an action of
// Hyprland), or null if the action is incomplete or wrong.
function run(action) {
    if (!isObject(action))
        return null;
    if (action.type === "vtnc") {
        if (["open", "close", "toggle"].indexOf(action.verb) < 0 || !isText(action.group) || action.group.charAt(0) === "-")
            return null;
        return { vtnc: action.verb + " " + quote(action.group) };
    }
    if (action.type === "hyprland") {
        const found = dispatch(action.dispatch);
        if (!found || (found.takes && !takes(found.takes, action.value)))
            return null;
        return { lua: found.takes ? found.lua(action.value) : found.lua };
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

function title(entry) {
    return entry.level === "config" ? entry.what : describe(entry.action);
}

function describe(action) {
    if (!run(action))
        return "No action";
    if (action.type === "app")
        return "Open " + (isText(action.name) ? action.name : action.command[0]);
    if (action.type === "command")
        return "Command: " + action.command;
    if (action.type === "hyprland") {
        const found = dispatch(action.dispatch);
        return found.takes ? found.title(action.value) : found.name;
    }
    const verb = { open: "Open", close: "Close", toggle: "Open or close" }[action.verb];
    return verb + (action.group === "settings" ? " settings" : " group " + action.group);
}

function group(entry) {
    if (entry.level === "config")
        return entry.group;
    const type = entry.action?.type;
    return type === "hyprland" || type === "vtnc" ? type : type === "app" ? "apps" : "others";
}

// The "needed" keybind that owns the key "found", other than "id". Or null.
function owner(list, found, id) {
    return list.find(entry => {
        const theirs = entry.level === "needed" && entry.id !== id ? combo(entry) : null;
        return theirs !== null && same(theirs, found);
    }) ?? null;
}

// What is wrong with the content of the user's keybinds.json, or "".
function problem(data) {
    if (!isObject(data) || !Array.isArray(data.binds))
        return "The file needs the \"binds\" list.";
    if (data.version !== 2)
        return "The file needs \"version\": 2. Without it, it is in an old format, which vtnc no longer reads: move it away to start a new list.";
    if ((data.keys !== undefined && !isObject(data.keys)) || (data.notes !== undefined && !Array.isArray(data.notes)))
        return "In the file, \"keys\" must be an object and \"notes\" a list.";
    return "";
}

// The key as the commands write it: "SUPER+W". A lone modifier alone: "SUPER_L".
function keyText(entry) {
    const found = entry.level === "config" ? entry : combo(entry);
    if (!found)
        return "";
    const mods = entry.level === "config"
        ? MODS.filter(mod => entry.modmask & mod.bit).map(mod => mod.name) : found.mods;
    const family = LONE.test(found.key) ? modifier(found.key.split("_")[0]).name : "";
    return mods.filter(name => name !== family).concat([found.key]).join("+");
}

// A typed key as "combo" gives it, or null.
function parseKey(text) {
    const mods = text.split("+").map(part => part.trim());
    let key = mods.pop();
    if (key === "" || !mods.every(name => modifier(name)))
        return null;
    if (LONE.test(key)) {
        // Its own modifier goes along, as the window captures it.
        const family = modifier(key.split("_")[0]).name;
        mods.push(family);
        key = { SUPER: "SUPER", CTRL: "Control", ALT: "Alt", SHIFT: "Shift" }[family] + key.slice(-2).toUpperCase();
    }
    return combo({ mods: mods, key: key });
}

// For "preferred": the answers already found.
var preferredNames = new Map();

// The one name of a key that has several, such as "grave" for "quoteleft": the
// first in xkbcommon's header ("header"), but for the two the window captures by
// the second. undefined if xkbcommon doesn't know the name, or without its header.
function preferred(key, header) {
    if (!preferredNames.has(key) && /^\w+$/.test(key) && header !== "") {
        const define = (name, code, flags) =>
            new RegExp("^#define XKB_KEY_(" + name + ")\\s+(" + code + ")\\b", flags).exec(header);
        const any = "0x[0-9a-fA-F]+";
        const known = define(key, any, "m") ?? define(key, any, "mi");
        // The same code may be written with more zeros.
        const first = known ? define("\\w+", "0x0*" + Number(known[2]).toString(16), "mi")[1] : undefined;
        preferredNames.set(key, { Prior: "Page_Up", Next: "Page_Down" }[first] ?? first);
    }
    return preferredNames.get(key);
}

// { mask, key } of an entry, or null.
function comboOf(entry) {
    return entry.level === "config" ? { mask: entry.modmask, key: entry.key } : combo(entry);
}

// The keybinds of "entries" on a key, under any of its names.
function matches(found, entries, header) {
    const named = bind => ({ mask: bind.mask, key: preferred(bind.key, header) ?? bind.key });
    const wanted = named(found);
    return entries.filter(entry => {
        const theirs = comboOf(entry);
        // Looking up names takes a while: not for other modifiers, which "same"
        // only accepts in a tap on one.
        return theirs !== null && (theirs.mask === wanted.mask || LONE.test(wanted.key)) && same(wanted, named(theirs));
    });
}

// The keybind a key names, or null: vtnc's or the user's, if only one of those
// is on it; one of the Hyprland config only if it is alone.
function byKey(found, entries, header) {
    const all = matches(found, entries, header);
    const own = all.filter(entry => entry.level !== "config");
    return own.length === 1 ? own[0] : all.length === 1 ? all[0] : null;
}

// The name a command takes: vtnc's id, the key if it leads to this keybind or
// the position in "entries" (vtnc's, the user's, then Hyprland's).
function nameOf(entry, entries, header) {
    if (entry.level !== "free" && entry.level !== "config")
        return "keybind/" + entry.id;
    const key = keyText(entry);
    const found = /^\d*$/.test(key) ? null : parseKey(key);
    return "keybind/" + (found && byKey(found, entries, header) === entry ? key
        : entries.findIndex(other => other.id === entry.id));
}

// The words of an action, as "vtnc set" and "add" take them.
function actionWords(action) {
    if (action.type === "app")
        return ["app", action.id];
    if (action.type === "vtnc")
        return ["vtnc", action.verb, action.group];
    if (action.type === "hyprland")
        return ["hyprland", action.dispatch].concat(dispatch(action.dispatch)?.takes ? [String(action.value)] : []);
    return ["command", action.command];
}

// The ready-made sets in the text of config/ready-keybinds.json, or null if it
// isn't a list of complete ones.
function readySets(text) {
    let sets = null;
    try {
        sets = JSON.parse(text).sets;
    } catch (failure) {}
    const complete = set => isObject(set) && [set.name, set.title, set.description].every(isText)
        && (set.needs === undefined || (Array.isArray(set.needs) && set.needs.every(isText)))
        && Array.isArray(set.binds) && set.binds.length > 0 && set.binds.every(bind => combo(bind) !== null && run(bind.action) !== null);
    return Array.isArray(sets) && sets.length > 0 && sets.every(complete) ? sets : null;
}

// Where each keybind of a ready-made set stands among "entries": "present" are
// vtnc's or the user's doing the same on its key, "exact" those of them still as the
// set has them, "taken" others on the key, and "config" of the Hyprland config.
function readyState(set, entries, header) {
    return set.binds.map(bind => {
        const does = JSON.stringify(run(bind.action));
        const on = matches(combo(bind), entries, header);
        const own = on.filter(entry => entry.level !== "config");
        const present = own.filter(entry => JSON.stringify(run(entry.action)) === does);
        return {
            bind: bind,
            present: present,
            exact: present.filter(entry => entry.level === "free" && entry.action.type === bind.action.type
                && (entry.repeating === true) === (bind.repeating === true) && (entry.locked === true) === (bind.locked === true)
                && String(entry.description ?? "") === ""),
            taken: present.length > 0 ? [] : own,
            config: on.filter(entry => entry.level === "config")
        };
    });
}

// The user's file after adding a ready-made set, or removing it: { data, count }.
// Adds what isn't there and has a free key; removes only what is still as the set.
function readyChange(data, project, set, remove, header) {
    const state = readyState(set, merge(project, data), header);
    const next = JSON.parse(JSON.stringify(data));
    if (remove) {
        const gone = [].concat(...state.map(found => found.exact.map(entry => entry.id)));
        next.binds = next.binds.filter((raw, i) => gone.indexOf("free:" + i) < 0);
    } else {
        for (const found of state.filter(one => one.present.length === 0 && one.taken.length === 0)) {
            const key = combo(found.bind);
            const raw = { mods: key.mods, key: key.key, action: Object.assign({}, found.bind.action) };
            for (const field of ["repeating", "locked"]) {
                if (found.bind[field] === true)
                    raw[field] = true;
            }
            next.binds.push(raw);
        }
    }
    return { data: next, count: Math.abs(next.binds.length - data.binds.length) };
}

// Whether "after" is "before" with only the change of one command, so the window
// can tell its own changes from outside ones. "item" is the command's.
function ownChange(before, after, item) {
    if (item.apply)
        return false;
    if (item.set)
        return JSON.stringify(after) === JSON.stringify(readyChange(before, item.project, item.set, item.remove, item.header).data);
    if (item.restore)
        return JSON.stringify(after) === JSON.stringify(JSON.parse(item.text));
    // The position of a "free" one that changes; -1: none.
    const at = item.id?.indexOf("free:") === 0 ? Number(item.id.substring(5)) : -1;
    // Without what the command may change, the same way on both sides.
    const rest = (data, position) => {
        const next = JSON.parse(JSON.stringify(data));
        if (position >= 0)
            next.binds.splice(position, 1);
        if (item.id?.indexOf("config:") === 0)
            delete next.notes;
        else if (next.keys !== undefined)
            delete next.keys[item.id];
        // An empty one is the same as none.
        for (const field of ["keys", "notes"]) {
            if (next[field] !== undefined && Object.keys(next[field]).length === 0)
                delete next[field];
        }
        return JSON.stringify(next);
    };
    if (item.bind)
        return after.binds.length === before.binds.length + 1 && rest(after, before.binds.length) === rest(before, -1);
    if (item.changes === null)
        return rest(before, at) === rest(after, -1);
    return before.binds.length === after.binds.length && rest(before, at) === rest(after, at);
}

// vtnc's keybinds ("project", from config/keybinds.json) with the user's keys, then
// the user's own ("free"). "data" is the user's file. vtnc's are always there.
function merge(project, data) {
    const keys = isObject(data.keys) ? data.keys : {};
    const own = project.map(entry => Object.assign({}, entry));
    for (const entry of own) {
        const mine = keys[entry.id];
        if (entry.level !== "recommended" || !isObject(mine) || mine.key === undefined)
            continue;
        const found = combo(mine);
        if (!found)
            entry.ignored = "invalid";
        else if (owner(own, found, entry.id))
            entry.ignored = "reserved";
        else
            Object.assign(entry, { mods: found.mods, key: found.key, changed: true });
    }
    return own.concat(data.binds.map((raw, i) => Object.assign({}, isObject(raw) ? raw : {}, { id: "free:" + i, level: "free" })));
}

function noted(note, modmask, key) {
    return isObject(note) && note.modmask === modmask && canonical(String(note.key)) === canonical(key);
}

// The keybinds of the Hyprland config, from "hyprctl binds -j": the ones that
// aren't vtnc's and aren't in a submap. Hyprland only tells the kind of action.
function external(binds, notes) {
    const count = {};
    return (binds ?? []).filter(bind => isObject(bind) && !bind.submap && !String(bind.description).startsWith("vtnc: ")).map(bind => {
        const key = bind.keycode > 0 ? "code:" + bind.keycode : bind.catch_all ? "catchall" : String(bind.key);
        const spot = bind.modmask + " " + canonical(key);
        count[spot] = (count[spot] ?? 0) + 1;
        const lua = /^HL\.Dispatcher\((\w+)\)$/.exec(bind.dispatcher)?.[1];
        const command = /^exec/.test(lua ?? bind.dispatcher);
        const name = command ? "Command" : lua ? lua.charAt(0).toUpperCase() + lua.slice(1).replace(/_/g, " ") : "Unknown action";
        const note = notes.find(found => noted(found, bind.modmask, key));
        return {
            id: "config:" + spot + " " + count[spot], level: "config", group: command || !lua ? "others" : "hyprland",
            modmask: bind.modmask, key: key, tap: bind.release === true && LONE.test(key), what: name,
            description: typeof note?.description === "string" ? note.description : String(bind.description ?? "")
        };
    });
}

// The user's file after changing "entry" (one of merge() or external()): "changes"
// are the new fields, null removes. null if its level doesn't allow it.
function edit(data, project, entry, changes) {
    const fields = changes === null ? [] : Object.keys(changes);
    const only = allowed => changes !== null && fields.every(field => allowed.indexOf(field) >= 0);
    const found = changes?.key !== undefined ? combo(changes) : null;
    if (found && owner(merge(project, data), found, entry.id))
        return null;
    const next = JSON.parse(JSON.stringify(data));
    if (entry.level === "free") {
        const at = Number(entry.id.substring(5));
        if (changes === null) {
            next.binds.splice(at, 1);
            return next;
        }
        const raw = Object.assign({}, isObject(next.binds[at]) ? next.binds[at] : {}, changes);
        for (const field of fields) {
            if (changes[field] === false || changes[field] === "" || changes[field] === undefined)
                delete raw[field];
        }
        next.binds[at] = raw;
    } else if (entry.level === "recommended" && only(["mods", "key"]) && found) {
        const keys = Object.assign({}, next.keys);
        const mine = Object.assign({}, keys[entry.id], changes);
        const standard = combo(project.find(own => own.id === entry.id));
        if (found.mask === standard.mask && found.key.toLowerCase() === standard.key.toLowerCase()) {
            delete mine.mods;
            delete mine.key;
        }
        if (Object.keys(mine).length > 0)
            keys[entry.id] = mine;
        else
            delete keys[entry.id];
        if (Object.keys(keys).length > 0)
            next.keys = keys;
        else
            delete next.keys;
    } else if (entry.level === "config" && only(["description"])) {
        const notes = (next.notes ?? []).slice();
        const at = notes.findIndex(note => noted(note, entry.modmask, entry.key));
        const note = Object.assign({ modmask: entry.modmask, key: entry.key }, notes[at], changes);
        if (!note.description)
            delete note.description;
        const empty = Object.keys(note).every(field => field === "modmask" || field === "key");
        if (at >= 0)
            notes.splice(at, 1, ...(empty ? [] : [note]));
        else if (!empty)
            notes.push(note);
        if (notes.length > 0)
            next.notes = notes;
        else
            delete next.notes;
    } else {
        return null;
    }
    return next;
}

function luaString(text) {
    const short = { "\\": "\\\\", "\"": "\\\"", "\n": "\\n", "\r": "\\r", "\t": "\\t" };
    return "\"" + text.replace(/[\\"\x00-\x1f\x7f]/g, c => short[c] ?? "\\" + ("00" + c.charCodeAt(0)).slice(-3)) + "\"";
}

// The whole keybinds.lua. Only the table changes; the rest is fixed. An
// incomplete or invalid keybind is left out, and so is a "free" one on the key of
// a "needed" one.
function generate(list) {
    const rows = [];
    for (const entry of list) {
        const found = combo(entry);
        const what = found ? run(entry.action) : null;
        if (!what || (entry.level === "free" && owner(list, found, entry.id)))
            continue;
        const fields = ["mods = " + (found.mods.length > 0 ? "{ " + found.mods.map(luaString).join(", ") + " }" : "{}"),
            "key = " + luaString(found.key)];
        if (LONE.test(found.key))
            fields.push("bare = true");
        fields.push(what.vtnc !== undefined ? "vtnc = " + luaString(what.vtnc)
            : what.lua !== undefined ? "hypr = function() return " + what.lua + " end"
            : "command = " + luaString(what.command));
        // A tap fires on release: there is nothing to hold.
        if (entry.repeating === true && !LONE.test(found.key))
            fields.push("repeating = true");
        if (entry.locked === true)
            fields.push("locked = true");
        rows.push("    { " + fields.join(", ") + " },\n");
    }
    return HEAD + rows.join("") + TAIL;
}

var HEAD = `-- vtnc keybinds. Each one replaces what already exists on the same key.
-- GENERATED FILE, written by vtnc from ~/.config/vtnc/keybinds.json:
-- don't edit here, the next change erases it. Your handwritten keybinds go in "custom".

-- Hyprland doesn't necessarily inherit the terminal's PATH; the shell expands HOME.
local vtnc = '"$HOME/.local/bin/vtnc"'

-- "bare" is a lone modifier: fires on release and also without the modifier.
local binds = {
`;

var TAIL = `}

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
`;

// The name of a captured key, as Hyprland writes it: the keysym without Shift
// when it is certain, otherwise the physical code. null if there is no way to tell.
function keyName(key, scan, shift, keypad) {
    // AltGr only changes what the other keys type.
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
    // The number row (codes 10 to 19): "1" to "0". With Shift the symbol changes
    // with the layout (and may be a dead key), so the position counts.
    if (scan >= 10 && scan <= 19) {
        const digit = (scan - 9) % 10;
        if (shift || key === Qt.Key_0 + digit)
            return String(digit);
    }
    // With Shift, or "ç": [symbol, code where us or br have it, name without Shift].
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

// Whether the key is a modifier: { mod, key } ("key" is its name on its own).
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
