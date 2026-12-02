pragma Singleton

import QtQml
import Quickshell
import Quickshell.Io
import "./tokens.mjs" as Tokens

// O tema da shell, como a shell o enxerga (0.524).
//
// A INVARIANTE DO PASSO, a mesma do BankIndex da 0.517 e pelo mesmo
// motivo: a shell nao abre processo externo. Quem roda o matugen e
// `vtnc theme generate <imagem>`, e so quando alguem pede. Aqui so se le
// o JSON que ela deixou em disco.
//
// Se o matugen nunca rodou, isto fica nulo e cada token cai na reserva
// dele. Uma shell que nasce invisivel ate alguem gerar um tema nao e uma
// shell — e por isso que a reserva existe, e nao por elegancia.
QtObject {
    id: root

    property var matugen: null
    readonly property bool generated: root.matugen !== null

    readonly property string mode: {
        const value = (Config.data.theme ?? {}).mode;
        return value === "light" || value === "dark" ? value : "dark";
    }

    // Os 37 tokens resolvidos no modo atual, de uma vez so. Um mapa, e
    // nao 37 propriedades: trinta e sete declaracoes a mao sairiam de
    // sincronia com core/tokens.mjs no dia em que alguem acrescentar um,
    // e a tabela e a unica fonte.
    readonly property var colors: Tokens.resolveAll(
        root.matugen, (Config.data.theme ?? {}).colors ?? {}, root.mode)

    // O outro modo, para a pagina de Appearance mostrar os dois lado a
    // lado sem o usuario ter de trocar o modo da shell para ver.
    readonly property var otherColors: Tokens.resolveAll(
        root.matugen, (Config.data.theme ?? {}).colors ?? {},
        root.mode === "dark" ? "light" : "dark")

    function color(token) {
        // O magenta berrante continua ESCRITO AQUI, e e o unico lugar
        // do QML onde uma cor escrita a mao e a resposta certa: ele e o
        // aviso de que alguem pediu um token que nao existe. Cair num
        // token real esconderia o erro, e cair em `error` o esconderia
        // melhor ainda, porque vermelho parece intencional.
        return root.colors[token] ?? "#ff00ff";
    }

    function colorIn(mode, token) {
        return Tokens.resolveToken(
            root.matugen, (Config.data.theme ?? {}).colors ?? {}, mode, token);
    }

    readonly property FileView view: FileView {
        path: Paths.matugenFile
        watchChanges: true

        onLoaded: {
            try {
                const parsed = JSON.parse(text());
                // Sem `colors` nao e saida de matugen util: melhor cair
                // na reserva inteira do que pintar meia shell.
                root.matugen = (parsed && parsed.colors) ? parsed : null;
            } catch (error) {
                console.warn("vtnc: o JSON do matugen esta quebrado — usando as cores de reserva");
                root.matugen = null;
            }
        }

        onLoadFailed: () => { root.matugen = null; }
    }
}
