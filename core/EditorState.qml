pragma Singleton

import QtQml

// Estado transitorio da tela de Settings. Vivo em memoria, nunca no
// disco, e nunca lido pela CLI — e disso que ele se distingue do
// IslandState, que e estado da island VIVA e sai no `island get`.
//
// Por que existe (0.527): a altura de uma pagina sai da config, e so
// dela. Era o certo enquanto nada na tela mudava de tamanho — e deixou
// de ser quando o painel de island ganhou a linha de renomear, que
// aparece e desaparece. Como abrir era estado interno do widget, a
// pagina nao tinha como saber, e reservava sempre o pior caso: 16
// linhas, 4 delas vazias enquanto ninguem renomeia. Com duas colunas
// (0.525) esse vazio ficou visivelmente dobrado.
//
// A saida nao e a pagina adivinhar: e o estado subir um nivel, para
// onde a pagina ja olha. A face continua sem saber que isto existe —
// ela recebe `renaming` e `setRenaming` por propriedade, como tudo o
// mais (3.5b).
QtObject {
    id: root

    // O nome da UNICA island com a linha de renomear aberta, "" se
    // nenhuma. Um por vez, e nao um conjunto, de proposito: o aviso da
    // 14.1 fala dos keybinds DAQUELE nome, e duas linhas abertas ao
    // mesmo tempo poem dois avisos na tela sem dizer qual e de qual.
    property string renamingIsland: ""

    function setRenamingIsland(islandName, value) {
        if (value) root.renamingIsland = islandName;
        else if (root.renamingIsland === islandName) root.renamingIsland = "";
    }

    function isRenamingIsland(islandName) {
        return islandName !== "" && root.renamingIsland === islandName;
    }
}
