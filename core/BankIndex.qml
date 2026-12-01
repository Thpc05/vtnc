pragma Singleton

import QtQml
import Quickshell
import Quickshell.Io
import "./bank.mjs" as Bank

// O banco de extensões, como a shell o enxerga (0.517).
//
// A INVARIANTE DO PASSO, e o motivo de este arquivo ser tão pequeno: a
// shell nunca abre socket. Ela lê o índice e os previews que a CLI já
// deixou em disco, e mais nada. Quem fala com a rede é `vtnc bank
// refresh`, e só quando alguém pede — nunca no arranque (decisão do Theo
// em 2026-12-01).
//
// Se o banco nunca foi baixado, isto fica vazio e a página Plugins diz
// isso, com o comando. É o estado normal numa instalação nova, não um
// erro.
QtObject {
    id: root

    property var entries: []
    property var problems: []
    readonly property bool downloaded: root.entries.length > 0 || root.problems.length > 0

    // O preview é um arquivo dentro da cópia local do banco. Vazio quando
    // a entrada não declara nenhum, e aí a página desenha o lugar dele.
    function previewUrl(entry) {
        if (!entry || !entry.preview) return "";
        return "file://" + Paths.bankRepoDir + "/" + entry.preview;
    }

    readonly property FileView view: FileView {
        path: Paths.bankIndexFile
        watchChanges: true

        onLoaded: {
            const index = Bank.readIndex(text());
            root.entries = index.entries;
            root.problems = index.problems;
        }

        onLoadFailed: () => {
            root.entries = [];
            root.problems = [];
        }
    }
}
