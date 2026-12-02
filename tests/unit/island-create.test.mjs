import { test } from "node:test";
import assert from "node:assert/strict";
import {
    defaultIsland, nextIslandName, islandNameProblem,
    listIslands, findIsland, ISLAND_SETTABLE_KEYS, validateIslandSet,
} from "../../core/config-shape.mjs";

test("uma island nova nasce visivel, nao solta no meio da tela", () => {
    const island = defaultIsland("barra");
    assert.equal(island.name, "barra");
    assert.ok(island.anchor.top, "sem ancora ela flutua, e o usuario nao acha o que criou");
    assert.equal(island.layer, "top");
    assert.equal(island.page, "",
        "sem page ela desenha o estado empty (14.3): a bolinha, que e visivel — adivinhar uma page existente a faria aparecer vestida de outra coisa");
});

test("o padrao de uma island nova passa na validacao que o `set` usa", () => {
    // Se o padrao nao passasse, `create` produziria uma island que o
    // proprio `set` recusaria depois — a tela editaria e nada gravaria.
    const island = defaultIsland("barra");
    const config = { islands: [island], pages: {} };
    for (const key of ISLAND_SETTABLE_KEYS) {
        if (island[key] === undefined || key === "page") continue;
        assert.equal(validateIslandSet(key, island[key], config), null,
            `o padrao reprovou em ${key}`);
    }
});

test("LIMITE CONHECIDO: `set page` nao aceita vazio, entao nao da para desvestir", () => {
    // `page: ""` e o estado em que uma island nasce, e `set page` recusa
    // "" porque nenhuma page se chama assim. Resultado: depois de vestir
    // uma island, nao ha caminho de volta para o estado empty a nao ser
    // apagar e criar de novo.
    //
    // Nao e defeito desta mudanca - `set page` sempre foi assim - mas so
    // agora passou a ser alcancavel, porque so agora islands nascem sem
    // page. Fica medido aqui para a 0.522 resolver junto com desativar,
    // em vez de alguem descobrir na tela.
    const config = { islands: [defaultIsland("barra")], pages: { dash: {} } };
    assert.equal(validateIslandSet("page", "dash", config), null);
    assert.ok(validateIslandSet("page", "", config),
        "se um dia isto passar a devolver null, o limite acima foi resolvido e este teste deve virar o contrario");
});

test("o nome automatico procura o primeiro livre, nao conta quantas existem", () => {
    assert.equal(nextIslandName({ islands: [] }), "island1");
    assert.equal(nextIslandName({ islands: [{ name: "island1" }] }), "island2");
    // Apagar do meio e criar de novo: contar daria "island3", que ja existe.
    assert.equal(nextIslandName({ islands: [{ name: "island2" }, { name: "island3" }] }), "island1");
    assert.equal(nextIslandName({}), "island1");
});

test("o nome e endereco, entao segue a regra de segmento", () => {
    // A CLI procura a island por este nome e um keybind do usuario pode
    // cita-lo: um nome com espaco funcionaria no JSON e quebraria na
    // linha de comando.
    assert.equal(islandNameProblem("barra"), null);
    assert.equal(islandNameProblem("barra-de-cima"), null);
    for (const bad of ["", undefined, "Barra", "minha island", "2barra", "barra.cima", "barra_cima"])
        assert.ok(islandNameProblem(bad), `${JSON.stringify(bad)} nao podia passar`);
});

test("criar e apagar mexem so na lista de islands", () => {
    let config = { islands: [], pages: { dash: { grid: {}, widgets: [] } } };
    config = { ...config, islands: [...config.islands, defaultIsland("barra")] };
    assert.equal(listIslands(config).length, 1);
    assert.ok(findIsland(config, "barra"));

    config = { ...config, islands: config.islands.filter((i) => i.name !== "barra") };
    assert.equal(listIslands(config).length, 0);
    assert.ok(config.pages.dash,
        "apagar a island nao pode levar a page junto: ela e reutilizavel (1b.3) e pode estar em outras");
});
