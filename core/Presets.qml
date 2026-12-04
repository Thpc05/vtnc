pragma Singleton

import QtQml
import "./presets.mjs" as PresetsJs

// O que a tela sabe sobre presets (0.529).
//
// Nao e um FileView como o `Config`: presets sao uma PASTA, mais a de
// fabrica dentro da shell, entao quem lista e a CLI e esta aqui so guarda
// a ultima resposta. Dois modules leem daqui — a pagina de Presets e o
// botao de Revert de cada pagina — e por isso a pergunta e feita num
// lugar so, em vez de cada um perguntar a sua.
//
// Nada disto e config: e o retrato de um instante, e some quando a shell
// fecha.
QtObject {
    id: root

    property bool loaded: false
    property var presets: []
    property var parts: []
    property var applied: ({ name: null, appliedAt: null, parts: [], revert: {} })

    // Quem avisa que mudou e quem mudou: salvar, aplicar, apagar e
    // reverter chamam `refresh()` depois. Nao ha observador de pasta, e
    // nao ha de proposito — um observador veria a escrita pela metade.
    function refresh() {
        CliRunner.query(["preset", "list"], function (answer) {
            if (!answer) return;
            root.presets = answer.presets ?? [];
            root.parts = answer.parts ?? [];
            root.applied = answer.applied ?? root.applied;
            root.loaded = true;
        });
    }

    // Por que o Revert desta pagina esta indisponivel, numa frase para o
    // usuario — "" quando esta disponivel, e uma frase de espera enquanto
    // a resposta nao chegou.
    //
    // A frase vem da CLI, e nao e montada aqui: a mesma pergunta feita no
    // terminal tem de dar a mesma resposta que o botao da tela.
    function revertProblem(page) {
        const slice = PresetsJs.sliceOfPage(page);
        if (!slice) return "this page has nothing to revert";
        if (!root.loaded) return "checking…";
        const problem = root.applied.revert ? root.applied.revert[slice] : null;
        return problem ? problem : "";
    }

    function canRevert(page) {
        return root.revertProblem(page) === "";
    }

    Component.onCompleted: root.refresh()
}
