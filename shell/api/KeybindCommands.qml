import QtQuick
import Quickshell
import Quickshell.Io
import "common"
import "common/Keybinds.js" as Keybinds

// get, set, reset, add and remove of keybinds, written "keybind/<name>". What a
// keybind may do is decided by Keybinds.js, and the files by KeybindFile, as in
// the settings window. Hyprland is bin/vtnc's: it says what is bound there
// ("binds", a file) and, after a change, is told what to do by "hypr".
Scope {
    id: root

    readonly property var options: [
        { key: "key", help: "The key, such as SUPER+W." },
        { key: "action", help: "app <name>, vtnc open|close|toggle <group> or command <command>." },
        { key: "description", help: "Your note about it." },
        { key: "repeat", field: "repeating", help: "Repeat while held: true or false." },
        { key: "locked", field: "locked", help: "Works when locked: true or false." }
    ]
    // The request being answered.
    property var request: null
    property var store: null // a KeybindFile
    property var binds: null // what "hyprctl binds -j" answered, or null
    property var entries: [] // vtnc's, the user's and Hyprland's, as "get keybind" lists them
    property var notes: [] // for stderr
    // For "preferred": xkbcommon's header, and the answers already found in it.
    readonly property string keysymsFile: "/usr/include/xkbcommon/xkbcommon-keysyms.h"
    property var preferredNames: new Map()
    property string hypr: "" // "saved": a change was; "reload": also keybinds.lua

    Component {
        id: storeType
        KeybindFile {
            onGenerated: root.hypr = "reload"
        }
    }

    FileView {
        id: reader
        blockAllReads: true
        printErrors: false
    }

    function read(path) {
        reader.path = path;
        reader.reload();
        return reader.text();
    }

    function refuse(message) {
        throw { refusal: message };
    }

    // As shell.qml shows the values of the other items.
    function show(value) {
        const text = String(value);
        return text === "" || text !== text.trim() || /[\x00-\x1f\x7f]/.test(text) ? JSON.stringify(text) : text;
    }

    function table(rows) {
        const widths = rows[0].map((cell, column) => Math.max(...rows.map(row => row[column].length)));
        return rows.map(row => row.map((cell, i) => i === row.length - 1 ? cell : cell.padEnd(widths[i])).join("  ")).join("\n");
    }

    // The one name of a key that has several, such as "grave" for "quoteleft": the
    // first in xkbcommon's header, but for the two the window captures by the
    // second. undefined if xkbcommon doesn't know the name, or without its header.
    function preferred(key) {
        if (!preferredNames.has(key) && /^\w+$/.test(key)) {
            const text = read(keysymsFile);
            const define = (name, code, flags) =>
                new RegExp("^#define XKB_KEY_(" + name + ")\\s+(" + code + ")\\b", flags).exec(text);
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
        return entry.level === "config" ? { mask: entry.modmask, key: entry.key } : Keybinds.combo(entry);
    }

    // The key as the commands write it: "SUPER+W". A lone modifier alone: "SUPER_L".
    function keyText(entry) {
        const found = entry.level === "config" ? entry : Keybinds.combo(entry);
        if (!found)
            return "";
        const mods = entry.level === "config"
            ? Keybinds.MODS.filter(mod => entry.modmask & mod.bit).map(mod => mod.name) : found.mods;
        const family = Keybinds.LONE.test(found.key) ? Keybinds.modifier(found.key.split("_")[0]).name : "";
        return mods.filter(name => name !== family).concat([found.key]).join("+");
    }

    // A typed key as Keybinds.combo gives it, or null.
    function parseKey(text) {
        const mods = text.split("+").map(part => part.trim());
        let key = mods.pop();
        if (key === "" || !mods.every(name => Keybinds.modifier(name)))
            return null;
        if (Keybinds.LONE.test(key)) {
            // Its own modifier goes along, as the window captures it.
            const family = Keybinds.modifier(key.split("_")[0]).name;
            mods.push(family);
            key = { SUPER: "SUPER", CTRL: "Control", ALT: "Alt", SHIFT: "Shift" }[family] + key.slice(-2).toUpperCase();
        }
        return Keybinds.combo({ mods: mods, key: key });
    }

    // A key to be written: by the preferred name of xkbcommon. Refused if
    // xkbcommon doesn't know it (not checked without its list of names).
    function newKey(text) {
        const found = parseKey(text);
        if (!found)
            refuse("\"" + text + "\" isn't a key. Write it as SUPER+SHIFT+W; modifiers: SUPER, CTRL, ALT and SHIFT; \"+\" is \"plus\".");
        if (/^[a-z]$/i.test(found.key)) {
            found.key = found.key.toUpperCase();
        } else if (!Keybinds.LONE.test(found.key) && !/^(code:\d+|mouse_(up|down|left|right))$/.test(found.key)) {
            const known = preferred(found.key);
            if (known === undefined && read(keysymsFile) !== "")
                refuse("there is no key \"" + found.key + "\"." + (Keybinds.modifier(found.key)
                    ? " For a tap on a modifier write SUPER_L, Control_L, Alt_L or Shift_L." : ""));
            found.key = known ?? found.key;
        }
        return found;
    }

    // The keybinds on a key, under any of its names.
    function matches(found) {
        const named = bind => ({ mask: bind.mask, key: preferred(bind.key) ?? bind.key });
        const wanted = named(found);
        return entries.filter(entry => {
            const theirs = comboOf(entry);
            return theirs !== null && Keybinds.same(wanted, named(theirs));
        });
    }

    // The keybind a key names, or null: vtnc's or the user's, if only one of those
    // is on it; one of the Hyprland config only if it is alone.
    function byKey(found) {
        const all = matches(found);
        const own = all.filter(entry => entry.level !== "config");
        return own.length === 1 ? own[0] : all.length === 1 ? all[0] : null;
    }

    // The name a command takes: vtnc's id, the key if it leads to this keybind or
    // the position in the list.
    function nameOf(entry) {
        if (entry.level !== "free" && entry.level !== "config")
            return "keybind/" + entry.id;
        const key = keyText(entry);
        const found = /^\d*$/.test(key) ? null : parseKey(key);
        return "keybind/" + (found && byKey(found) === entry ? key : entries.indexOf(entry));
    }

    function find(item) {
        const which = item.slice("keybind/".length);
        const own = entries.find(entry => entry.level !== "free" && entry.level !== "config" && entry.id === which);
        if (own)
            return own;
        const see = " See them with: vtnc get keybind";
        if (/^(0|[1-9][0-9]*)$/.test(which)) {
            if (Number(which) >= entries.length)
                refuse("there is no keybind at position " + which + "." + see);
            return entries[Number(which)];
        }
        const wanted = parseKey(which);
        const found = wanted ? byKey(wanted) : null;
        if (found)
            return found;
        const all = wanted ? matches(wanted) : [];
        if (all.length === 0)
            refuse("there is no keybind \"" + item + "\"." + see);
        refuse(all.length + " keybinds use " + which + "; use the id or the position: "
            + all.map(entry => nameOf(entry) + " (" + title(entry) + ")").join(", "));
    }

    function title(entry) {
        return show(Keybinds.title(entry));
    }

    // The action as the commands write it.
    function actionText(action) {
        if (!Keybinds.run(action))
            return "";
        if (action.type === "app")
            return "app " + (action.id || action.command.join(" "));
        if (action.type === "vtnc")
            return "vtnc " + action.verb + " " + action.group;
        return "command " + action.command;
    }

    function valueOf(entry, option) {
        if (option === "key")
            return keyText(entry);
        if (option === "action")
            return entry.level === "config" ? entry.what : actionText(entry.action);
        if (option === "description")
            return String(entry.description ?? "");
        return String(entry[options.find(found => found.key === option).field] === true);
    }

    // Of the Hyprland config, only what Hyprland tells.
    function optionsOf(entry) {
        return entry.level === "config" ? options.slice(0, 3) : options;
    }

    function list() {
        return table(entries.map(entry => {
            const action = entry.level === "config"
                ? entry.what + (entry.description === "" ? "" : " (" + entry.description + ")")
                : actionText(entry.action) || "no action";
            return [nameOf(entry), keyText(entry) || "no key", entry.level === "config" ? "hyprland config" : entry.level,
                show(action)];
        }));
    }

    // The groups that commands open, as the window offers them.
    function groups() {
        let text = read(request.file);
        if (text === "")
            text = read(Quickshell.shellPath("../../config/vtnc.json"));
        let all = null;
        try {
            all = JSON.parse(text).groups;
        } catch (failure) {}
        if (!all)
            refuse("couldn't check the group: there is a problem in " + request.file + ".");
        return Object.keys(all).filter(name => Array.isArray(all[name]?.widgets) && all[name].autoOpen !== true
            && name !== "settings");
    }

    // The installed app with that file name or, if only one has it, that name.
    function app(text) {
        const all = DesktopEntries.applications.values.filter(entry => entry.command.length > 0);
        // They are loaded on the first use, a moment later: bin/vtnc asks again.
        if (all.length === 0 && !request.waited)
            throw { wait: true };
        const fold = name => name.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
        const byId = all.find(entry => entry.id === text) ?? all.find(entry => entry.id + ".desktop" === text);
        const named = byId ? [byId] : all.filter(entry => fold(entry.name) === fold(text));
        const listed = found => found.map(entry => entry.id + " (" + entry.name + ")").sort().join(", ");
        if (named.length > 1)
            refuse(named.length + " apps are named \"" + text + "\"; use one of: " + listed(named));
        if (named.length === 0) {
            const near = text === "" ? [] : all.filter(entry => fold(entry.name + " " + entry.id).includes(fold(text)));
            refuse(text === "" ? "write the app after \"app\"."
                : "there is no app \"" + text + "\"." + (near.length > 0 ? " Similar: " + listed(near.slice(0, 8)) : ""));
        }
        return named[0];
    }

    // The type and its text, in one argument or several. Returns { type, text }.
    function splitAction(words) {
        const single = words.length === 1 ? /^(\S+) ([\s\S]*)$/.exec(words[0]) : null;
        const type = single ? single[1] : words[0];
        const rest = single ? [single[2]] : words.slice(1);
        if (type === "command") {
            // Several words would lose their quotes and spaces.
            if (rest.length > 1)
                refuse("put the whole command in quotes: command 'notify-send \"hello there\"'.");
            return { type: type, text: rest[0] ?? "" };
        }
        if (type !== "app" && type !== "vtnc")
            refuse("an action is \"app <name>\", \"vtnc open|close|toggle <group>\" or \"command <command>\".");
        return { type: type, text: rest.join(" ").trim() };
    }

    // The action to write over "current", as the window does: what it has that the
    // new type doesn't use stays.
    function action(wanted, current) {
        const next = Object.assign({}, current, { type: wanted.type });
        if (wanted.type === "command") {
            if (wanted.text.trim() === "")
                refuse("write the command after \"command\".");
            if (/[\r\n]/.test(wanted.text))
                refuse("a command must be in one line.");
            next.command = wanted.text;
        } else if (wanted.type === "vtnc") {
            const parts = /^(open|close|toggle)\s+([\s\S]+)$/.exec(wanted.text);
            const openable = ["settings"].concat(groups());
            if (!parts || !openable.includes(parts[2]))
                refuse("write vtnc open, close or toggle and one of: " + openable.join(", "));
            next.verb = parts[1];
            next.group = parts[2];
        } else {
            const found = app(wanted.text);
            Object.assign(next, { id: found.id, name: found.name, command: [...found.command], directory: found.workingDirectory });
            // A terminal app needs one: the same default as the launcher.
            next.terminal = found.runInTerminal ? current?.terminal || "kitty" : "";
        }
        return next;
    }

    // Refuses the key of a "needed" keybind and says what else uses it.
    function checkKey(found, id) {
        const text = keyText(found);
        const needed = Keybinds.owner(store.managed, found, id);
        if (needed)
            refuse(text + " is reserved for \"" + Keybinds.describe(needed.action) + "\" (keybind/" + needed.id + "). Choose another key.");
        for (const other of matches(found)) {
            if (other.id === id)
                continue;
            if (other.level === "config") {
                notes.push(text + " is already used in your Hyprland config (" + other.what
                    + (other.description === "" ? "" : ", " + show(other.description)) + "): vtnc takes its place. " + (store.outdated
                    ? "If that keybind is from your custom folder, both fire, because the integration is outdated."
                    : "If that keybind is from your custom folder, it is the one that stays."));
            } else if (!(other.level === "free" && Keybinds.owner(store.managed, Keybinds.combo(other), other.id))) {
                notes.push(text + " is also used by " + nameOf(other) + " (" + title(other) + "): both will fire.");
            }
        }
    }

    function listEntries() {
        entries = store.managed.concat(Keybinds.external(binds, store.data.notes ?? []));
    }

    // What to say about the keybinds.lua just applied, or tried to.
    function applyNotes() {
        if (store.luaCopy !== "")
            notes.push("the keybinds.lua that was there hadn't been generated by vtnc: a copy was kept next to it, as " + store.luaCopy + ".");
    }

    function save(next) {
        const saved = store.write(JSON.stringify(next, null, 2) + "\n", next);
        if (!saved)
            refuse("couldn't save " + store.path + ". " + store.saveError);
        hypr = hypr || (store.installed ? "saved" : "");
        if (store.oldCopy !== "")
            notes.push("keybinds.json was in an old format; the old file is kept as " + store.oldCopy + ".");
        applyNotes();
        if (!store.installed)
            notes.push("the Hyprland integration isn't installed (" + store.hyprDirectory + "): saved, but the keybinds don't work.");
    }

    function edit(entry, changes) {
        const next = Keybinds.edit(store.data, store.project, entry, changes);
        if (!next)
            refuse("this keybind can't be changed that way.");
        save(next);
    }

    // What the level of a keybind doesn't let change.
    function fixed(entry, name, option) {
        if (entry.level === "needed")
            refuse(name + " is part of vtnc: it can't be changed or removed.");
        if (entry.level === "recommended" && option !== "key")
            refuse(name + " is part of vtnc: only its key can be changed.");
        if (entry.level === "config" && option !== "description")
            refuse(name + " comes from your Hyprland config: vtnc only changes its description.");
    }

    // What a description goes back to: for a keybind of the Hyprland config, the
    // one Hyprland has.
    function standardDescription(entry) {
        if (entry.level !== "config")
            return "";
        return Keybinds.external(binds, []).find(found => found.id === entry.id).description;
    }

    function set(entry, name, option, words) {
        fixed(entry, name, option);
        const text = words.join(" ");
        const before = valueOf(entry, option);
        const already = name + " " + option + ": already " + show(before);
        const done = after => name + " " + option + ": " + show(before) + " -> " + show(after);
        if (option === "key") {
            const found = newKey(text);
            const now = comboOf(entry);
            if (!entry.ignored && now && now.mask === found.mask && now.key.toLowerCase() === found.key.toLowerCase())
                return already;
            checkKey(found, entry.id);
            edit(entry, { mods: found.mods, key: found.key });
            return done(keyText(found));
        }
        if (option === "action") {
            const wanted = splitAction(words);
            // What "get" answers is taken back.
            if (wanted.type + " " + wanted.text === before)
                return already;
            const next = action(wanted, entry.action);
            if (JSON.stringify(next) === JSON.stringify(entry.action))
                return already;
            edit(entry, { action: next });
            return done(actionText(next));
        }
        if (option === "description") {
            if (/[\r\n]/.test(text))
                refuse("a description must be in one line.");
            const standard = standardDescription(entry);
            // Clearing what is Hyprland's own leaves it there.
            if (text === before || (text === "" && before === standard)) {
                if (text !== before)
                    notes.push("that description comes from your Hyprland config and can't be cleared here.");
                return already;
            }
            edit(entry, { description: text });
            const now = text === "" ? standard : text;
            if (now !== text)
                notes.push("back to the description of your Hyprland config, which can't be cleared here.");
            return done(now);
        }
        if (text !== "true" && text !== "false")
            refuse("\"" + option + "\" must be true or false.");
        if (text === before)
            return already;
        if (option === "repeat" && text === "true" && Keybinds.LONE.test(String(entry.key)))
            refuse("\"repeat\" doesn't apply to a tap on a modifier.");
        edit(entry, { [options.find(found => found.key === option).field]: text === "true" });
        return done(text);
    }

    function reset(entry, name, option) {
        const already = name + " " + option + ": already the default";
        if (option === "key" && entry.level === "recommended") {
            const own = store.project.find(found => found.id === entry.id);
            if (!entry.changed && !entry.ignored)
                return already + " (" + keyText(entry) + ")";
            checkKey(Keybinds.combo(own), entry.id);
            edit(entry, { mods: own.mods, key: own.key });
            return name + " key: " + show(keyText(entry)) + " -> " + keyText(own);
        }
        // What vtnc's keybinds don't let change is at its default.
        if (entry.level === "needed" || entry.level === "recommended")
            return already;
        fixed(entry, name, option);
        if (option === "key" || option === "action")
            refuse("\"" + option + "\" of " + name + " has no default: change it with set, or remove the keybind.");
        const before = valueOf(entry, option);
        const standard = option === "description" ? standardDescription(entry) : "false";
        if (before === standard)
            return already + " (" + show(standard) + ")";
        const field = options.find(found => found.key === option).field ?? option;
        edit(entry, { [field]: option === "description" ? "" : false });
        return name + " " + option + ": " + show(before) + " -> " + show(standard);
    }

    function add(item, words) {
        const found = newKey(item.slice("keybind/".length));
        checkKey(found, "");
        const next = action(splitAction(words), {});
        const does = JSON.stringify(Keybinds.run(next));
        const equal = store.managed.find(entry => {
            const theirs = Keybinds.combo(entry);
            return theirs !== null && theirs.mask === found.mask
                && (preferred(theirs.key) ?? theirs.key).toLowerCase() === found.key.toLowerCase()
                && JSON.stringify(Keybinds.run(entry.action)) === does;
        });
        if (equal) {
            notes = [];
            return addedName(entries.find(entry => entry.id === equal.id)) + ": already exists";
        }
        const data = JSON.parse(JSON.stringify(store.data));
        data.binds.push({ mods: found.mods, key: found.key, action: next });
        save(data);
        listEntries();
        const added = entries.find(entry => entry.id === "free:" + (data.binds.length - 1));
        return addedName(added) + ": added (" + show(Keybinds.describe(next)) + ")";
    }

    // The name of an added keybind. A key that is a number doesn't name it.
    function addedName(entry) {
        const name = nameOf(entry);
        if (/^\d+$/.test(keyText(entry)) && entry.level === "free")
            notes.push("a number after \"keybind/\" is a position in \"vtnc get keybind\", not the key "
                + keyText(entry) + ": this keybind is " + name + ".");
        return name;
    }

    function remove(entry, name) {
        if (entry.level === "config")
            refuse(name + " comes from your Hyprland config: vtnc doesn't remove it.");
        if (entry.level !== "free")
            refuse(name + " is part of vtnc: it can't be removed.");
        const what = title(entry);
        edit(entry, null);
        return name + ": removed (" + what + ")";
    }

    function answer() {
        const args = request.args;
        const item = args[0];
        if (request.verb === "get") {
            if (item === "keybind") {
                if (args.length > 1)
                    refuse("name a keybind, as keybind/<key>. See them with: vtnc get keybind");
                return list();
            }
            const entry = find(item);
            if (args.length === 1)
                return table(optionsOf(entry).map(option => [option.key, show(valueOf(entry, option.key)), option.help]));
        }
        if (item === "keybind")
            refuse("name a keybind, as keybind/<key>. See them with: vtnc get keybind");
        if (request.verb === "add")
            return add(item, args.slice(1));
        const entry = find(item);
        if (request.verb === "remove")
            return remove(entry, item);
        const option = args[1];
        const offered = optionsOf(entry).map(found => found.key);
        if (!options.some(found => found.key === option))
            refuse(item + " has no option \"" + option + "\". Options: " + offered.join(", "));
        if (request.verb === "get") {
            if (!offered.includes(option))
                refuse("Hyprland doesn't tell \"" + option + "\" of its keybinds. Options: " + offered.join(", "));
            return valueOf(entry, option);
        }
        return request.verb === "set" ? set(entry, item, option, args.slice(2)) : reset(entry, item, option);
    }

    // Returns { out, notes, hypr, failed }. Throws { refusal } or, to be asked
    // again, { wait }. "failed": keybinds.json is right but keybinds.lua isn't.
    function run(incoming) {
        request = incoming;
        notes = [];
        hypr = "";
        binds = null;
        // "binds" is a file with what hyprctl answered; "": no answer.
        let unreadable = "";
        if (request.binds !== "") {
            try {
                binds = JSON.parse(read(request.binds));
            } catch (failure) {}
            if (!Array.isArray(binds)) {
                binds = null;
                unreadable = "couldn't read the keybinds of your Hyprland config: hyprctl's answer isn't a valid list.";
            }
        }
        try {
            store = storeType.createObject(root, { directory: request.directory });
            store.sync();
            if (store.error !== "")
                refuse("there is a problem in " + store.path + ", nothing was changed. " + store.error);
            listEntries();
            const out = answer();
            // A change asked again, or after one that stopped halfway: keybinds.lua
            // may still not have the list.
            if (request.verb !== "get" && hypr === "" && store.installed && !store.applied) {
                store.apply();
                applyNotes();
            }
            if (unreadable !== "")
                notes.push(unreadable);
            const failed = request.verb !== "get" && store.applyError !== "";
            return { out: out, notes: notes, hypr: hypr, failed: failed ? notApplied(out) : "" };
        } catch (error) {
            if (error.refusal !== undefined && unreadable !== "")
                error.refusal += "\nvtnc: " + unreadable;
            throw error;
        } finally {
            entries = [];
            store?.destroy();
            store = null;
        }
    }

    function notApplied(out) {
        return out + "\nvtnc: that is what keybinds.json has, but Hyprland doesn't have it. " + store.applyError + "\nvtnc: fix that, then "
            + (request.verb === "remove"
                // Repeated, a "remove" by position would take another one.
                ? "don't repeat the remove: run \"vtnc reset keybind/settings key\", which changes nothing and applies the list."
                : "run the same command again.");
    }
}
