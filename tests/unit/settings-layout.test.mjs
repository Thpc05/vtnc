// Camada 1 da 0.525: como a Settings arruma os paineis.
import { test } from "node:test";
import assert from "node:assert/strict";
import {
    MAX_PANEL_COLUMNS, MIN_COLUMN_COLS, panelColumns, packColumns,
} from "../../core/settings-layout.mjs";

const block = (name, rows) => ({ widget: { module: "m", islandName: name }, rows });

test("numa janela estreita fica UMA coluna, mesmo pedindo duas", () => {
    // Duas colunas numa janela estreita sao piores que uma: cada painel
    // fica com menos da metade da largura que tinha, e o controle quebra.
    assert.equal(panelColumns(28, 2), 1);
    assert.equal(panelColumns(55, 2), 1);
    assert.equal(panelColumns(56, 2), 2);
    assert.equal(panelColumns(200, 2), MAX_PANEL_COLUMNS);
});

test("pedir uma coluna nunca devolve duas, e pedir tres nunca passa de duas", () => {
    assert.equal(panelColumns(200, 1), 1);
    assert.equal(panelColumns(200, 3), MAX_PANEL_COLUMNS);
    assert.equal(panelColumns(200, 0), 1);
    assert.equal(panelColumns(200, undefined), 1);
});

test("a largura minima de coluna e a largura que a coluna unica tinha", () => {
    assert.equal(MIN_COLUMN_COLS, 28);
});

test("com uma coluna, os paineis empilham e ocupam a largura inteira", () => {
    const { widgets, rows } = packColumns(
        [block("a", 10), block("b", 6)], 1, 3, 56);
    assert.deepEqual(widgets.map((w) => w.cell), [
        { x: 0, y: 3, w: 56, h: 9 },
        { x: 0, y: 13, w: 56, h: 5 },
    ]);
    assert.equal(rows, 19);
});

test("com duas colunas, cada painel vai para o lado mais CURTO no momento", () => {
    // Nao e alternar esquerda-direita: com um painel alto de um lado, o
    // proximo tem de ir para o outro, senao a pagina fica torta e alta.
    const { widgets } = packColumns(
        [block("alto", 20), block("b", 4), block("c", 4), block("d", 4)], 2, 0, 56);
    assert.deepEqual(widgets.map((w) => w.cell.x), [0, 28, 28, 28]);
    assert.deepEqual(widgets.map((w) => w.cell.y), [0, 0, 4, 8]);
});

test("a altura devolvida e a coluna mais alta, nunca a soma", () => {
    // Errar isto faria a pagina reservar o dobro da altura e rolar sem
    // precisar — o oposto do que as colunas vieram fazer.
    const { rows } = packColumns([block("a", 10), block("b", 10)], 2, 0, 56);
    assert.equal(rows, 10);
    const single = packColumns([block("a", 10), block("b", 10)], 1, 0, 56);
    assert.equal(single.rows, 20);
});

test("duas colunas abrem uma calha entre si; uma coluna nao", () => {
    const two = packColumns([block("a", 4)], 2, 0, 56);
    assert.equal(two.widgets[0].cell.w, 27);
    const one = packColumns([block("a", 4)], 1, 0, 56);
    assert.equal(one.widgets[0].cell.w, 56);
});

test("o cabecalho fica acima das colunas, e nenhum painel sobe nele", () => {
    const { widgets } = packColumns([block("a", 4), block("b", 4)], 2, 7, 56);
    for (const w of widgets) assert.ok(w.cell.y >= 7);
});

test("as propriedades do painel sobrevivem ao empacotamento", () => {
    const { widgets } = packColumns([block("barra", 4)], 2, 0, 56);
    assert.equal(widgets[0].module, "m");
    assert.equal(widgets[0].islandName, "barra");
});

test("sem painel nenhum, a pagina tem a altura do cabecalho e nada mais", () => {
    const { widgets, rows } = packColumns([], 2, 7, 56);
    assert.deepEqual(widgets, []);
    assert.equal(rows, 7);
});

// --- 0.528: crescer nao pode remexer a colocacao ----------------------
//
// O defeito que isto fecha apareceu num render da 0.527, nao num
// raciocinio: abrir a linha de renomear de UM painel mandava outro
// painel, que ninguem tocou, para a outra coluna.
test("um painel que cresce não muda a coluna de nenhum outro", () => {
    const blocks = [
        { widget: { n: "a" }, rows: 12 },
        { widget: { n: "b" }, rows: 12 },
        { widget: { n: "c" }, rows: 12 },
    ];
    const colunaDe = (packed) => {
        const out = {};
        for (const w of packed.widgets) out[w.n] = w.cell.x;
        return out;
    };

    const parado = colunaDe(packColumns(blocks, 2, 7, 60));

    // O mesmo config, com "a" aberto. As colunas têm de ser as MESMAS.
    const crescido = packColumns(
        blocks.map((b) => (b.widget.n === "a" ? Object.assign({}, b, { grow: 4 }) : b)),
        2, 7, 60);

    assert.deepStrictEqual(colunaDe(crescido), parado,
        "abrir um painel moveu outro de coluna");
});

test("o que cresce empurra para baixo só quem está abaixo dele, na coluna dele", () => {
    const blocks = [
        { widget: { n: "a" }, rows: 12, grow: 4 }, // coluna 0
        { widget: { n: "b" }, rows: 12 },          // coluna 1
        { widget: { n: "c" }, rows: 12 },          // coluna 0, abaixo de "a"
        { widget: { n: "d" }, rows: 12 },          // coluna 1, abaixo de "b"
    ];
    const packed = packColumns(blocks, 2, 7, 60);
    const y = {};
    const h = {};
    for (const w of packed.widgets) { y[w.n] = w.cell.y; h[w.n] = w.cell.h; }

    assert.strictEqual(h.a, 15, "o painel aberto é o único que fica mais alto");
    assert.strictEqual(h.c, 11, "o de baixo não muda de altura, só de lugar");
    assert.strictEqual(y.c, y.a + 16, "e desce exatamente o que o de cima cresceu");
    assert.strictEqual(y.d, y.b + 12, "a outra coluna não sente nada");
});

test("a altura da página conta o crescimento da coluna certa", () => {
    const base = [
        { widget: { n: "a" }, rows: 12 },
        { widget: { n: "b" }, rows: 12 },
    ];
    const parado = packColumns(base, 2, 7, 60);
    const crescido = packColumns(
        [Object.assign({}, base[0], { grow: 4 }), base[1]], 2, 7, 60);

    assert.strictEqual(parado.rows, 19);
    assert.strictEqual(crescido.rows, 23, "a página cresce com o painel aberto");
});

test("sem grow, nada muda em relação a como era antes da 0.528", () => {
    const blocks = [
        { widget: { n: "a" }, rows: 12 },
        { widget: { n: "b" }, rows: 16 },
        { widget: { n: "c" }, rows: 12 },
    ];
    const packed = packColumns(blocks, 2, 7, 60);
    assert.deepStrictEqual(
        packed.widgets.map((w) => [w.n, w.cell.x, w.cell.y, w.cell.h]),
        [["a", 0, 7, 11], ["b", 30, 7, 15], ["c", 0, 19, 11]]);
    assert.strictEqual(packed.rows, 31);
});
