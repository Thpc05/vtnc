import test from "node:test";
import assert from "node:assert/strict";
import {
    PRESET_SLICES, SLICE_NAMES, sliceOfPage, validateSliceName, validatePresetName,
    buildPreset, presetSlices, presetHasSlice, validatePreset, applyPreset,
    buildAppliedRecord, revertProblem, revertSlice, PRESET_FORMAT,
} from "../../core/presets.mjs";

const config = () => ({
    cell: { base: 8 },
    monitors: { "HDMI-A-2": { factor: 1.5, policy: "all", islands: [] } },
    islands: [{ name: "barra", page: "bar" }],
    pages: { bar: { grid: { cols: 10, rows: 4 }, widgets: [] } },
    autohide: { enabled: false, mode: "always", distance: 2 },
    hyprland: { enabled: true, keybinds: [{ key: "SUPER + B", commands: [] }] },
    plugins: { "vtnc.clock": { enabled: true } },
    theme: { mode: "dark", scheme: "scheme-tonal-spot", colors: { light: {}, dark: {} } },
});

test("cada página que edita config tem uma fatia, e cada fatia uma página", () => {
    for (const entry of PRESET_SLICES) {
        assert.equal(sliceOfPage(entry.page), entry.slice);
        assert.ok(entry.keys.length > 0, `${entry.slice} não nomeia chave nenhuma`);
    }
    // As páginas que NÃO editam config não podem ter fatia: um Revert ali
    // seria um botão sem significado.
    for (const page of ["About", "Services", "Dependencies", "Presets"])
        assert.equal(sliceOfPage(page), null, `${page} não deveria ter fatia`);
});

test("as fatias cobrem toda chave de config, e nenhuma duas vezes", () => {
    const seen = [];
    for (const entry of PRESET_SLICES) for (const k of entry.keys) seen.push(k);
    assert.deepEqual([...seen].sort(), [...new Set(seen)].sort(),
        "uma chave aparece em duas fatias: aplicar uma desfaria a outra");
    // Contra esquecimento: uma chave nova em defaultConfig sem fatia
    // ficaria fora de todo preset, calada.
    assert.deepEqual(seen.slice().sort(),
        ["autohide", "cell", "hyprland", "islands", "monitors", "pages", "plugins", "theme"]);
});

test("um nome de preset não pode escapar da pasta", () => {
    assert.ok(validatePresetName("../config"));
    assert.ok(validatePresetName("a/b"));
    assert.ok(validatePresetName(".oculto"));
    assert.ok(validatePresetName(""));
    assert.ok(validatePresetName(" espaço na frente"));
    assert.equal(validatePresetName("Meu preset 1"), null);
    assert.equal(validatePresetName("escuro_compacto-2"), null);
});

test("salvar parcial guarda só as fatias pedidas", () => {
    const p = buildPreset(config(), ["islands", "appearance"], "2026-12-04T00:00:00.000Z");
    assert.equal(p.format, PRESET_FORMAT);
    assert.deepEqual(presetSlices(p), ["islands", "appearance"]);
    assert.deepEqual(Object.keys(p.data).sort(), ["autohide", "islands", "theme"]);
    assert.equal("pages" in p.data, false);
    assert.equal("hyprland" in p.data, false);
});

test("uma fatia salva VAZIA é diferente de uma fatia não salva", () => {
    // É nisto que a 6.2 se apoia: aplicar um preset que salvou "islands"
    // sem nenhuma island tem de APAGAR as islands, e não deixá-las.
    const vazio = Object.assign(config(), { islands: [] });
    const p = buildPreset(vazio, ["islands"], "2026-12-04T00:00:00.000Z");
    assert.ok(presetHasSlice(p, "islands"));

    const atual = config();
    assert.equal(atual.islands.length, 1);
    const depois = applyPreset(atual, p);
    assert.deepEqual(depois.islands, [], "a fatia salva vazia tinha de esvaziar");
    assert.deepEqual(depois.pages, atual.pages, "e não tocar no que não estava no preset");
});

test("aplicar aplica tudo o que o preset contém, e nada além (6.2)", () => {
    const origem = config();
    origem.theme.mode = "light";
    origem.islands = [{ name: "outra", page: "" }];
    const p = buildPreset(origem, ["islands", "appearance"], "2026-12-04T00:00:00.000Z");

    const alvo = config();
    const depois = applyPreset(alvo, p);
    assert.deepEqual(depois.islands, [{ name: "outra", page: "" }]);
    assert.equal(depois.theme.mode, "light");
    assert.deepEqual(depois.hyprland, alvo.hyprland, "keybinds ficaram intocados");
    assert.deepEqual(depois.pages, alvo.pages, "pages ficaram intocadas");
    assert.notEqual(depois, alvo, "aplicar devolve config nova, não muda a antiga");
});

test("um preset de formato desconhecido é recusado com motivo legível", () => {
    assert.equal(validatePreset(buildPreset(config(), ["islands"])), null);
    assert.match(validatePreset({ format: 99, slices: [], data: {} }), /format 99/);
    assert.match(validatePreset({ format: PRESET_FORMAT, data: {} }), /which parts/);
    assert.match(validatePreset({ format: PRESET_FORMAT, slices: [] }), /no contents/);
    assert.match(validatePreset({ format: PRESET_FORMAT, slices: ["lua"], data: {} }), /unknown part/);
    assert.match(validatePreset(null), /not a preset/);
    assert.ok(validateSliceName("islands") === null);
});

// --- Revert -----------------------------------------------------------

test("sem preset aplicado, todo Revert está indisponível e diz por quê", () => {
    for (const slice of SLICE_NAMES) {
        const why = revertProblem(null, slice);
        assert.match(why, /no preset has been applied/);
    }
});

test("o Revert de uma fatia que o preset não trazia diz isso, nomeando o preset", () => {
    const p = buildPreset(config(), ["islands"], "2026-12-04T00:00:00.000Z");
    const rec = buildAppliedRecord("Escuro", p, "2026-12-04T01:00:00.000Z");

    assert.equal(revertProblem(rec, "islands"), null, "a fatia salva pode voltar");
    assert.match(revertProblem(rec, "keybinds"), /"Escuro" did not include this part/);
});

test("o Revert devolve só a sua fatia, e deixa o resto como está", () => {
    const original = config();
    const p = buildPreset(original, ["islands", "keybinds"], "2026-12-04T00:00:00.000Z");
    const rec = buildAppliedRecord("Escuro", p, "2026-12-04T01:00:00.000Z");

    // O usuário mexeu em tudo depois de aplicar.
    const mexido = config();
    mexido.islands = [{ name: "nova", page: "" }];
    mexido.hyprland = { enabled: false, keybinds: [] };
    mexido.pages = { outra: { grid: { cols: 1, rows: 1 }, widgets: [] } };

    const { config: depois, problem } = revertSlice(mexido, rec, "islands");
    assert.equal(problem, null);
    assert.deepEqual(depois.islands, original.islands, "as islands voltaram");
    assert.deepEqual(depois.hyprland, mexido.hyprland,
        "os keybinds NÃO voltaram: o Revert é por página, não global");
    assert.deepEqual(depois.pages, mexido.pages, "e pages, que nem estava no preset, ficou");
});

test("o Revert não mexe na config quando está indisponível", () => {
    const mexido = config();
    const { config: depois, problem } = revertSlice(mexido, null, "islands");
    assert.ok(problem);
    assert.equal(depois, mexido, "devolveu a mesma config, sem cópia silenciosa");
});

test("um registro de aplicação corrompido conta como nenhum", () => {
    const rec = buildAppliedRecord("Quebrado", { format: 99 }, "2026-12-04T01:00:00.000Z");
    assert.match(revertProblem(rec, "islands"), /no preset has been applied/);
});
