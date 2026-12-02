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
