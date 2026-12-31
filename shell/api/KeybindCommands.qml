import QtQuick
import Quickshell
import Quickshell.Io
import "common"
import "common/Keybinds.js" as Keybinds

// get, set, reset, add and remove of keybinds, written "keybind/<name>", and of
// the ready-made sets of them, "ready-keybinds/<name>". What a keybind may do is
// decided by Keybinds.js, and the files by KeybindFile, as in the settings window.
// Hyprland is bin/vtnc's: it says what is bound there ("binds", a file) and, after
// a change, is told what to do by "hypr".
Scope {
    id: root

    readonly property var options: [
        { key: "key", help: "The key, such as SUPER+W." },
        { key: "action", help: "app <name>, vtnc open|close|toggle <group>, hyprland <action> [value] or command <command>." },
        { key: "terminal", help: "The terminal the app runs in, such as kitty or foot." },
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

    // A key to be written: by the preferred name of xkbcommon. Refused if
    // xkbcommon doesn't know it (not checked without its list of names).
    function newKey(text) {
        const found = Keybinds.parseKey(text);
        if (!found)
            refuse("\"" + text + "\" isn't a key. Write it as SUPER+SHIFT+W; modifiers: SUPER, CTRL, ALT and SHIFT; \"+\" is \"plus\".");
        if (/^[a-z]$/i.test(found.key)) {
            found.key = found.key.toUpperCase();
        } else if (!Keybinds.LONE.test(found.key) && !/^(code:\d+|mouse_(up|down|left|right))$/.test(found.key)) {
            const known = Keybinds.preferred(found.key, store.keysyms());
            if (known === undefined && store.keysyms() !== "")
                refuse("there is no key \"" + found.key + "\"." + (Keybinds.modifier(found.key)
                    ? " For a tap on a modifier write SUPER_L, Control_L, Alt_L or Shift_L." : ""));
            found.key = known ?? found.key;
        }
        return found;
    }

    function matches(found) {
        return Keybinds.matches(found, entries, store.keysyms());
    }

    function nameOf(entry) {
        return Keybinds.nameOf(entry, entries, store.keysyms());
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
        const wanted = Keybinds.parseKey(which);
        const found = wanted ? Keybinds.byKey(wanted, entries, store.keysyms()) : null;
        if (found)
            return found;
        const all = wanted ? matches(wanted) : [];
        if (all.length === 0)
            refuse("there is no keybind \"" + item + "\"." + see);
        refuse(all.length + " keybinds use " + which + "; use the id or the position: "
            + all.map(entry => nameOf(entry) + " (" + title(entry) + ")").join(", "));
    }

    // A note about something the settings window already asked about or shows.
    function remark(text) {
        if (!request.window)
            notes.push(text);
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
        if (action.type === "vtnc" || action.type === "hyprland")
            return Keybinds.actionWords(action).join(" ");
        return "command " + action.command;
    }

    function valueOf(entry, option) {
        if (option === "key")
            return Keybinds.keyText(entry);
        if (option === "action")
            return entry.level === "config" ? entry.what : actionText(entry.action);
        if (option === "terminal")
            return entry.action.terminal;
        if (option === "description")
            return String(entry.description ?? "");
        return String(entry[options.find(found => found.key === option).field] === true);
    }

    // Of the Hyprland config, only what Hyprland tells.
    function optionsOf(entry) {
        const offered = hasTerminal(entry) ? options : options.filter(option => option.key !== "terminal");
        return entry.level === "config" ? offered.slice(0, 3) : offered;
    }

    // Whether the keybind opens an app in a terminal, as the window shows it.
    function hasTerminal(entry) {
        return entry.level !== "config" && entry.action?.type === "app"
            && typeof entry.action.terminal === "string" && entry.action.terminal !== "";
    }

    function needsTerminal(entry, name) {
        if (!hasTerminal(entry))
            refuse("\"terminal\" doesn't apply to " + name + ": its action isn't an app that runs in a terminal.");
    }

    function list() {
        return table(entries.map(entry => {
            const action = entry.level === "config"
                ? entry.what + (entry.description === "" ? "" : " (" + entry.description + ")")
                : actionText(entry.action) || "no action";
            return [nameOf(entry), Keybinds.keyText(entry) || "no key", entry.level === "config" ? "hyprland config" : entry.level,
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
        if (type !== "app" && type !== "vtnc" && type !== "hyprland")
            refuse("an action is \"app <name>\", \"vtnc open|close|toggle <group>\", \"hyprland <action> [value]\" or \"command <command>\".");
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
        } else if (wanted.type === "hyprland") {
            const parsed = Keybinds.parseDispatch(wanted.text);
            if (parsed.error)
                refuse(parsed.error);
            delete next.value;
            Object.assign(next, parsed);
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
        const text = Keybinds.keyText(found);
        const needed = Keybinds.owner(store.managed, found, id);
        if (needed)
            refuse(text + " is reserved for \"" + Keybinds.describe(needed.action) + "\" (keybind/" + needed.id + "). Choose another key.");
        for (const other of matches(found)) {
            if (other.id === id)
                continue;
            if (other.level === "config") {
                remark(text + " is already used in your Hyprland config (" + other.what
                    + (other.description === "" ? "" : ", " + show(other.description)) + "): vtnc takes its place. " + (store.outdated
                    ? "If that keybind is from your custom folder, both fire, because the integration is outdated."
                    : "If that keybind is from your custom folder, it is the one that stays."));
            } else if (!(other.level === "free" && Keybinds.owner(store.managed, Keybinds.combo(other), other.id))) {
                remark(text + " is also used by " + nameOf(other) + " (" + title(other) + "): both will fire.");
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

    function save(next, text) {
        const saved = store.write(text ?? JSON.stringify(next, null, 2) + "\n", next);
        if (!saved)
            refuse("couldn't save " + store.path + ". " + store.saveError);
        hypr = hypr || (store.installed ? "saved" : "");
        applyNotes();
        if (!store.installed)
            remark("the Hyprland integration isn't installed (" + store.hyprDirectory + "): saved, but the keybinds don't work.");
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
        if (option === "terminal")
            needsTerminal(entry, name);
        const text = words.join(" ");
        const before = valueOf(entry, option);
        const already = name + " " + option + ": already " + show(before);
        const done = after => name + " " + option + ": " + show(before) + " -> " + show(after);
        if (option === "key") {
            const found = newKey(text);
            const now = Keybinds.comboOf(entry);
            if (!entry.ignored && now && now.mask === found.mask && now.key.toLowerCase() === found.key.toLowerCase())
                return already;
            checkKey(found, entry.id);
            edit(entry, { mods: found.mods, key: found.key });
            return done(Keybinds.keyText(found));
        }
        if (option === "terminal") {
            if (text.trim() === "" || /[\r\n]/.test(text))
                refuse("write the terminal, such as kitty, in one line.");
            if (text === before)
                return already;
            edit(entry, { action: Object.assign({}, entry.action, { terminal: text }) });
            return done(text);
        }
        if (option === "action") {
            const wanted = splitAction(words);
            // What "get" answers is taken back.
            const same = wanted.type + " " + wanted.text === before;
            if (same && wanted.type !== "app")
                return already;
            let next;
            try {
                // The same app again takes what its .desktop file has now.
                next = action(wanted, entry.action);
            } catch (error) {
                // One that isn't installed any more, or without an id, stays.
                if (same && !error.wait)
                    return already;
                throw error;
            }
            if (JSON.stringify(next) === JSON.stringify(entry.action))
                return already;
            edit(entry, { action: next });
            return same ? name + " action: " + before + " (updated from its .desktop file)" : done(actionText(next));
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
                return already + " (" + Keybinds.keyText(entry) + ")";
            checkKey(Keybinds.combo(own), entry.id);
            edit(entry, { mods: own.mods, key: own.key });
            return name + " key: " + show(Keybinds.keyText(entry)) + " -> " + Keybinds.keyText(own);
        }
        // What vtnc's keybinds don't let change is at its default.
        if (entry.level === "needed" || entry.level === "recommended")
            return already;
        fixed(entry, name, option);
        if (option === "terminal") {
            needsTerminal(entry, name);
            // The same default as when the app is chosen.
            return entry.action.terminal === "kitty" ? already + " (kitty)" : set(entry, name, option, ["kitty"]);
        }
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
                && (Keybinds.preferred(theirs.key, store.keysyms()) ?? theirs.key).toLowerCase() === found.key.toLowerCase()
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
        if (/^\d+$/.test(Keybinds.keyText(entry)) && entry.level === "free")
            remark("a number after \"keybind/\" is a position in \"vtnc get keybind\", not the key "
                + Keybinds.keyText(entry) + ": this keybind is " + name + ".");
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

    function stateOf(states) {
        const there = states.filter(found => found.present.length > 0).length;
        return there === 0 ? "not added" : there === states.length ? "added" : "partly added (" + there + " of " + states.length + ")";
    }

    // Who has the key of a keybind of a set that isn't there yet.
    function takenBy(found) {
        return found.taken.map(entry => nameOf(entry) + " (" + title(entry) + ")").join(", ");
    }

    function theirs(found) {
        return found.config.map(entry => entry.what + (entry.description === "" ? "" : ", " + show(entry.description))).join("; ");
    }

    function missing(set) {
        const absent = String(request.missing ?? "").split(" ");
        return (set.needs ?? []).filter(program => absent.includes(program));
    }

    // "ready-keybinds": the sets, one of them, or adding and removing one, saved at once.
    function ready(item) {
        const see = " See them with: vtnc get ready-keybinds";
        if (store.setsError !== "")
            refuse(store.setsError + " Your keybinds keep working.");
        if (request.verb === "get" && request.args.length > 1)
            refuse(item === "ready-keybinds" ? "name a set, as ready-keybinds/<name>." + see
                : "a set has no options: run vtnc get " + item);
        if (item === "ready-keybinds") {
            if (request.verb !== "get")
                refuse("name a set, as ready-keybinds/<name>." + see);
            return table(store.sets.map(set => [set.name, stateOf(Keybinds.readyState(set, entries, store.keysyms())), set.description]));
        }
        const set = store.sets.find(found => "ready-keybinds/" + found.name === item);
        if (!set)
            refuse("there is no set \"" + item + "\"." + see);
        const states = Keybinds.readyState(set, entries, store.keysyms());
        const absent = missing(set);
        // Said once: a keybind of "custom" looks like the rest of the config.
        const custom = store.outdated
            ? " Those from your custom folder fire too, because the integration is outdated."
            : " Those from your custom folder stay.";
        const warning = absent.join(", ") + " wasn't found: keybinds that need it won't work until it is installed.";
        if (request.verb === "get") {
            if (absent.length > 0)
                notes.push(warning);
            if (states.some(found => found.present.length === 0 && found.taken.length === 0 && found.config.length > 0))
                notes.push("vtnc takes the place of the keys of your Hyprland config." + custom);
            return item + ": " + set.description + " (" + stateOf(states) + ")\n" + table(states.map(found => {
                const status = found.exact.length > 0 ? "added"
                    : found.present.length > 0 ? "there, as you have it"
                    : found.taken.length > 0 ? "key used by " + takenBy(found) + ": skipped when adding"
                    : found.config.length > 0 ? "key used in your Hyprland config (" + theirs(found) + "): vtnc takes its place"
                    : "not added";
                return [Keybinds.keyText(found.bind), Keybinds.describe(found.bind.action), status];
            }));
        }
        const remove = request.verb === "remove";
        const change = Keybinds.readyChange(store.data, store.project, set, remove, store.keysyms());
        const amount = change.count + (change.count === 1 ? " keybind" : " keybinds");
        if (!remove) {
            const free = states.filter(found => found.present.length === 0);
            for (const found of free.filter(one => one.taken.length > 0))
                remark(Keybinds.keyText(found.bind) + " is used by " + takenBy(found) + ": skipped.");
            const used = free.filter(found => found.taken.length === 0 && found.config.length > 0).length;
            if (used > 0)
                remark((used === 1 ? "1 of its keys was used in your Hyprland config: vtnc takes its place."
                    : used + " of its keys were used in your Hyprland config: vtnc takes their place.") + custom);
            if (absent.length > 0)
                remark(warning);
        }
        if (change.count === 0)
            return item + ": " + (remove ? "nothing to remove"
                : states.every(found => found.present.length > 0) ? "nothing to add, already added"
                : "nothing to add, the missing keys are used by other keybinds");
        save(change.data);
        return item + ": " + (remove ? "removed " : "added ") + amount;
    }

    // "set --restore keybind": the whole keybinds.json, as it is.
    function restore() {
        const text = read(request.list);
        let next = null;
        try {
            next = JSON.parse(text);
        } catch (failure) {
            refuse("that isn't a keybind list, nothing was changed. Invalid JSON: " + failure.message);
        }
        const problem = Keybinds.problem(next);
        if (problem !== "")
            refuse("that isn't a keybind list, nothing was changed. " + problem);
        // keybinds.lua may still be behind: "run" applies it.
        if (text === store.goodText)
            return "keybind: already that list";
        save(next, text);
        return "keybind: the list was put back";
    }

    function answer() {
        if (request.list !== undefined && request.list !== "")
            return restore();
        const args = request.args;
        const item = args[0];
        if (/^ready-keybinds(\/|$)/.test(item))
            return ready(item);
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
            if (option === "terminal")
                needsTerminal(entry, item);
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
                remark(unreadable);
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
        // The window shows what is wrong and has "Apply now".
        if (request.window)
            return store.applyError;
        return out + "\nvtnc: that is what keybinds.json has, but Hyprland doesn't have it. " + store.applyError + "\nvtnc: fix that, then "
            + (request.verb === "remove" && /^keybind\//.test(request.args[0])
                // Repeated, a "remove" by position would take another one.
                ? "don't repeat the remove: run \"vtnc reset keybind/settings key\", which changes nothing and applies the list."
                : "run the same command again.");
    }
}
