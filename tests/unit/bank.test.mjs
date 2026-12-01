import { test } from "node:test";
import assert from "node:assert/strict";
import {
    readIndex, bankEntry, validateBankEntry, pluginPathInBank,
    sparsePatterns, cloneArgs, fetchArgs, resetArgs,
    BANK_INDEX_FILE, BANK_PREVIEW_DIR,
} from "../../core/bank.mjs";

const GOOD = {
    id: "shapes", title: "Shapes", author: "ninguem", summary: "Formas.",
    created: "2026-11-01", updated: "2026-12-01",
    capabilities: ["abre processo"], preview: "previews/shapes.png",
};

const wrap = (plugins) => JSON.stringify({ plugins });

test("uma entrada boa entra com a pasta derivada do id", () => {
    const index = readIndex(wrap([GOOD]));
    assert.deepEqual(index.problems, []);
    assert.equal(index.entries.length, 1);
    assert.equal(index.entries[0].path, "plugins/shapes",
        "a pasta e DERIVADA do id e nunca lida do indice: um indice que a escolhesse poderia escolher ../../algo");
    assert.equal(bankEntry(index, "shapes").title, "Shapes");
    assert.equal(bankEntry(index, "naoexiste"), null);
});

test("uma entrada podre e descartada, e as boas ficam", () => {
    const index = readIndex(wrap([GOOD, { id: "PODRE" }, Object.assign({}, GOOD, { id: "dials" })]));
    assert.deepEqual(index.entries.map((e) => e.id), ["shapes", "dials"],
        "um registro mal escrito nao pode esconder o banco todo (mesma regra da 3.4d)");
    assert.equal(index.problems.length, 1);
    assert.match(index.problems[0], /PODRE/, "o motivo tem de nomear quem caiu");
});

test("o mesmo id duas vezes: o segundo cai", () => {
    const index = readIndex(wrap([GOOD, Object.assign({}, GOOD, { title: "Outro" })]));
    assert.equal(index.entries.length, 1);
    assert.equal(index.entries[0].title, "Shapes");
    assert.match(index.problems[0], /duas vezes/);
});

test("as datas sao obrigatorias e tem forma", () => {
    // O Theo escolheu nao fixar versao: `created` e `updated` sao o que
    // sobra para o usuario saber o que esta baixando. Sem forma, nao
    // servem nem para ordenar.
    for (const bad of ["ontem", "2026-13-01", "01/11/2026", "", undefined, 20261101])
        assert.ok(validateBankEntry(Object.assign({}, GOOD, { created: bad })).length > 0,
            `created=${JSON.stringify(bad)} nao podia passar`);
    assert.deepEqual(validateBankEntry(Object.assign({}, GOOD, { created: "2026-01-09" })), []);
});

test("um preview nao pode sair do banco", () => {
    for (const bad of ["/etc/passwd", "../../fora.png", "previews/../../fora.png"])
        assert.ok(validateBankEntry(Object.assign({}, GOOD, { preview: bad })).length > 0,
            `preview=${bad} nao podia passar`);
    assert.deepEqual(validateBankEntry(Object.assign({}, GOOD, { preview: "previews/a.png" })), []);
});

test("preview e capabilities sao opcionais", () => {
    const sem = Object.assign({}, GOOD);
    delete sem.preview;
    delete sem.capabilities;
    const index = readIndex(wrap([sem]));
    assert.deepEqual(index.problems, []);
    assert.equal(index.entries[0].preview, "");
    assert.deepEqual(index.entries[0].capabilities, []);
});

test("um indice que nao e JSON, ou nao tem a forma, nao lanca", () => {
    for (const raw of ["nao e json", "", "[]", "{}", 'null', '{"plugins":"nao"}']) {
        const index = readIndex(raw);
        assert.deepEqual(index.entries, []);
        assert.equal(index.problems.length, 1, `raw=${JSON.stringify(raw)} tinha de dar UM motivo`);
    }
});

test("o checkout esparso traz o indice e os previews, e so os plugins instalados", () => {
    assert.deepEqual(sparsePatterns([]), [BANK_INDEX_FILE, BANK_PREVIEW_DIR],
        "sem nada instalado, a pagina ainda desenha o banco inteiro — e esse e o ponto");
    assert.deepEqual(sparsePatterns(["shapes", "dials"]),
        [BANK_INDEX_FILE, BANK_PREVIEW_DIR, "plugins/shapes", "plugins/dials"]);
    assert.equal(pluginPathInBank("x"), "plugins/x");
});

test("atualizar e buscar e resetar, nunca pull", () => {
    // Medido na 0.517: num clone raso, `pull --ff-only` recusa com "Not
    // possible to fast-forward" assim que o banco ganha um commit novo.
    const args = [...cloneArgs("u", "d"), ...fetchArgs(), ...resetArgs()];
    assert.ok(!args.includes("pull"), "a copia local e cache: nao ha nada para fundir");
    assert.ok(cloneArgs("u", "d").includes("--sparse"));
    assert.ok(cloneArgs("u", "d").includes("--depth"));
});
