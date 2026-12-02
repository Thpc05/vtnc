// Camada 1 da 0.524: os tokens de cor e como eles viram cor.
//
// Tudo aqui e puro. O matugen nao e chamado: ele entra como um objeto de
// mentira com a forma MEDIDA da saida real (`colors[papel][modo].color`
// e `palettes[paleta][tom].color`, matugen 4.2.0). O teste contra o
// binario de verdade e da camada 3.
import { test } from "node:test";
import assert from "node:assert/strict";
import {
    TOKENS, TOKEN_NAMES, TOKEN_GROUPS, tokenMeta, tokensInGroup,
    defaultSpec, specColor, resolveToken, resolveAll,
    describeSpec, specProblem, rolesIn, palettesIn, tonesIn, isHexColor,
} from "../../core/tokens.mjs";

const MATUGEN = {
    colors: {
        primary: { dark: { color: "#99ccfa" }, light: { color: "#2d628f" } },
        surface: { dark: { color: "#101418" }, light: { color: "#f8f9ff" } },
        on_surface: { dark: { color: "#e0e2e8" }, light: { color: "#191c20" } },
        error: { dark: { color: "#ffb4ab" }, light: { color: "#ba1a1a" } },
    },
    palettes: {
        primary: { 0: { color: "#000000" }, 40: { color: "#2d628f" }, 90: { color: "#cde5ff" } },
        neutral: { 50: { color: "#747779" } },
    },
};

test("a tabela esta inteira e sem token repetido", () => {
    assert.equal(TOKENS.length, 38);
    assert.equal(new Set(TOKEN_NAMES).size, 38);
    for (const entry of TOKENS) {
        assert.ok(entry.title, `${entry.token} sem titulo`);
        assert.ok(TOKEN_GROUPS.includes(entry.group), `${entry.token} num grupo que nao existe`);
        assert.ok(entry.role, `${entry.token} sem papel M3`);
        assert.ok(isHexColor(entry.fallback), `${entry.token} sem reserva valida`);
    }
    // Os cinco grupos cobrem a tabela inteira: um token orfao nao
    // apareceria em tela nenhuma, e a pagina de Appearance desenha por
    // grupo.
    let counted = 0;
    for (const group of TOKEN_GROUPS) counted += tokensInGroup(group).length;
    assert.equal(counted, 38);
});

test("sem matugen, cada token cai na reserva dele", () => {
    // O estado de uma instalacao nova. Uma shell que nasce invisivel ate
    // alguem gerar um tema nao e uma shell.
    const colors = resolveAll(null, {}, "dark");
    assert.equal(Object.keys(colors).length, 38);
    for (const entry of TOKENS)
        assert.equal(colors[entry.token], entry.fallback);
});

test("com matugen e sem spec, o token segue o papel M3 dele no modo", () => {
    assert.equal(resolveToken(MATUGEN, {}, "dark", "primary"), "#99ccfa");
    assert.equal(resolveToken(MATUGEN, {}, "light", "primary"), "#2d628f");
    assert.equal(resolveToken(MATUGEN, {}, "dark", "overSurface"), "#e0e2e8");
    assert.equal(defaultSpec("dark", "primary"), "dark:primary");
});

test("um papel que esta na tabela e nao na imagem cai na reserva, sem quebrar", () => {
    // `inverse_primary` nao existe no MATUGEN de mentira. Recusar ou
    // lancar aqui deixaria a shell sem cor por causa de uma imagem; cair
    // na reserva deixa a shell inteira de pe com um token fora do tom.
    const meta = tokenMeta("inversePrimary");
    assert.equal(resolveToken(MATUGEN, {}, "dark", "inversePrimary"), meta.fallback);
});

test("as quatro formas de spec", () => {
    assert.equal(resolveToken(MATUGEN, { dark: { primary: "#ff0000" } }, "dark", "primary"), "#ff0000");
    assert.equal(resolveToken(MATUGEN, { dark: { primary: "tone:primary:90" } }, "dark", "primary"), "#cde5ff");
    assert.equal(resolveToken(MATUGEN, { dark: { primary: "light:primary" } }, "dark", "primary"), "#2d628f");
    assert.equal(resolveToken(MATUGEN, { dark: { background: "oled" } }, "dark", "background"), "#000000");
    assert.equal(resolveToken(MATUGEN, { light: { background: "oled" } }, "light", "background"), "#ffffff");
});

test("um spec de um modo nao vaza para o outro", () => {
    const colors = { dark: { primary: "#ff0000" } };
    assert.equal(resolveToken(MATUGEN, colors, "dark", "primary"), "#ff0000");
    assert.equal(resolveToken(MATUGEN, colors, "light", "primary"), "#2d628f");
});

test("follows: a moldura segue o fundo ate alguem escolher", () => {
    assert.equal(tokenMeta("frame").follows, "background");
    assert.equal(
        resolveToken(MATUGEN, {}, "dark", "frame"),
        resolveToken(MATUGEN, {}, "dark", "background"));
    // E para de seguir no instante em que tem spec proprio.
    assert.equal(resolveToken(MATUGEN, { dark: { frame: "#123456" } }, "dark", "frame"), "#123456");
    // Mas um spec no SEGUIDO continua chegando no seguidor: e isso que
    // faz "a moldura acompanha o fundo" valer de verdade.
    assert.equal(resolveToken(MATUGEN, { dark: { background: "oled" } }, "dark", "frame"), "#000000");
});

test("um spec malformado resolve para a reserva em vez de quebrar", () => {
    const meta = tokenMeta("primary");
    assert.equal(specColor(MATUGEN, "dark", "banana"), "");
    assert.equal(specColor(MATUGEN, "dark", "tone:naoexiste:40"), "");
    assert.equal(specColor(null, "dark", "dark:primary"), "");
    // Um spec invalido que ja esteja no config.json - escrito a mao, ou
    // sobrevivente de uma versao antiga - nao pode deixar a shell sem
    // cor: ele cai no padrao do token.
    assert.equal(resolveToken(MATUGEN, { dark: { primary: "banana" } }, "dark", "primary"), "#99ccfa");
    assert.equal(resolveToken(null, { dark: { primary: "banana" } }, "dark", "primary"), meta.fallback);
});

test("um token que nao existe devolve a cor-aviso, e nao undefined", () => {
    // Magenta berrante de proposito: se isto aparecer na tela, e para
    // ser impossivel de nao ver.
    assert.equal(resolveToken(MATUGEN, {}, "dark", "naoexiste"), "#ff00ff");
    assert.equal(tokenMeta("naoexiste"), null);
});

test("specProblem recusa a forma errada, e so a forma", () => {
    assert.equal(specProblem(""), null);
    assert.equal(specProblem("oled"), null);
    assert.equal(specProblem("#aabbcc"), null);
    assert.equal(specProblem("dark:primary"), null);
    assert.equal(specProblem("tone:primary:40"), null);
    // Um papel que a imagem de HOJE nao tem e aceito: ele pode vir na
    // proxima imagem, e recusar aqui impediria configurar o tema antes
    // de gerar.
    assert.equal(specProblem("dark:um_papel_qualquer"), null);

    assert.match(specProblem("#xyz"), /#rrggbb/);
    assert.match(specProblem("tone:primary"), /tone:<palette>:<tone>/);
    assert.match(specProblem("tone:primary:quarenta"), /tone number/);
    assert.match(specProblem("dark:"), /needs a role name/);
    assert.match(specProblem("banana"), /is not a spec/);
    assert.match(specProblem(42), /must be text/);
});

test("as recusas estao em ingles, porque o usuario as le", () => {
    for (const bad of ["#xyz", "banana", "tone:primary", "dark:"])
        assert.doesNotMatch(specProblem(bad), /\bnao\b|\bprecisa\b|\bfalta\b/);
});

test("describeSpec fala a lingua do usuario, nao a do arquivo", () => {
    assert.equal(describeSpec(""), "Auto");
    assert.equal(describeSpec("oled"), "Pure black / white");
    assert.equal(describeSpec("#AABBCC"), "#aabbcc");
    assert.equal(describeSpec("dark:on_surface_variant"), "Dark · On Surface Variant");
    assert.equal(describeSpec("tone:neutral_variant:40"), "Neutral Variant · tone 40");
});

test("o que a imagem ofereceu sai do arquivo, e nao de uma lista escrita a mao", () => {
    // Uma lista fixa esconderia um papel novo de uma versao nova do
    // matugen, e a pagina de Appearance deixaria de oferecer o que
    // existe.
    assert.deepEqual(rolesIn(MATUGEN), ["error", "on_surface", "primary", "surface"]);
    assert.deepEqual(palettesIn(MATUGEN), ["neutral", "primary"]);
    assert.deepEqual(tonesIn(MATUGEN, "primary"), ["0", "40", "90"]);
    assert.deepEqual(rolesIn(null), []);
    assert.deepEqual(tonesIn(MATUGEN, "naoexiste"), []);
});
