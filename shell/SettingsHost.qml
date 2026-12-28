import QtQuick
import Quickshell
// Sem o import o Quickshell não registra os tipos da pasta. Ele sozinho não
// compila nada: nenhum tipo de lá é citado aqui.
import "settings"

// Cria a janela de settings ao abrir e a destrói ao fechar. Os arquivos de
// "settings/" só são carregados aí: um erro lá não impede a shell de abrir.
Scope {
    id: root

    required property string path // o vtnc.json
    property var window: null
    readonly property bool isOpen: window !== null

    function open() {
        if (window)
            return "ok";
        const component = Qt.createComponent(Qt.resolvedUrl("settings/SettingsWindow.qml"));
        const next = component.status === Component.Ready ? component.createObject(root, { path: path }) : null;
        if (!next) {
            console.warn("vtnc: a janela de settings não abriu: " + component.errorString());
            return "a janela de settings tem um erro e não abriu. Veja o registro: quickshell log -p \"" + Quickshell.shellDir + "\"";
        }
        // Só no próximo ciclo: a janela não se destrói dentro do próprio sinal.
        next.closed.connect(() => Qt.callLater(root.close));
        window = next;
        return "ok";
    }

    function close() {
        if (!window)
            return;
        window.save(); // o que ainda esperava para ser gravado
        window.destroy();
        window = null;
    }
}
