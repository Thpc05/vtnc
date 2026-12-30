import QtQuick
import Quickshell
import "Broken.js" as Broken

// Widgets side by side. The implicit size is the size of the whole set.
Row {
    id: root

    required property color foreground
    // Whether a widget that doesn't want to show stops taking up space.
    property bool collapse: true
    // Slide duration when widgets change place (0 = no slide).
    property int slideDuration: 0
    // Folder of the user's widgets; "" = only the project's.
    property string userDirectory: ""
    // A widget file that didn't load, with the reason.
    signal failed(string type, string message)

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
        repeater.model = widgets;
        loading = false;
        updateShow();
        updateKeyboard();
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

    function updateShow() {
        if (loading)
            return;
        let wants = false;
        for (let i = 0; i < repeater.count; i++)
            wants = wants || repeater.itemAt(i)?.wantsShow === true;
        wantsShow = wants;
    }

    function updateKeyboard() {
        if (loading)
            return;
        let wants = false;
        for (let i = 0; i < repeater.count; i++)
            wants = wants || repeater.itemAt(i)?.wantsKeyboard === true;
        wantsKeyboard = wants;
    }

    // The widget of a file inside "parent": { item } or { error }. Properties it
    // doesn't declare are left out.
    function instantiate(url, parent, options) {
        const component = Qt.createComponent(url);
        if (component.status !== Component.Ready)
            return { error: component.errorString().trim() };
        const item = component.createObject(parent, { options: options, foreground: root.foreground, theme: root.theme });
        if (item instanceof Item)
            return { item: item };
        item?.destroy();
        return { error: item ? "the root of a widget must be an Item." : component.errorString().trim() };
    }

    // The user's widget wins; if it has an error, the project's one stands in.
    function create(parent, options) {
        const type = options.type;
        const own = files.userFolder(type);
        if (own !== "") {
            const made = instantiate(files.url(own + "/" + files.fileName(type)), parent, options);
            if (made.item)
                return made.item;
            Broken.types[type] = true;
            console.warn("vtnc: widget \"" + type + "\" in " + own + " has an error; using vtnc's, if there is one. " + made.error);
            failed(type, made.error);
        }
        const ours = "widgets/" + type + "/" + files.fileName(type);
        // Only the user had this widget, and its error is already said.
        if (own !== "" && !files.exists(Quickshell.shellPath(ours)))
            return null;
        const made = instantiate(Qt.resolvedUrl("../" + ours), parent, options);
        if (made.item)
            return made.item;
        console.warn("vtnc: couldn't create widget \"" + type + "\" (type doesn't exist or has an error). " + made.error);
        if (own === "")
            failed(type, made.error);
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

            onWantsKeyboardChanged: root.updateKeyboard()
            onWantsShowChanged: root.updateShow()
            // Those without "wantsShow" always show.
            visible: !root.collapse || item?.wantsShow !== false
            implicitWidth: item?.width ?? 0
            implicitHeight: item?.height ?? 0

            anchors.verticalCenter: parent?.verticalCenter

            Component.onCompleted: {
                if (!files.isType(modelData?.type)) {
                    console.warn("vtnc: widget without a valid \"type\": " + JSON.stringify(modelData));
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
