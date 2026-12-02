import { test } from "node:test";
import assert from "node:assert/strict";
import {
    defaultIsland, islandEnabled, enabledIslands, copyIslandName,
    freeOffsetNear, keybindsMentioning, validateIslandSet, parseIslandSetValue,
} from "../../core/config-shape.mjs";

const bar = (over = {}) => Object.assign(defaultIsland("barra"), over);

test("ausente conta como ligada: islands antigas nao somem nesta versao", () => {
    assert.equal(islandEnabled({}), true);
    assert.equal(islandEnabled({ enabled: true }), true);
    assert.equal(islandEnabled({ enabled: false }), false);
    const config = { islands: [bar(), Object.assign(bar(), { name: "off", enabled: false })] };
    assert.deepEqual(enabledIslands(config).map((i) => i.name), ["barra"]);
});

test("desvestir voltou a ser possivel, e so a string vazia", () => {
    // O limite medido na 0.521: `set page ""` era recusado, entao vestir
    // uma island nao tinha volta a nao ser apagando e criando de novo.
    const config = { islands: [bar()], pages: { dash: {} } };
    assert.equal(validateIslandSet("page", "", config), null);
    assert.equal(validateIslandSet("page", "dash", config), null);
    assert.ok(validateIslandSet("page", "naoexiste", config),
        "uma page que nao existe continua recusada: vazio e um estado, erro de digitacao nao");
});

test("enabled so aceita booleano, pelo caminho da CLI", () => {
    const config = { islands: [bar()], pages: {} };
    assert.equal(validateIslandSet("enabled", parseIslandSetValue("enabled", "false"), config), null);
    assert.equal(validateIslandSet("enabled", parseIslandSetValue("enabled", "true"), config), null);
    assert.ok(validateIslandSet("enabled", parseIslandSetValue("enabled", "talvez"), config));
    assert.ok(validateIslandSet("enabled", parseIslandSetValue("enabled", "1"), config));
});

test("o nome da copia nao usa sublinhado, que a regra de segmento recusa", () => {
    // A 14.5 fala em "_copia", mas a 14.7 diz que o nome e endereco e
    // segue a regra de segmento — e sublinhado nao passa nela. Entre
    // escrever a letra da 14.5 e manter o nome chamavel pela CLI, o nome
    // chamavel ganha.
    const config = { islands: [bar()] };
    assert.equal(copyIslandName(config, "barra"), "barra-copia");
    assert.ok(!copyIslandName(config, "barra").includes("_"));
});

test("copiar a copia nao devolve o mesmo nome duas vezes", () => {
    const config = { islands: [bar(), Object.assign(bar(), { name: "barra-copia" })] };
    assert.equal(copyIslandName(config, "barra"), "barra-copia2");
});

test("a copia cai num lugar livre, nao em cima da original", () => {
    // 1c.6: islands nao se sobrepoem. Mesma ancora e mesmo deslocamento e
    // exatamente sobreposicao.
    const original = bar({ anchor: { top: true }, offset: { x: 0, y: 0 }, size: { w: 8, h: 3 } });
    const config = { islands: [original] };
    assert.deepEqual(freeOffsetNear(config, original), { x: 0, y: 3 });

    // Com o lugar de baixo ja ocupado, desce mais um.
    const config2 = { islands: [original, bar({ name: "c", anchor: { top: true }, offset: { x: 0, y: 3 }, size: { w: 8, h: 3 } })] };
    assert.deepEqual(freeOffsetNear(config2, original), { x: 0, y: 6 });
});

test("ancorada em baixo, a copia sobe: somar iria para fora da tela", () => {
    const original = bar({ anchor: { bottom: true }, offset: { x: 0, y: 0 }, size: { w: 8, h: 3 } });
    assert.deepEqual(freeOffsetNear({ islands: [original] }, original), { x: 0, y: -3 });
});

test("uma ancora diferente nao conta como ocupada", () => {
    // Uma island no topo e outra em baixo podem ter o mesmo deslocamento
    // sem se tocarem — o deslocamento parte de ancoras diferentes.
    const top = bar({ anchor: { top: true }, offset: { x: 0, y: 0 }, size: { w: 8, h: 3 } });
    const bottom = bar({ name: "b", anchor: { bottom: true }, offset: { x: 0, y: 3 }, size: { w: 8, h: 3 } });
    assert.deepEqual(freeOffsetNear({ islands: [top, bottom] }, top), { x: 0, y: 3 });
});

test("o aviso de renomear acha o keybind certo, e so ele", () => {
    const config = { hyprland: { keybinds: [
        { key: "SUPER + B", commands: ["vtnc island barra call dash"] },
        { key: "SUPER + C", commands: ["vtnc island barraca call dash"] },
        { key: "SUPER + D", commands: ["echo barra"] },
        { key: "SUPER + E", commands: ["kitty", "vtnc island barra end"] },
    ] } };
    assert.deepEqual(keybindsMentioning(config, "barra"), ["SUPER + B", "SUPER + E"],
        "'barraca' e um nome diferente, e um 'barra' solto num echo nao e uma chamada de island");
    assert.deepEqual(keybindsMentioning({}, "barra"), []);
});
