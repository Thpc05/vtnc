import QtQuick
import "../../core"

// The module: vtnc.keybinds-editor. The Settings Keybinds page (0.507,
// decision 10.3b): the consent toggle plus the list of keybinds
// themselves. Reads core/Config.qml directly and writes nothing itself —
// every edit becomes a CliRunner.run() call (decision 6.3's exception,
// same boundary as vtnc.island-editor/vtnc.autohide-settings). Nothing
// here ever touches ~/.config/hypr: that only happens once consent is on
// and the running shell's core/HyprlandSync.qml reacts to this config
// changing.
Item {
    id: root

    property var widgetConfig: ({})

    readonly property string faceName: widgetConfig.face ?? PluginRegistry.defaultFaceOf("vtnc.keybinds-editor")
    readonly property var hyprland: Config.data.hyprland ?? ({ enabled: false, keybinds: [] })
    readonly property bool consentGiven: hyprland.enabled ?? false
    readonly property var keybinds: hyprland.keybinds ?? []

    function setConsent(value) {
        CliRunner.run(["hyprland", "set", "enabled", value ? "true" : "false"]);
    }

    function writeKeybinds(nextKeybinds) {
        CliRunner.run(["hyprland", "set", "keybinds", JSON.stringify(nextKeybinds)]);
    }

    function addKeybind() {
        const next = root.keybinds.slice();
        next.push({ key: "", commands: [], enabled: true, description: "" });
        writeKeybinds(next);
    }

    function removeKeybind(index) {
        const next = root.keybinds.slice();
        next.splice(index, 1);
        writeKeybinds(next);
    }

    // `patch` only ever carries the fields that changed — commands arrives
    // here already split from the editor's single semicolon-joined field.
    // Object.assign, not { ...keybind, ...patch } (QML's JS engine rejects
    // object-spread syntax, unlike the .mjs modules core/config-shape.mjs
    // freely uses it in).
    function updateKeybind(index, patch) {
        const next = root.keybinds.map((keybind, i) => i === index ? Object.assign({}, keybind, patch) : keybind);
        writeKeybinds(next);
    }

    onFaceNameChanged: root.loadFace()

    // Qt.binding, nao o valor cru: as propriedades iniciais do setSource sao
    // atribuicoes, entao um valor direto congelaria a face no primeiro
    // quadro. Tudo o que o module publica (meta.json, `provides`) viaja assim.
    // O canal `palette` (0.526): o mapa token->cor do modo atual,
    // entregue a TODA face, do mesmo jeito que o canal `options`.
    //
    // Injetado, nunca importado. Uma face importa so QtQuick (3.5b) e
    // recebe tudo por propriedade — e, para um plugin de terceiro, um
    // `import` por URL absoluta duplicaria os singletons em vez de
    // compartilha-los. Entao a cor atravessa a fronteira como dado.
    //
    // O mapa INTEIRO, e nao os tokens que a face declarar: assim um
    // plugin de fora se pinta no tema do usuario sem declarar nada, e
    // nao ha como uma face esquecer um token e ficar sem cor so quando
    // alguem abre aquela tela.
    function loadFace() {
        faceLoader.setSource(PluginRegistry.resolvedFaceUrl("vtnc.keybinds-editor", root.faceName), {
            palette: Qt.binding(() => Theme.colors),
            consentGiven: Qt.binding(() => root.consentGiven),
            keybinds: Qt.binding(() => root.keybinds),
            setConsent: Qt.binding(() => root.setConsent),
            addKeybind: Qt.binding(() => root.addKeybind),
            removeKeybind: Qt.binding(() => root.removeKeybind),
            updateKeybind: Qt.binding(() => root.updateKeybind)
        });
    }

    Loader {
        id: faceLoader
        anchors.fill: parent
        Component.onCompleted: root.loadFace()
    }
}
