pragma Singleton

import QtQml

// O que a tela sabe sobre dependencias (0.531).
//
// Mesma forma do `Presets`, e pelo mesmo motivo: quem olha o PATH e o
// fontconfig e a CLI, e isto guarda a ultima resposta dela.
//
// Esta aqui, e nao dentro do module, porque a ALTURA da pagina depende
// de quantos itens ha e de qual esta aberto, e a pagina calcula a
// propria altura antes de montar coisa nenhuma (20.6).
QtObject {
    id: root

    property bool loaded: false
    property var items: []
    property string summary: ""

    // Um item aberto por vez. A explicacao, o que quebra, o comando e
    // quem pediu sao quatro linhas; dois itens abertos empurrariam a
    // pagina duas vezes, e a 20.7 pede que o crescimento seja um so.
    property string expanded: ""

    // So escolhe QUAL dica de instalacao mostrar. Nada depende dela
    // estar certa — errar custa uma linha de comando que nao serve, e a
    // dica generica continua la —, entao ela e um valor fixo em vez de
    // mais uma coisa para o usuario configurar.
    readonly property string distro: "any"

    function refresh() {
        CliRunner.query(["dependency", "list", root.distro], function (answer) {
            if (!answer) return;
            root.items = answer.dependencies ?? [];
            root.summary = answer.summary ?? "";
            root.loaded = true;
        });
    }

    function toggle(name) {
        root.expanded = root.expanded === name ? "" : name;
    }

    Component.onCompleted: root.refresh()
}
