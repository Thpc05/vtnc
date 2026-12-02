import QtQuick
import "../../core"

// O outro lado da 0.524: a CLI escreve, a SHELL lê. Sem isto, o passo
// provaria só metade — o matugen.json podia estar perfeito e o singleton
// Theme nunca abri-lo.
//
// Roda com `qs -p` e não com qml6, porque Theme é singleton e puxa
// Config, Paths e um FileView do Quickshell.
Item {
    // Tocar os singletons AGORA, e nao na hora de ler.
    //
    // Um singleton do QML so nasce no primeiro acesso, e o FileView dele
    // carrega depois disso, de forma assincrona. Lendo Theme.color()
    // direto no disparo do Timer, o singleton nascia naquele instante e
    // a cor saia da reserva mesmo com o arquivo em disco perfeito —
    // sempre, de forma reprodutivel, e sem erro nenhum. MEDIDO na 0.524;
    // custou meia hora e uma explicacao errada antes.
    //
    // Nao e defeito da shell: la o Config e lido no arranque pelo
    // IslandManager, muito antes de alguem perguntar uma cor.
    Component.onCompleted: {
        const config = Config.view;
        const theme = Theme.view;
    }

    Timer {
        running: true
        // O FileView é assíncrono: ler no Component.onCompleted pega o
        // estado anterior ao carregamento, que é exatamente o falso
        // negativo que este teste existe para não dar.
        interval: 900
        onTriggered: {
            console.info("THEME: generated=" + Theme.generated);
            console.info("THEME: mode=" + Theme.mode);
            console.info("THEME: primary=" + Theme.color("primary"));
            console.info("THEME: frame=" + Theme.color("frame"));
            console.info("THEME: background=" + Theme.color("background"));
            console.info("THEME: other-primary=" + Theme.otherColors["primary"]);
            console.info("THEME: count=" + Object.keys(Theme.colors).length);
            console.info("THEME: unknown=" + Theme.color("naoexiste"));
            Qt.exit(0);
        }
    }
}
