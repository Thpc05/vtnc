import QtQuick
import Quickshell
import "../common"

// Widgets side by side. The implicit size is the size of the whole set.
Row {
    id: root

    required property color foreground
    // Whether a widget that doesn't want to show stops taking up space.
    property bool collapse: true
    // Slide duration when widgets change place (0 = no slide).
    property int slideDuration: 0
    // Folder of the user's widgets.
    required property string userDirectory
    // A widget that was asked for didn't load: its parent stands in, or nothing
    // does. The log says why.
    signal failed
    property var said: ({}) // problems already in the log since the last load

    // Widgets that declare "theme" get it; null if Theme.js has an error.
    readonly property var theme: {
        const component = Qt.createComponent(Qt.resolvedUrl("../WidgetTheme.qml"));
        const loaded = component.status === Component.Ready ? component.createObject(root) : null;
        if (!loaded)
            console.warn("vtnc: the theme has an error. " + component.errorString());
        return loaded?.values ?? null;
    }

    WidgetFiles {
        id: files
        baseDirectory: Quickshell.shellPath("widgets")
        userDirectory: root.userDirectory
    }

    // A widget may have "wantsKeyboard" (asks for the keyboard), the signal
    // "closeRequested" (asks to close the group), "wantsShow" (says whether it
    // wants to show up), "slideDuration" (gets the group's, to slide what it has
    // inside) and "theme" (see Theme.js). The group only passes them on.
    property bool wantsKeyboard: false
    property bool wantsShow: false
    signal closeRequested

    // Swaps the widget list. Requests are only added up at the end: in the middle
    // of the swap, the keyboard would be released and asked for again.
    property bool loading: false

    function load(widgets) {
        loading = true;
        said = {};
        repeater.model = widgets;
        loading = false;
        updateRequests();
    }

    // Whoever shows up or changes place slides there. No back and forth: the
    // curve doesn't overshoot.
    move: Transition {
        enabled: root.slideDuration > 0
        NumberAnimation {
            properties: "x"
            duration: root.slideDuration
            easing.type: Easing.OutQuart
        }
    }

    // What the widgets ask for, added up.
    function updateRequests() {
        if (loading)
            return;
        const any = name => {
            for (let i = 0; i < repeater.count; i++) {
                if (repeater.itemAt(i)?.[name] === true)
                    return true;
            }
            return false;
        };
        wantsShow = any("wantsShow");
        wantsKeyboard = any("wantsKeyboard");
    }

    function warn(message) {
        if (said[message])
            return;
        said[message] = true;
        console.warn("vtnc: " + message);
    }

    // The folder of an installed piece as a URL, without a slash at the end.
    function folderUrl(piece) {
        return piece.own ? files.url(piece.folder) : String(Qt.resolvedUrl("../widgets/" + piece.name));
    }

    // The installed parents of a piece: name -> folder. Found before it is created:
    // "folderOf" is called from bindings, so it must not read any QML property, or
    // the binding would run again in the middle of the next search.
    function parentFolders(name) {
        const folders = {};
        for (const parent of files.parents(name)) {
            const piece = files.installed(parent);
            if (piece)
                folders[parent] = folderUrl(piece);
        }
        return folders;
    }

    // The widget of a piece inside "parent": { item } or { error }. Properties it
    // doesn't declare are left out.
    function instantiate(piece, parent, options) {
        const component = Qt.createComponent(folderUrl(piece) + "/" + files.fileName);
        if (component.status !== Component.Ready)
            return { error: component.errorString().trim() };
        const folders = parentFolders(piece.name);
        const item = component.createObject(parent, {
            options: options,
            foreground: root.foreground,
            theme: root.theme,
            folderOf: name => Object.prototype.hasOwnProperty.call(folders, name) ? folders[name] : ""
        });
        if (item instanceof Item)
            return { item: item };
        item?.destroy();
        return { error: item ? "the root of a widget must be an Item." : component.errorString().trim() };
    }

    // The piece asked for; if it can't be used, the nearest parent that works.
    function create(parent, options) {
        const name = options.type;
        const found = files.resolve(name);
        for (const problem of found.problems)
            warn(problem);
        for (const piece of found.candidates) {
            const made = instantiate(piece, parent, options);
            if (made.item) {
                if (piece.name !== name) {
                    warn("widget \"" + name + "\": showing \"" + piece.name + "\" in its place.");
                    failed();
                }
                return made.item;
            }
            warn("widget \"" + piece.name + "\" in " + piece.folder + " has an error. " + made.error);
        }
        failed();
        return null;
    }

    Repeater {
        id: repeater

        // Holds one widget.
        FocusScope {
            id: holder

            required property var modelData
            property Item item: null
            readonly property bool wantsKeyboard: item?.wantsKeyboard === true
            readonly property bool wantsShow: item?.wantsShow === true

            onWantsKeyboardChanged: root.updateRequests()
            onWantsShowChanged: root.updateRequests()
            // Those without "wantsShow" always show.
            visible: !root.collapse || item?.wantsShow !== false
            implicitWidth: item?.width ?? 0
            implicitHeight: item?.height ?? 0

            anchors.verticalCenter: parent?.verticalCenter

            Component.onCompleted: {
                if (typeof modelData?.type !== "string") {
                    root.warn("widget without a valid \"type\": " + JSON.stringify(modelData));
                    return;
                }
                const widget = root.create(holder, modelData);
                if (!widget)
                    return;
                // The color may change while the widget is alive.
                if ("foreground" in widget)
                    widget.foreground = Qt.binding(() => root.foreground);
                if ("slideDuration" in widget)
                    widget.slideDuration = Qt.binding(() => root.slideDuration);
                item = widget;
            }

            Connections {
                target: holder.item
                ignoreUnknownSignals: true
                function onCloseRequested() {
                    root.closeRequested();
                }
            }
        }
    }
}
