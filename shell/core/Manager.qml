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
// Um group com "autoOpen": true abre sozinho: enquanto um widget dele quer
// aparecer, ele fica por cima do "active", que não muda. Não aceita comandos.
// O defaultGroup (id 0) nunca morre e não entra em "hidden". Um group que
// renasce ganha um id novo. Uma entrada é a mesma só com o mesmo nome e id: o
// padrão é sempre 0 e os "autoOpen", -1.
Scope {
    id: root

    required property var config // { islands, groups }, da descrição

    property var islands: [] // [{ name, options, group }]
    property var groups: ({}) // nome -> descrição
    // nome -> island. Guarda também as removidas, que ainda leem a sua entrada
    // enquanto são destruídas.
    property var known: ({})

    property var states: ({})
    property var present: ({}) // islands que estão na tela
    property int lastId: 0
    // "settings" é reservado: abre a janela de settings, não um group. O manager
    // não a conhece: só pede, por "isOpen", open() (devolve "ok" ou o erro) e close().
    readonly property string settingsName: "settings"
    required property var settings
    // Os "autoOpen" que querem aparecer, por island; o último fica por cima.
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

    // Os "autoOpen" de uma island, vivos desde o início. Ids negativos.
    function autoEntries(island) {
        return Object.keys(groups).filter(name => {
            const group = groups[name];
            return group?.autoOpen === true && group.homeIsland === island.name && Array.isArray(group.widgets)
                && name !== island.options.defaultGroup;
        }).map(name => ({ name: name, id: -1 }));
    }

    // Uma janela nova começa sem pedidos: os widgets dela ainda não pediram.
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

    // O que a island mostra: "active" está na tela; "current" é o que os
    // comandos abriram (fica com o teclado mesmo coberto); "hidden" esperam.
    function viewOf(island) {
        const state = stateOf(island);
        const names = wanted[island.name] ?? [];
        const top = autoEntries(island).find(entry => entry.name === names[names.length - 1]);
        if (!top)
            return { active: state.active, current: state.active, hidden: state.hidden };
        return { active: top, current: state.active, hidden: state.hidden.concat([state.active]) };
    }

    // Uma island fora da tela perde o que tinha aberto.
    function setPresent(islandName, value) {
        present[islandName] = value;
        if (!value) {
            setState(islandName, null);
            dropWanted(islandName);
        }
    }

    // Devolve { island, group } ou { error }.
    function resolve(name) {
        if (!has(groups, name))
            return { error: "o group \"" + name + "\" não existe." };
        const group = groups[name];
        if (!group || !Array.isArray(group.widgets))
            return { error: "o group \"" + name + "\" não tem a lista \"widgets\"." };
        if (group.autoOpen === true)
            return { error: "o group \"" + name + "\" abre sozinho (\"autoOpen\") e não aceita comandos." };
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
        if (name === settingsName) {
            if (!settings.isOpen)
                return "a janela de settings não está aberta.";
            settings.close();
            return "ok";
        }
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
        if (name === settingsName)
            return settings.isOpen ? close(name) : open(name);
        const found = resolve(name);
        if (found.error)
            return found.error;
        return stateOf(found.island).active.name === name ? close(name) : open(name);
    }

    // Se um group aberto ou à espera ainda vale depois de a descrição mudar.
    function isValid(name, island, groups) {
        const group = has(groups, name) ? groups[name] : null;
        return Array.isArray(group?.widgets) && group.autoOpen !== true && group.homeIsland === island.name
            && name !== island.options.defaultGroup;
    }

    // Passa a valer a descrição nova. O que foi aberto continua, se ainda vale;
    // o que deixou de valer fecha como em "close".
    function apply() {
        const next = config;
        const nextKnown = Object.assign({}, known);
        const nextStates = {};
        for (const island of next.islands) {
            nextKnown[island.name] = island;
            // Quem passou a ser o padrão já é o que a island mostra sem estado.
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
        known = nextKnown; // antes de "islands": a island nova lê a sua entrada
        islands = next.islands;

        // Só continua pedindo quem ainda é "autoOpen" da island. Por último: um
        // "autoOpen" refeito já retirou o próprio pedido ao receber o group novo.
        const nextWanted = {};
        for (const island of islands) {
            const autos = autoEntries(island).map(entry => entry.name);
            nextWanted[island.name] = (wanted[island.name] ?? []).filter(name => autos.includes(name));
        }
        wanted = nextWanted;
    }

    onConfigChanged: apply()
    Component.onCompleted: apply()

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
