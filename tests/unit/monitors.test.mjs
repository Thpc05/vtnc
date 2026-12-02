import { test } from "node:test";
import assert from "node:assert/strict";
import {
    monitorEntry, defaultMonitorEntry, islandAllowedOn, islandsForMonitor,
    validateMonitorSet, parseMonitorSetValue, MONITOR_POLICIES, defaultIsland,
} from "../../core/config-shape.mjs";
import { cellSizePx, monitorFactor } from "../../core/grid.mjs";

const base = () => ({
    cell: { base: 8 },
    islands: [defaultIsland("barra"), defaultIsland("dock"), defaultIsland("osd")],
    monitors: {},
    pages: {},
});

test("uma tela nova aceita tudo: plugar um monitor nao faz a shell sumir dele", () => {
    // Mesmo principio da 4.3 para plugins: existir ja e querer. Se o
    // padrao fosse "nada", plugar uma tela deixaria o usuario numa tela
    // em branco sem saber por que.
    const config = base();
    assert.deepEqual(monitorEntry(config, "HDMI-9"), defaultMonitorEntry());
    assert.deepEqual(islandsForMonitor(config, "HDMI-9").map((i) => i.name),
        ["barra", "dock", "osd"]);
});

test("as tres politicas da 1c.4, e so elas", () => {
    assert.deepEqual(MONITOR_POLICIES, ["all", "block", "only"]);
    const config = base();
    assert.equal(validateMonitorSet("policy", "all", config), null);
    assert.ok(validateMonitorSet("policy", "allow", config));
    assert.ok(validateMonitorSet("policy", "", config));
});

test("block tira as escolhidas; only deixa so elas", () => {
    const blocked = base();
    blocked.monitors["DP-1"] = { policy: "block", islands: ["dock"] };
    assert.deepEqual(islandsForMonitor(blocked, "DP-1").map((i) => i.name), ["barra", "osd"]);

    const only = base();
    only.monitors["DP-1"] = { policy: "only", islands: ["dock"] };
    assert.deepEqual(islandsForMonitor(only, "DP-1").map((i) => i.name), ["dock"]);

    // A mesma lista com a politica trocada da o complemento: e isso que
    // torna os dois modos previsiveis em vez de duas regras soltas.
    assert.deepEqual(
        islandsForMonitor(blocked, "DP-1").map((i) => i.name).concat(
            islandsForMonitor(only, "DP-1").map((i) => i.name)).sort(),
        ["barra", "dock", "osd"]);
});

test("a politica nao ressuscita uma island desativada", () => {
    // Duas peneiras em sequencia, e nao uma escolha entre elas: "only
    // dock" numa tela nao pode religar uma dock que o usuario desligou.
    const config = base();
    config.islands[1].enabled = false;
    config.monitors["DP-1"] = { policy: "only", islands: ["dock"] };
    assert.deepEqual(islandsForMonitor(config, "DP-1").map((i) => i.name), []);
});

test("o fator multiplica a celula base so naquela tela", () => {
    const config = base();
    config.monitors["DP-1"] = { factor: 1.5 };
    assert.equal(monitorFactor(config, "DP-1"), 1.5);
    assert.equal(cellSizePx(config, "DP-1"), 12);
    assert.equal(cellSizePx(config, "DP-2"), 8, "uma tela sem fator nao e afetada pela vizinha");
});

test("um fator que faria a shell sumir e recusado", () => {
    // Zero some com tudo e negativo inverte a geometria: os dois sao
    // irrecuperaveis sem editar o JSON a mao, que e o que esta etapa veio
    // evitar.
    const config = base();
    for (const bad of [0, -1, -0.5, "1.5", NaN, Infinity])
        assert.ok(validateMonitorSet("factor", bad, config), `${bad} nao podia passar`);
    assert.ok(validateMonitorSet("factor", 5, config), "acima de 4x nenhuma tela mostra a island");
    assert.equal(validateMonitorSet("factor", 0.5, config), null);
    assert.equal(validateMonitorSet("factor", 4, config), null);
});

test("uma lista que nomeia island inexistente e recusada", () => {
    // Uma lista com um nome errado nao avisa nada sozinha: ela so nao faz
    // o que o usuario queria, e ele procura o defeito em outro lugar.
    const config = base();
    assert.equal(validateMonitorSet("islands", ["barra"], config), null);
    assert.equal(validateMonitorSet("islands", [], config), null);
    assert.ok(validateMonitorSet("islands", ["fantasma"], config));
    assert.ok(validateMonitorSet("islands", "barra", config), "tem de ser lista, nao string");
    assert.ok(validateMonitorSet("islands", [1], config));
});

test("o caminho da CLI: texto vira valor com o tipo certo", () => {
    const config = base();
    assert.equal(parseMonitorSetValue("factor", "1.25"), 1.25);
    assert.deepEqual(parseMonitorSetValue("islands", '["barra"]'), ["barra"]);
    assert.equal(parseMonitorSetValue("islands", "nao e json"), undefined);
    assert.ok(validateMonitorSet("islands", parseMonitorSetValue("islands", "nao e json"), config));
    assert.equal(parseMonitorSetValue("policy", "only"), "only");
});

test("uma chave que nao existe e recusada com a lista do que existe", () => {
    const problem = validateMonitorSet("escala", 2, base());
    assert.match(problem, /factor/);
    assert.match(problem, /policy/);
});

test("islandAllowedOn responde por island, nao so em bloco", () => {
    const config = base();
    config.monitors["DP-1"] = { policy: "block", islands: ["dock"] };
    assert.equal(islandAllowedOn(config, "DP-1", "barra"), true);
    assert.equal(islandAllowedOn(config, "DP-1", "dock"), false);
    assert.equal(islandAllowedOn(config, "DP-9", "dock"), true);
});
