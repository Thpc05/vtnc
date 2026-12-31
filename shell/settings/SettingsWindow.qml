import QtQuick
import Quickshell
import "common/Keybinds.js" as Keybinds
import "common/Values.js" as Values
import "common/Theme.js" as Theme
import "common"

// The settings window: the tree of what exists in the description and the options
// of the chosen item. It knows no widget: everything comes from the options.json
// files. It changes the screen only through vtnc's files, with the "vtnc" commands.
FloatingWindow {
    id: window

    required property string path // the vtnc.json
    property string otherBase: "" // the open base, when it isn't "vtnc"
    signal focused

    title: "vtnc — settings"
    color: Theme.background
    implicitWidth: 960
    implicitHeight: 620
    minimumSize: Qt.size(420, 320)

    property var core: ({ island: [], group: [] })
    // Nodes: { id, label, children, page, inside? }. "inside" are items with a page of
    // their own that the tree doesn't show; their parent stays marked instead.
    property var tree: []
    property var index: ({}) // id -> { node, ids, labels, hidden }
    property var expanded: ({})
    property var trail: [] // ids from the root to the chosen one
    property bool started: false
    property bool touched: false // the person already chose something in the tree

    readonly property string current: trail.length > 0 ? trail[trail.length - 1] : ""
    readonly property string marked: trail.filter(id => !index[id]?.hidden).pop() ?? ""
    // As text: the page is only rebuilt if the item changes, not on every value.
    readonly property string pageText: JSON.stringify(pageOf(index, current))

    // The keybinds and their page are loaded apart: an error in them doesn't take
    // away the island options.
    readonly property var keys: keyStore.item

    readonly property bool saving: editor.busy || keys?.busy === true

    // Saves what is still waiting. Returns false if a keybind change was refused.
    function save() {
        const saved = keyPage.item?.commit() !== false;
        editor.flush();
        return saved;
    }

    // Before closing: saves, and from then on no failure is forgotten.
    function finish() {
        editor.closing = true;
        const saved = save();
        // Only a new keybind given up now counts.
        if (keys) {
            keys.discarded = "";
            keys.leave();
        }
        return saved;
    }

    // What couldn't be saved, or "". Only final when "saving" is over.
    function unsaved(saved) {
        const lost = [];
        // An older failure still counts: that change never reached the file.
        if (editor.saveError !== "")
            lost.push("vtnc.json: " + [editor.saveError, editor.error].filter(text => text !== "").join(" "));
        if (keys) {
            // With a broken file a refused commit doesn't set "failure".
            const failure = [keys.failure || (!saved ? "The last change wasn't saved. " + keys.error : ""), keys.discarded]
                .filter(text => text !== "").join(" ");
            if (failure !== "")
                lost.push("keybinds.json: " + failure);
        }
        return lost.join(" ");
    }

    Loader {
        id: keyStore
    }

    Connections {
        target: window.keys
        function onGroupsChanged() {
            window.rebuild();
        }
        function onDraftChanged() {
            window.rebuild();
        }
        function onAdded(id) {
            if (window.current === JSON.stringify(["bind", "draft"]))
                window.pick(JSON.stringify(["bind", id]));
        }
    }

    // Leaving the page of the new keybind.
    onCurrentChanged: {
        if (current !== JSON.stringify(["bind", "draft"]))
            keys?.leave();
    }

    // The groups that commands open.
    function commandGroups() {
        const groups = editor.data?.groups ?? {};
        return Object.keys(groups).filter(name => Array.isArray(groups[name]?.widgets) && groups[name].autoOpen !== true && name !== "settings");
    }

    Editor {
        id: editor
        path: window.path
        onDataChanged: window.rebuild()
        // When in doubt about which widget it is, the page goes back to the group.
        onReplaced: (before, after) => {
            const anchor = window.index[window.current]?.node.page.anchor;
            if (anchor?.length === 4 && !editor.samePlace(before, after, anchor))
                window.trail = window.trail.slice(0, -1);
        }
    }

    Schema {
        id: schema
        userDirectory: window.path.substring(0, window.path.lastIndexOf("/")) + "/widgets"
    }

    Component.onCompleted: {
        core = schema.core();
        keyStore.setSource("KeybindStore.qml", { directory: path.substring(0, path.lastIndexOf("/")) });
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
            const label = type || "widget without type";
            // Equal ones in the same group get a number.
            seen[label] = (seen[label] ?? 0) + 1;
            return node(["group", name, position], seen[label] > 1 ? label + " " + seen[label] : label, [], {
                anchor: ["groups", name, "widgets", position], widgetType: type, options: options,
                note: options.length > 0 ? "" : "This widget has no options."
            });
        });
        const object = Values.isObject(group);
        return node(["group", name], name, children, {
            anchor: ["groups", name], widgetType: "", options: object ? core.group : [],
            note: object ? "" : "This group isn't an object in the file."
        });
    }

    function rebuild() {
        const data = editor.data;
        // With vtnc.json broken from the start, only the keybinds show.
        const roots = data ? islandRoots(data) : [];
        if (keys)
            roots.push(keybindsRoot());
        if (roots.length === 0)
            return;

        const map = {};
        const walk = (list, ids, labels, hidden) => {
            for (const item of list) {
                map[item.id] = { node: item, ids: ids.concat([item.id]), labels: labels.concat([item.label]), hidden: hidden };
                walk(item.children, map[item.id].ids, map[item.id].labels, false);
                walk(item.inside ?? [], map[item.id].ids, map[item.id].labels, true);
            }
        };
        walk(roots, [], [], false);

        if (data && !started) {
            started = true;
            const open = Object.assign({}, expanded);
            open[roots[0].id] = true;
            const first = roots[0].children[0];
            if (first)
                open[first.id] = true;
            expanded = open;
            if (!touched)
                trail = map[first ? first.id : roots[0].id].ids;
        }
        index = map;
        tree = roots;
        // The chosen one may be gone (go to the nearest parent) or changed branch.
        const alive = trail.filter(id => map[id]);
        select(map[alive.length > 0 ? alive[alive.length - 1] : roots[0].id].ids);
    }

    // Keybinds and its groups. The keybinds are too many for the tree: they show in
    // the group's page. Their id doesn't say the group, so the choice follows one that
    // changes group.
    function keybindsRoot() {
        const page = (group, entry) => ({ options: [], note: "", bind: { group: group, entry: entry } });
        // The new keybind has a page, but isn't in the list.
        const inside = group => group.entries.concat(keys.draft && Keybinds.group(keys.draft) === group.id ? [keys.draft] : []);
        return node(["keybinds"], "Keybinds", (keys.groups ?? []).map(group => Object.assign(node(["keybinds", group.id], group.name, [], page(group.id, "")), {
            inside: inside(group).map(entry => node(["bind", entry.id], Keybinds.label(entry), [], page(group.id, entry.id)))
        })).concat([node(["keybinds", "ready"], "Ready-made", [], page("ready", ""))]), page("", ""));
    }

    // The branches that come from vtnc.json.
    function islandRoots(data) {
        const names = Object.keys(data.islands).filter(name => Values.isObject(data.islands[name]));
        const placed = {};
        // Under the "homeIsland"; without one, under the island that has it as default.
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

        // Another top-level branch goes into this list.
        const roots = [node(["islands"], "Islands", islands, { options: [], note: islands.length > 0 ? "" : "There are no islands in the description." })];
        if (orphans.length > 0)
            roots.push(node(["orphans"], "No island", orphans, { options: [], note: "Groups that don't point to an existing island." }));
        return roots;
    }

    // Chooses the last of "ids" and opens those above it.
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
            return { trail: "", title: "settings", anchor: [], widgetType: "", options: [], links: [], note: "", bind: null };
        const page = entry.node.page;
        return {
            trail: entry.labels.join(" / "),
            title: entry.node.label,
            anchor: page.anchor ?? [],
            widgetType: page.widgetType ?? "",
            options: page.options,
            links: entry.node.children.map(child => ({ id: child.id, label: child.label })),
            note: page.note,
            bind: page.bind ?? null // { group, entry }: the page is the keybinds one
        };
    }

    function setExpanded(id, open) {
        const next = Object.assign({}, expanded);
        next[id] = open;
        expanded = next;
        // Closing a branch with the chosen one inside chooses the branch itself.
        if (!open && trail.includes(id))
            trail = index[id].ids;
    }

    function pick(id) {
        touched = true;
        window.save(); // what was typed on this page goes before leaving it
        if (keys) {
            keys.discarded = "";
            // Off the keybinds pages it was in the banner: seen.
            if (!keyPage.active)
                keys.failure = "";
        }
        if (index[id])
            select(index[id].ids);
    }

    Item {
        objectName: "scene" // what "vtnc preview settings" takes the picture of
        anchors.fill: parent

        Window.onActiveChanged: {
            if (Window.active)
                window.focused();
        }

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
                current: window.marked
                focus: true
                onPicked: id => window.pick(id)
                onToggled: (id, open) => window.setExpanded(id, open)
            }
        }

        Rectangle {
            id: banner

            anchors.left: side.right
            anchors.right: parent.right
            height: visible ? lines.implicitHeight + 16 : 0
            visible: message.text !== "" || notice.text !== ""
            color: Theme.field

            Column {
                id: lines

                x: 14
                y: 8
                width: parent.width - 28

                Text {
                    id: message
                    width: parent.width
                    visible: text !== ""
                    text: [editor.error !== "" ? "The file has a problem, nothing is saved until it is fixed. " + editor.error : "",
                        // Why a keybind change wasn't made shows on its page, when open.
                        editor.saveError, keyPage.active ? "" : window.keys?.failure ?? "", window.keys?.discarded ?? ""]
                        .filter(line => line !== "").join("\n")
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Theme.error
                    font.pixelSize: Theme.noteSize
                }

                // Not an error: the islands and groups on screen aren't these.
                Text {
                    id: notice
                    width: parent.width
                    visible: text !== ""
                    text: keyPage.active || window.otherBase === "" ? "" : "The base in use is \"" + window.otherBase + "\". The islands and groups here are those of \"vtnc\"."
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Theme.dim
                    font.pixelSize: Theme.noteSize
                }
            }
        }

        Page {
            id: optionsPage

            visible: !keyPage.active
            anchors.left: side.right
            anchors.right: parent.right
            anchors.top: banner.bottom
            anchors.bottom: footer.top
            page: JSON.parse(window.pageText)
            editor: editor
            onPicked: id => {
                window.pick(id);
                treeView.forceActiveFocus();
            }
        }

        Loader {
            id: keyPage

            readonly property var bind: JSON.parse(window.pageText).bind

            anchors.fill: optionsPage
            active: bind !== null && window.keys !== null
            onActiveChanged: {
                if (active)
                    setSource("KeybindPage.qml", {
                        store: window.keys,
                        group: Qt.binding(() => keyPage.bind?.group ?? ""),
                        entryId: Qt.binding(() => keyPage.bind?.entry ?? ""),
                        openable: Qt.binding(() => window.commandGroups())
                    });
                else
                    source = "";
            }

            Connections {
                target: keyPage.item
                function onPicked(path) {
                    window.pick(JSON.stringify(path));
                    treeView.forceActiveFocus();
                }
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
                text: "Changes are saved right away."
                elide: Text.ElideRight
                color: Theme.dim
                font.pixelSize: Theme.captionSize
            }

            ActionButton {
                id: undo
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: "Undo all"
                enabled: editor.canUndo || window.keys?.canUndo === true
                onClicked: {
                    if (editor.canUndo)
                        editor.undo();
                    if (window.keys?.canUndo)
                        window.keys.undo();
                }
            }
        }
    }
}
