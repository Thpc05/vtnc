import QtQuick
import Quickshell
import "Values.js" as Values
import "Theme.js" as Theme

// A janela de settings: a árvore do que existe na descrição e as opções do item
// escolhido. Não conhece nenhum widget: tudo vem dos options.json. Muda a tela
// só gravando o vtnc.json.
FloatingWindow {
    id: window

    required property string path // o vtnc.json

    title: "vtnc — settings"
    color: Theme.background
    implicitWidth: 960
    implicitHeight: 620
    minimumSize: Qt.size(420, 320)

    property var core: ({ island: [], group: [] })
    property var tree: [] // nós: { id, label, children, page }
    property var index: ({}) // id -> { node, ids, labels }
    property var expanded: ({})
    property var trail: [] // ids da raiz até o escolhido
    property bool started: false

    readonly property string current: trail.length > 0 ? trail[trail.length - 1] : ""
    // Em texto: a página só é refeita se o item mudar, não a cada valor.
    readonly property string pageText: JSON.stringify(pageOf(index, current))

    function save() {
        store.flush();
    }

    Store {
        id: store
        path: window.path
        onDataChanged: window.rebuild()
        // Na dúvida sobre qual é o widget, a página volta ao group.
        onReplaced: (before, after) => {
            const anchor = window.index[window.current]?.node.page.anchor;
            if (anchor?.length === 4 && !store.samePlace(before, after, anchor))
                window.trail = window.trail.slice(0, -1);
        }
    }

    Schema {
        id: schema
    }

    Component.onCompleted: {
        core = schema.core();
        rebuild();
    }

    function node(id, label, children, page) {
        return { id: JSON.stringify(id), label: label, children: children, page: page };
    }

    function groupNode(data, name) {
        const group = data.groups[name];
        const widgets = Array.isArray(group?.widgets) ? group.widgets : [];
        const seen = {};
        const children = widgets.map((widget, position) => {
            const type = typeof widget?.type === "string" ? widget.type : "";
            const options = schema.widget(type);
            const label = type || "widget sem type";
            // Iguais no mesmo group ganham um número.
            seen[label] = (seen[label] ?? 0) + 1;
            return node(["group", name, position], seen[label] > 1 ? label + " " + seen[label] : label, [], {
                anchor: ["groups", name, "widgets", position], widgetType: type, options: options,
                note: options.length > 0 ? "" : "Este widget não tem opções."
            });
        });
        const object = Values.isObject(group);
        return node(["group", name], name, children, {
            anchor: ["groups", name], widgetType: "", options: object ? core.group : [],
            note: object ? "" : "Este group não é um objeto no arquivo."
        });
    }

    function rebuild() {
        const data = store.data;
        if (!data)
            return;
        const names = Object.keys(data.islands).filter(name => Values.isObject(data.islands[name]));
        const placed = {};
        // Sob a "homeIsland"; sem ela, sob a island que o tem como padrão.
        const owner = name => {
            const home = data.groups[name]?.homeIsland;
            if (names.includes(home))
                return home;
            return names.find(island => data.islands[island].defaultGroup === name) ?? null;
        };
        const groups = Object.keys(data.groups);
        const islands = names.map(name => node(["island", name], name, core.island.map(page => node(["island", name, page.id], page.name, [], {
            anchor: ["islands", name], widgetType: "", options: page.options, note: ""
        })).concat(groups.filter(group => owner(group) === name).map(group => groupNode(data, group))), {
            options: [], note: ""
        }));
        const orphans = groups.filter(group => owner(group) === null).map(group => groupNode(data, group));

        // Outro ramo de primeiro nível entra nesta lista.
        const roots = [node(["islands"], "Islands", islands, { options: [], note: islands.length > 0 ? "" : "Não há islands na descrição." })];
        if (orphans.length > 0)
            roots.push(node(["orphans"], "Sem island", orphans, { options: [], note: "Groups que não apontam para uma island que existe." }));

        const map = {};
        const walk = (list, ids, labels) => {
            for (const item of list) {
                map[item.id] = { node: item, ids: ids.concat([item.id]), labels: labels.concat([item.label]) };
                walk(item.children, map[item.id].ids, map[item.id].labels);
            }
        };
        walk(roots, [], []);

        if (!started) {
            started = true;
            const open = {};
            open[roots[0].id] = true;
            if (islands.length > 0)
                open[islands[0].id] = true;
            expanded = open;
            trail = map[islands.length > 0 ? islands[0].id : roots[0].id].ids;
        }
        index = map;
        tree = roots;
        // O escolhido pode ter sumido (vai ao pai mais próximo) ou mudado de ramo.
        const alive = trail.filter(id => map[id]);
        select(map[alive.length > 0 ? alive[alive.length - 1] : roots[0].id].ids);
    }

    // Escolhe o último de "ids" e abre quem está acima dele.
    function select(ids) {
        if (ids.slice(0, -1).some(id => expanded[id] !== true)) {
            const next = Object.assign({}, expanded);
            for (const id of ids.slice(0, -1))
                next[id] = true;
            expanded = next;
        }
        if (JSON.stringify(ids) !== JSON.stringify(trail))
            trail = ids;
    }

    function pageOf(index, id) {
        const entry = index[id];
        if (!entry)
            return { trail: "", title: "settings", anchor: [], widgetType: "", options: [], links: [], note: "" };
        const page = entry.node.page;
        return {
            trail: entry.labels.join(" / "),
            title: entry.node.label,
            anchor: page.anchor ?? [],
            widgetType: page.widgetType ?? "",
            options: page.options,
            links: entry.node.children.map(child => ({ id: child.id, label: child.label })),
            note: page.note
        };
    }

    function setExpanded(id, open) {
        const next = Object.assign({}, expanded);
        next[id] = open;
        expanded = next;
        // Fechar um ramo com o escolhido dentro escolhe o próprio ramo.
        if (!open && trail.includes(id))
            trail = index[id].ids;
    }

    function pick(id) {
        store.flush(); // antes: pode trazer uma edição de fora e refazer o índice
        if (index[id])
            select(index[id].ids);
    }

    Item {
        anchors.fill: parent

        Rectangle {
            id: side

            width: Math.round(Math.max(170, Math.min(280, window.width * 0.3)))
            height: footer.y
            color: Theme.panel

            Tree {
                id: treeView
                anchors.fill: parent
                nodes: window.tree
                expanded: window.expanded
                current: window.current
                focus: true
                onPicked: id => window.pick(id)
                onToggled: (id, open) => window.setExpanded(id, open)
            }
        }

        Rectangle {
            id: banner

            anchors.left: side.right
            anchors.right: parent.right
            height: visible ? message.implicitHeight + 16 : 0
            visible: store.error !== "" || store.saveError !== ""
            color: Theme.field

            Text {
                id: message
                x: 14
                y: 8
                width: parent.width - 28
                text: (store.error !== "" ? "Arquivo com problema, nada é gravado até ser corrigido. " + store.error : "")
                    + (store.error !== "" && store.saveError !== "" ? "\n" : "") + store.saveError
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.error
                font.pixelSize: 13
            }
        }

        Page {
            anchors.left: side.right
            anchors.right: parent.right
            anchors.top: banner.bottom
            anchors.bottom: footer.top
            page: JSON.parse(window.pageText)
            store: store
            onPicked: id => {
                window.pick(id);
                treeView.forceActiveFocus();
            }
        }

        Rectangle {
            id: footer

            anchors.bottom: parent.bottom
            width: parent.width
            height: 48
            color: Theme.panel

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.border
            }

            Text {
                x: 14
                width: undo.x - 24
                anchors.verticalCenter: parent.verticalCenter
                text: "As mudanças são gravadas na hora."
                elide: Text.ElideRight
                color: Theme.dim
                font.pixelSize: 12
            }

            ActionButton {
                id: undo
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: "Desfazer tudo"
                enabled: store.canUndo
                onClicked: store.undo()
            }
        }
    }
}
