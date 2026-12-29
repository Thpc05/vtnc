import QtQuick
import Quickshell
import Quickshell.Io

// The only one that decides which group each island shows and keeps the state of
// the groups. It knows names, states and rules; not pixels or widgets.
//
// Each island has { active, hidden }, with { name, id } entries:
//   active  the group on screen;
//   hidden  the invisible ones the island will go back to (the last is next);
//   whoever is in neither one is dead.
// A group with "autoOpen": true opens by itself: while one of its widgets wants
// to show up, it stays on top of "active", which doesn't change. It takes no
// commands. The defaultGroup (id 0) never dies and doesn't go into "hidden". A
// group that is reborn gets a new id. An entry is the same only with the same
// name and id: the default is always 0 and the "autoOpen" ones, -1.
Scope {
    id: root

    required property var config // { islands, groups }, from the description

    property var islands: [] // [{ name, options, group }]
    property var groups: ({}) // name -> description
    // name -> island. Also keeps the removed ones, which still read their entry
    // while they are destroyed.
    property var known: ({})

    property var states: ({})
    property var present: ({}) // islands that are on screen
    property int lastId: 0
    // "settings" is reserved: it opens the settings window, not a group. The manager
    // doesn't know it: it only asks, through "isOpen", open() (returns "ok" or the error) and close().
    readonly property string settingsName: "settings"
    required property var settings
    // The "autoOpen" ones that want to show up, per island; the last one is on top.
    property var wanted: ({})

    function has(object, key) {
        return Object.prototype.hasOwnProperty.call(object, key);
    }

    function defaultEntry(island) {
        return { name: island.options.defaultGroup, id: 0 };
    }

    function stateOf(island) {
        return has(states, island.name) ? states[island.name] : { active: defaultEntry(island), hidden: [] };
    }

    function setState(islandName, state) {
        const next = Object.assign({}, states);
        if (state)
            next[islandName] = state;
        else
            delete next[islandName];
        states = next;
    }

    // The "autoOpen" groups of an island, alive from the start. Negative ids.
    function autoEntries(island) {
        return Object.keys(groups).filter(name => {
            const group = groups[name];
            return group?.autoOpen === true && group.homeIsland === island.name && Array.isArray(group.widgets)
                && name !== island.options.defaultGroup;
        }).map(name => ({ name: name, id: -1 }));
    }

    // A new window starts with no requests: its widgets haven't asked yet.
    function dropWanted(islandName) {
        const next = Object.assign({}, wanted);
        delete next[islandName];
        wanted = next;
    }

    function setWanted(island, name, value) {
        const names = (wanted[island.name] ?? []).filter(other => other !== name);
        if (value)
            names.push(name);
        const next = Object.assign({}, wanted);
        next[island.name] = names;
        wanted = next;
    }

    // What the island shows: "active" is on screen; "current" is what the
    // commands opened (keeps the keyboard even when covered); "hidden" are waiting.
    function viewOf(island) {
        const state = stateOf(island);
        const names = wanted[island.name] ?? [];
        const top = autoEntries(island).find(entry => entry.name === names[names.length - 1]);
        if (!top)
            return { active: state.active, current: state.active, hidden: state.hidden };
        return { active: top, current: state.active, hidden: state.hidden.concat([state.active]) };
    }

    // An island off screen loses what it had open.
    function setPresent(islandName, value) {
        present[islandName] = value;
        if (!value) {
            setState(islandName, null);
            dropWanted(islandName);
        }
    }

    // Returns { island, group } or { error }.
    function resolve(name) {
        if (!has(groups, name))
            return { error: "group \"" + name + "\" doesn't exist." };
        const group = groups[name];
        if (!group || !Array.isArray(group.widgets))
            return { error: "group \"" + name + "\" has no \"widgets\" list." };
        if (group.autoOpen === true)
            return { error: "group \"" + name + "\" opens by itself (\"autoOpen\") and takes no commands." };
        const home = group.homeIsland;
        if (typeof home !== "string" || home === "")
            return { error: "group \"" + name + "\" has no \"homeIsland\"." };
        const island = islands.find(entry => entry.name === home);
        if (!island)
            return { error: "island \"" + home + "\", of group \"" + name + "\", doesn't exist." };
        if (!has(present, home) || !present[home])
            return { error: "island \"" + home + "\" isn't on screen." };
        return { island: island, group: group };
    }

    // open, close and toggle return "ok" or the error message.
    function open(name) {
        if (name === settingsName)
            return settings.open();
        const found = resolve(name);
        if (found.error)
            return found.error;
        const state = stateOf(found.island);
        if (state.active.name === name)
            return "ok";

        const index = state.hidden.findIndex(entry => entry.name === name);
        let next;
        if (name === found.island.options.defaultGroup) {
            next = { active: defaultEntry(found.island), hidden: [] };
        } else if (index >= 0) {
            // Comes back as it was; what was on top dies.
            next = { active: state.hidden[index], hidden: state.hidden.slice(0, index) };
        } else {
            // "previous": the current one waits. "default": all die but the default.
            const keep = found.group.onClose === "previous" && state.active.id !== 0;
            lastId += 1;
            next = { active: { name: name, id: lastId }, hidden: keep ? state.hidden.concat([state.active]) : [] };
        }
        setState(found.island.name, next);
        return "ok";
    }

    function close(name) {
        if (name === settingsName) {
            if (!settings.isOpen)
                return "the settings window isn't open.";
            settings.close();
            return "ok";
        }
        const found = resolve(name);
        if (found.error)
            return found.error;
        if (name === found.island.options.defaultGroup)
            return "group \"" + name + "\" is the default of island \"" + found.island.name + "\" and can't be closed.";
        const state = stateOf(found.island);
        if (state.active.name !== name)
            return "group \"" + name + "\" isn't open.";
        const hidden = state.hidden;
        setState(found.island.name, hidden.length > 0
            ? { active: hidden[hidden.length - 1], hidden: hidden.slice(0, -1) }
            : { active: defaultEntry(found.island), hidden: [] });
        return "ok";
    }

    // Request from the group itself (the island's "id" entry). Only the "active"
    // one that isn't the default can close itself.
    function closeFrom(island, id) {
        const active = stateOf(island).active;
        if (id !== 0 && active.id === id)
            close(active.name);
    }

    function toggle(name) {
        if (name === settingsName)
            return settings.isOpen ? close(name) : open(name);
        const found = resolve(name);
        if (found.error)
            return found.error;
        return stateOf(found.island).active.name === name ? close(name) : open(name);
    }

    // Whether an open or waiting group is still valid after the description changes.
    function isValid(name, island, groups) {
        const group = has(groups, name) ? groups[name] : null;
        return Array.isArray(group?.widgets) && group.autoOpen !== true && group.homeIsland === island.name
            && name !== island.options.defaultGroup;
    }

    // Puts the new description in effect. What was open stays, if still valid;
    // what stopped being valid closes as in "close".
    function apply() {
        const next = config;
        const nextKnown = Object.assign({}, known);
        const nextStates = {};
        for (const island of next.islands) {
            nextKnown[island.name] = island;
            // Whoever became the default is already what the island shows without state.
            const state = has(states, island.name) ? states[island.name] : null;
            if (state && state.active.id !== 0 && state.active.name !== island.options.defaultGroup) {
                const hidden = state.hidden.filter(entry => isValid(entry.name, island, next.groups));
                const active = isValid(state.active.name, island, next.groups) ? state.active : hidden.pop();
                if (active)
                    nextStates[island.name] = { active: active, hidden: hidden };
            }
        }

        states = nextStates;
        groups = next.groups;
        known = nextKnown; // before "islands": the new island reads its entry
        islands = next.islands;

        // Only those that are still "autoOpen" in the island keep asking. Last: a
        // rebuilt "autoOpen" already withdrew its own request on getting the new group.
        const nextWanted = {};
        for (const island of islands) {
            const autos = autoEntries(island).map(entry => entry.name);
            nextWanted[island.name] = (wanted[island.name] ?? []).filter(name => autos.includes(name));
        }
        wanted = nextWanted;
    }

    onConfigChanged: apply()
    Component.onCompleted: apply()

    // Receives the commands from bin/vtnc.
    IpcHandler {
        target: "vtnc"

        function open(group: string): string {
            return root.open(group);
        }

        function close(group: string): string {
            return root.close(group);
        }

        function toggle(group: string): string {
            return root.toggle(group);
        }
    }
}
