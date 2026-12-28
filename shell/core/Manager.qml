import QtQuick
import Quickshell
import Quickshell.Io

// O único que decide qual group cada island mostra e que guarda o estado dos
// groups. Conhece nomes, estados e regras; não conhece pixels nem widgets.
//
// Cada island tem { active, hidden }, com entradas { name, id }:
//   active  o group na tela;
//   hidden  os invisible para os quais a island vai voltar (o último é o próximo);
//   quem não está em nenhum dos dois está dead.
// O defaultGroup (id 0) nunca morre e não entra em "hidden". Um group que
// renasce ganha um id novo.
Scope {
    id: root

    required property var islands // [{ name, options, group }]
    required property var groups // nome -> descrição

    property var states: ({})
    property var present: ({}) // islands que estão na tela
    property int lastId: 0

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

    // Uma island fora da tela perde o que tinha aberto.
    function setPresent(islandName, value) {
        present[islandName] = value;
        if (!value)
            setState(islandName, null);
    }

    // Devolve { island, group } ou { error }.
    function resolve(name) {
        if (!has(groups, name))
            return { error: "o group \"" + name + "\" não existe." };
        const group = groups[name];
        if (!group || !Array.isArray(group.widgets))
            return { error: "o group \"" + name + "\" não tem a lista \"widgets\"." };
        const home = group.homeIsland;
        if (typeof home !== "string" || home === "")
            return { error: "o group \"" + name + "\" não tem \"homeIsland\"." };
        const island = islands.find(entry => entry.name === home);
        if (!island)
            return { error: "a island \"" + home + "\", do group \"" + name + "\", não existe." };
        if (!has(present, home) || !present[home])
            return { error: "a island \"" + home + "\" não está na tela." };
        return { island: island, group: group };
    }

    // open, close e toggle devolvem "ok" ou a mensagem de erro.
    function open(name) {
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
            // Volta como estava; o que estava por cima morre.
            next = { active: state.hidden[index], hidden: state.hidden.slice(0, index) };
        } else {
            // "previous": o atual espera. "default": morre tudo menos o default.
            const keep = found.group.onClose === "previous" && state.active.id !== 0;
            lastId += 1;
            next = { active: { name: name, id: lastId }, hidden: keep ? state.hidden.concat([state.active]) : [] };
        }
        setState(found.island.name, next);
        return "ok";
    }

    function close(name) {
        const found = resolve(name);
        if (found.error)
            return found.error;
        if (name === found.island.options.defaultGroup)
            return "o group \"" + name + "\" é o padrão da island \"" + found.island.name + "\" e não pode ser fechado.";
        const state = stateOf(found.island);
        if (state.active.name !== name)
            return "o group \"" + name + "\" não está aberto.";
        const hidden = state.hidden;
        setState(found.island.name, hidden.length > 0
            ? { active: hidden[hidden.length - 1], hidden: hidden.slice(0, -1) }
            : { active: defaultEntry(found.island), hidden: [] });
        return "ok";
    }

    // Pedido vindo do próprio group (entrada "id" da island). Só o "active"
    // que não é o padrão pode se fechar.
    function closeFrom(island, id) {
        const active = stateOf(island).active;
        if (id !== 0 && active.id === id)
            close(active.name);
    }

    function toggle(name) {
        const found = resolve(name);
        if (found.error)
            return found.error;
        return stateOf(found.island).active.name === name ? close(name) : open(name);
    }

    // A descrição pode chegar depois de o manager nascer.
    onGroupsChanged: {
        for (const name in groups) {
            const onClose = groups[name]?.onClose;
            if (onClose !== undefined && onClose !== "default" && onClose !== "previous")
                console.warn("vtnc: group \"" + name + "\": \"onClose\" deve ser \"default\" ou \"previous\", usando \"default\".");
        }
    }

    // Recebe os comandos de bin/vtnc.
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
