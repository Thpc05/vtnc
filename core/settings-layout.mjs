// Como a Settings arruma os paineis de uma pagina (0.525).
//
// Puro, e num .mjs e nao dentro do Settings.qml, pela regra de sempre: o
// node testa isto direto e a shell importa o mesmo arquivo, entao os dois
// nunca discordam sobre onde um painel foi parar.

// Quantas colunas de PAINEL cabem.
//
// Duas no maximo, de proposito. Ate a estilizacao da shell existir — que
// e outro momento, noutro lugar — nao se sabe o espaco real que cada
// painel vai consumir, e calibrar tres colunas agora seria calibrar
// contra um desenho que ainda vai mudar.
//
// E so quando a janela e larga o bastante para que cada coluna fique com
// pelo menos a largura que a coluna unica tinha antes (28 celulas). Numa
// janela estreita, duas colunas sao PIORES que uma: o controle espreme e
// quebra em linhas.
export const MAX_PANEL_COLUMNS = 2;
export const MIN_COLUMN_COLS = 28;

export function panelColumns(contentCols, wanted) {
    const asked = Math.max(1, Math.min(wanted ?? 1, MAX_PANEL_COLUMNS));
    const fits = Math.max(1, Math.floor(contentCols / MIN_COLUMN_COLS));
    return Math.min(asked, fits);
}

// Empacota paineis em colunas, cada um no lado que estiver mais curto no
// momento.
//
// Nao e uma grade de linhas: paineis de alturas diferentes deixariam
// buracos se as linhas tivessem de casar, e a pagina Islands tem painel
// de todo tamanho porque a altura depende de quantos controles a island
// mostra.
//
// `rows` devolvido e a coluna MAIS ALTA, nunca a soma — e metade da
// economia que as colunas trazem, e errar isso faria a pagina reservar o
// dobro da altura e rolar sem precisar.
export function packColumns(blocks, columns, startRow, contentCols) {
    const count = Math.max(1, columns);
    const colWidth = Math.floor(contentCols / count);
    const y0 = startRow ?? 0;

    const heights = [];
    for (let i = 0; i < count; i++) heights.push(y0);

    const widgets = [];
    for (const block of blocks) {
        let shortest = 0;
        for (let i = 1; i < count; i++)
            if (heights[i] < heights[shortest]) shortest = i;
        widgets.push(Object.assign({}, block.widget, {
            cell: {
                x: shortest * colWidth,
                y: heights[shortest],
                // O -1 abre a calha entre as colunas; com uma coluna so,
                // ele e a margem direita que a pagina sempre teve.
                w: colWidth - (count > 1 ? 1 : 0),
                h: block.rows - 1,
            },
        }));
        heights[shortest] += block.rows;
    }

    let tallest = y0;
    for (const h of heights) tallest = Math.max(tallest, h);
    return { widgets: widgets, rows: tallest };
}
