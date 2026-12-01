// Camada 1 da 0.512: o manifesto, a varredura e o catalogo.
//
// O teste que importa aqui e o que monta um plugin INTEIRO numa pasta
// descartavel e manda a shell varrer: e a unica forma de provar que o
// mecanismo nao e so para o vtnc. O mesmo plugin descartavel serve para
// provar a recusa por faixa de API, que e a promessa que mais importa
// quando a shell atualizar e o plugin de terceiro nao acompanhar.

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, readdirSync, existsSync, mkdirSync, writeFileSync, rmSync, mkdtempSync } from "node:fs";
import { join, dirname } from "node:path";
import { tmpdir } from "node:os";
import { fileURLToPath } from "node:url";

import {
    PLUGIN_API_MIN, PLUGIN_API_CURRENT, apiCompatible,
    validateManifest, validateModuleMeta, validateFaceMeta, validateServiceMeta,
} from "../../core/plugin-manifest.mjs";
import { loadableUrl } from "../../core/shell-url.mjs";
import {
    buildCatalog, moduleMeta, moduleEntry, facesOf, faceMeta, defaultFaceOf,
    resolvedFaceUrl, moduleUrl, providesOf, optionSchemaOf, placeableModules,
    isPlaceableModule, moduleIds, FRAMEWORK_PROPERTIES,
    servicesOf, serviceIds, serviceUrl, serviceTitle, serviceEntry,
} from "../../core/plugin-catalog.mjs";
import { readPlugin, scanPlugins, loadCatalog } from "../../cli/lib/plugins.js";
import { commandsOf, commandEntry, RESERVED_NAMESPACES, optionsScreenOf } from "../../core/plugin-catalog.mjs";
import { OPTIONS_SCREEN_MAX_ROWS } from "../../core/plugin-manifest.mjs";
import { optionWriteProblem } from "../../core/face-schema.mjs";
import {
    defaultConfig, defaultPluginEntry, pluginEntry, pluginEnabled,
    pluginSettings, disabledPlugins,
} from "../../core/config-shape.mjs";

const repoRoot = join(dirname(fileURLToPath(import.meta.url)), "..", "..");

// ---- o manifesto ----

const GOOD = { id: "shapes", version: "1.0.0", pluginApi: 1, author: "user8",
    modules: [], faces: [], services: ["services/pulse"] };

test("um manifesto bom passa, e cada campo errado reprova por si", () => {
    assert.equal(validateManifest(GOOD).ok, true);
    const cases = [
        [{ id: "Shapes" }, /id/],
        [{ id: "user8.shapes" }, /sem ponto/],
        [{ version: "1.0" }, /semver/],
        [{ pluginApi: "1" }, /inteiro/],
        [{ author: "" }, /author/],
        [{ modules: "modules/clock" }, /lista/],
        [{ modules: ["/etc/passwd"] }, /absoluto/],
        [{ modules: ["../../fora"] }, /sair da pasta/],
        [{ faces: ["file:///tmp/x"] }, /URL/],
        // 0.513: services passou a ser lista de PASTAS, como modules e
        // faces. Uma pasta de nome so ("clock") e um caminho valido — o que
        // nao e valido e sair do plugin.
        [{ services: ["../fora"] }, /sair da pasta/],
        [{ services: ["/etc"] }, /absoluto/],
        [{ services: "services/clock" }, /lista/],
    ];
    for (const [patch, pattern] of cases) {
        const result = validateManifest(Object.assign({}, GOOD, patch));
        assert.equal(result.ok, false, `${JSON.stringify(patch)} devia reprovar`);
        assert.ok(result.errors.some((error) => pattern.test(error)),
            `${JSON.stringify(patch)}: nenhum erro casou com ${pattern} (${result.errors.join("; ")})`);
    }
});

test("a faixa de API e fechada dos dois lados", () => {
    assert.equal(apiCompatible(PLUGIN_API_MIN), true);
    assert.equal(apiCompatible(PLUGIN_API_CURRENT), true);
    assert.equal(apiCompatible(PLUGIN_API_MIN - 1), false);
    assert.equal(apiCompatible(PLUGIN_API_CURRENT + 1), false);
    assert.equal(apiCompatible(1.5), false);
    assert.equal(apiCompatible("1"), false);
});

test("o meta de um module e o de uma face sao validados separados", () => {
    const module = { module: "clock", title: "Clock", component: "Clock.qml", defaultFace: "digital", services: [] };
    assert.equal(validateModuleMeta(module).ok, true);
    assert.equal(validateModuleMeta(Object.assign({}, module, { module: "vtnc.clock" })).ok, false,
        "o meta do module declara o nome LOCAL; o prefixo e do plugin");
    assert.equal(validateModuleMeta(Object.assign({}, module, { component: "Clock.js" })).ok, false);
    assert.equal(validateModuleMeta(Object.assign({}, module, { placeable: true })).ok, false,
        "placeable sem defaultCell nao diz de que tamanho o widget nasce");

    assert.equal(validateModuleMeta(Object.assign({}, module, { services: ["clock"] })).ok, false,
        "o module pede service pelo nome COMPLETO: ele pode usar o service de outro plugin (5.5)");
    assert.equal(validateModuleMeta(Object.assign({}, module, { services: ["vtnc.clock"] })).ok, true);

    const face = { face: "digital", module: "vtnc.clock", title: "Digital", component: "Digital.qml" };
    assert.equal(validateFaceMeta(face).ok, true);
    assert.equal(validateFaceMeta(Object.assign({}, face, { module: "clock" })).ok, false,
        "o meta da face declara o nome COMPLETO, porque ela pode vestir module de outro plugin");
});

test("o meta de um service pede o minimo, e nao aceita menos", () => {
    const service = { service: "clock", title: "Clock", component: "Clock.qml" };
    assert.equal(validateServiceMeta(service).ok, true);
    assert.equal(validateServiceMeta(Object.assign({}, service, { service: "vtnc.clock" })).ok, false,
        "o meta declara o nome LOCAL; o prefixo e do plugin");
    assert.equal(validateServiceMeta(Object.assign({}, service, { component: "Clock.js" })).ok, false);
    assert.equal(validateServiceMeta(Object.assign({}, service, { title: "" })).ok, false);
    assert.equal(validateServiceMeta(null).ok, false);
});

// A funcao de uma linha que e a fronteira do plugin (decisao 4.14). Ela
// tem teste proprio porque errar nela nao da erro nenhum: o componente so
// carrega noutro contexto de tipos, ve uma COPIA de cada singleton da
// shell, e tudo parece funcionar do lado dele.
test("o que esta na arvore da shell carrega relativo; o que esta fora, absoluto", () => {
    const shellDir = "/home/alguem/.config/quickshell/vtnc-dev";
    assert.equal(loadableUrl(`file://${shellDir}/modules/clock/Clock.qml`, shellDir, "../"),
        "../modules/clock/Clock.qml");
    assert.equal(loadableUrl("file:///opt/plugins/shapes/modules/hexclock/HexClock.qml", shellDir, "../"),
        "file:///opt/plugins/shapes/modules/hexclock/HexClock.qml");
    assert.equal(loadableUrl("", shellDir, "../"), "");
    // Um caminho que so COMECA parecido com o da shell nao e da shell.
    assert.equal(loadableUrl(`file://${shellDir}-outro/x/Y.qml`, shellDir, "../"),
        `file://${shellDir}-outro/x/Y.qml`);
});

// ---- o plugin descartavel ----

// 0.513: o plugin descartavel traz tambem a camada SERVICO. Antes o meta
// dele declarava usar um service que nao existia em lugar nenhum e isso
// passava calado, porque a shell resolvia service num switch interno — a
// declaracao nao era carregada por nada.
function writePlugin(root, { id = "shapes", pluginApi = 1, version = "1.0.0" } = {}) {
    mkdirSync(join(root, "modules/hexclock/faces/neon"), { recursive: true });
    mkdirSync(join(root, "services/pulse"), { recursive: true });
    writeFileSync(join(root, "plugin.json"), JSON.stringify({
        id, version, pluginApi, author: "user8",
        modules: ["modules/hexclock"],
        faces: ["modules/hexclock/faces/neon"],
        services: ["services/pulse"],
    }));
    writeFileSync(join(root, "services/pulse/meta.json"), JSON.stringify({
        service: "pulse", title: "Pulse", component: "Pulse.qml",
    }));
    writeFileSync(join(root, "services/pulse/Pulse.qml"), "import QtQml\nQtObject {}\n");
    writeFileSync(join(root, "modules/hexclock/meta.json"), JSON.stringify({
        module: "hexclock", title: "Hex clock", component: "HexClock.qml",
        services: [`${id}.pulse`], defaultFace: "neon", placeable: true, defaultCell: { w: 4, h: 2 },
        provides: [{ name: "time", kind: "string", doc: "A hora, como o module do vtnc entrega." }],
    }));
    writeFileSync(join(root, "modules/hexclock/HexClock.qml"), "import QtQuick\nItem {}\n");
    writeFileSync(join(root, "modules/hexclock/faces/neon/meta.json"), JSON.stringify({
        face: "neon", module: `${id}.hexclock`, title: "Neon", component: "Neon.qml",
        options: [{ key: "glow", kind: "toggle", title: "Glow", default: true }],
    }));
    writeFileSync(join(root, "modules/hexclock/faces/neon/Neon.qml"), "import QtQuick\nItem {}\n");
    return root;
}

function withTempPlugin(options, body) {
    const dir = mkdtempSync(join(tmpdir(), "vtnc-plugin-"));
    try {
        body(writePlugin(dir, options));
    } finally {
        rmSync(dir, { recursive: true, force: true });
    }
}

test("um plugin que a shell nunca viu carrega inteiro, so por estar no disco", () => {
    withTempPlugin({}, (root) => {
        const catalog = buildCatalog([readPlugin(root, false)]);
        assert.deepEqual(catalog.problems, []);
        assert.equal(catalog.plugins[0].compatible, true);
        assert.equal(catalog.plugins[0].loaded, true);
        assert.deepEqual(moduleIds(catalog), ["shapes.hexclock"]);
        assert.equal(defaultFaceOf(catalog, "shapes.hexclock"), "neon");
        assert.equal(moduleUrl(catalog, "shapes.hexclock"), `file://${root}/modules/hexclock/HexClock.qml`);
        assert.equal(resolvedFaceUrl(catalog, "shapes.hexclock", "neon"),
            `file://${root}/modules/hexclock/faces/neon/Neon.qml`);
        assert.deepEqual(placeableModules(catalog),
            [{ module: "shapes.hexclock", title: "Hex clock", defaultCell: { w: 4, h: 2 } }]);
        assert.equal(optionSchemaOf(catalog, "shapes.hexclock", "neon")[0].key, "glow");
    });
});

// ---- a camada servico (0.513) ----

test("a camada servico de um plugin entra no catalogo pela mesma varredura", () => {
    withTempPlugin({}, (root) => {
        const catalog = buildCatalog([readPlugin(root, false)]);
        assert.deepEqual(catalog.problems, []);
        assert.deepEqual(serviceIds(catalog), ["shapes.pulse"]);
        assert.equal(serviceTitle(catalog, "shapes.pulse"), "Pulse");
        assert.equal(serviceUrl(catalog, "shapes.pulse"), `file://${root}/services/pulse/Pulse.qml`);
        // E o module dele pede o service pelo endereco completo, que e por
        // onde a Page vai liga-lo.
        assert.deepEqual(servicesOf(catalog, "shapes.hexclock"), ["shapes.pulse"]);
    });
});

// Antes da 0.513 isto passava calado: o meta declarava um service que nao
// existia em lugar nenhum e nada lia a declaracao. Agora a Page liga o que
// o meta diz, entao um nome errado ali e um widget que nunca funciona.
test("um module que pede service inexistente sai do catalogo, com o motivo escrito", () => {
    withTempPlugin({}, (root) => {
        const meta = JSON.parse(readFileSync(join(root, "modules/hexclock/meta.json"), "utf8"));
        meta.services = ["shapes.pulse", "nao.existe"];
        writeFileSync(join(root, "modules/hexclock/meta.json"), JSON.stringify(meta));
        const catalog = buildCatalog([readPlugin(root, false)]);
        assert.deepEqual(moduleIds(catalog), []);
        assert.ok(catalog.problems.some((problem) => /nao\.existe/.test(problem)),
            `o motivo precisa nomear o service que falta (${catalog.problems.join("; ")})`);
        // A face dele cai junto, porque o module que ela veste deixou de existir.
        assert.deepEqual(catalog.faces, []);
    });
});

// O caso da decisao 5.5: "um pacote so visual declara que usa o module e o
// service do vtnc". Vale tambem entre dois plugins de terceiros.
test("um module pode pedir o service de OUTRO plugin", () => {
    withTempPlugin({}, (root) => {
        const other = mkdtempSync(join(tmpdir(), "vtnc-service-"));
        try {
            mkdirSync(join(other, "modules/dial"), { recursive: true });
            mkdirSync(join(other, "faces"), { recursive: true });
            mkdirSync(join(other, "modules/dial/faces/plain"), { recursive: true });
            writeFileSync(join(other, "plugin.json"), JSON.stringify({
                id: "dials", version: "1.0.0", pluginApi: 1, author: "outra pessoa",
                modules: ["modules/dial"], faces: ["modules/dial/faces/plain"],
            }));
            writeFileSync(join(other, "modules/dial/meta.json"), JSON.stringify({
                module: "dial", title: "Dial", component: "Dial.qml",
                services: ["shapes.pulse"], defaultFace: "plain",
            }));
            writeFileSync(join(other, "modules/dial/faces/plain/meta.json"), JSON.stringify({
                face: "plain", module: "dials.dial", title: "Plain", component: "Plain.qml",
            }));
            const catalog = buildCatalog([readPlugin(root, false), readPlugin(other, false)]);
            assert.deepEqual(catalog.problems, []);
            assert.deepEqual(servicesOf(catalog, "dials.dial"), ["shapes.pulse"]);
            assert.equal(serviceEntry(catalog, "shapes.pulse").pluginId, "shapes");
        } finally {
            rmSync(other, { recursive: true, force: true });
        }
    });
});

test("uma pasta de service listada no manifesto sem meta.json e problema, nao queda", () => {
    withTempPlugin({}, (root) => {
        rmSync(join(root, "services/pulse/meta.json"));
        const catalog = buildCatalog([readPlugin(root, false)]);
        assert.deepEqual(serviceIds(catalog), []);
        assert.ok(catalog.problems.length > 0);
        assert.equal(catalog.plugins[0].id, "shapes", "o plugin continua listado");
    });
});

test("pluginApi fora da faixa: o plugin continua listado, mas nao entrega nada", () => {
    withTempPlugin({ pluginApi: PLUGIN_API_CURRENT + 1 }, (root) => {
        const catalog = buildCatalog([readPlugin(root, false)]);
        const entry = catalog.plugins[0];
        assert.equal(entry.id, "shapes", "um plugin incompativel ainda aparece na lista");
        assert.equal(entry.version, "1.0.0");
        assert.equal(entry.compatible, false);
        assert.equal(entry.loaded, false);
        assert.ok(entry.problems.some((problem) => /fora da faixa/.test(problem)),
            "a recusa precisa dizer que foi pela FAIXA, nao por erro de carga");
        assert.deepEqual(moduleIds(catalog), [], "nenhum module dele entra no catalogo");
        assert.deepEqual(catalog.faces, []);
    });
});

test("um plugin quebrado nao derruba os outros", () => {
    withTempPlugin({}, (root) => {
        const broken = { root: "/nao/existe", builtin: false, id: "quebrado",
            manifest: null, manifestError: "plugin.json: ENOENT", modules: [], faces: [] };
        const catalog = buildCatalog([broken, readPlugin(root, false)]);
        assert.equal(catalog.plugins.length, 2);
        assert.deepEqual(moduleIds(catalog), ["shapes.hexclock"]);
        assert.ok(catalog.problems.some((problem) => /quebrado/.test(problem)));
    });
});

test("uma face que veste um module inexistente e recusada, e diz qual", () => {
    withTempPlugin({}, (root) => {
        writeFileSync(join(root, "modules/hexclock/faces/neon/meta.json"), JSON.stringify({
            face: "neon", module: "nao.existe", title: "Neon", component: "Neon.qml",
        }));
        const catalog = buildCatalog([readPlugin(root, false)]);
        assert.deepEqual(catalog.faces, []);
        assert.ok(catalog.problems.some((problem) => /nao\.existe/.test(problem)));
    });
});

test("uma face pode vestir o module de OUTRO plugin", () => {
    withTempPlugin({}, (root) => {
        const other = mkdtempSync(join(tmpdir(), "vtnc-face-"));
        try {
            mkdirSync(join(other, "faces/mono"), { recursive: true });
            writeFileSync(join(other, "plugin.json"), JSON.stringify({
                id: "mono", version: "1.0.0", pluginApi: 1, author: "outra pessoa",
                modules: [], faces: ["faces/mono"],
            }));
            writeFileSync(join(other, "faces/mono/meta.json"), JSON.stringify({
                face: "mono", module: "shapes.hexclock", title: "Mono", component: "Mono.qml",
            }));
            const catalog = buildCatalog([readPlugin(root, false), readPlugin(other, false)]);
            assert.deepEqual(catalog.problems, []);
            assert.deepEqual(facesOf(catalog, "shapes.hexclock").map((face) => face.face).sort(),
                ["mono", "neon"]);
            assert.equal(resolvedFaceUrl(catalog, "shapes.hexclock", "mono"),
                `file://${other}/faces/mono/Mono.qml`);
        } finally {
            rmSync(other, { recursive: true, force: true });
        }
    });
});

// ---- a tela propria de uma face: o escape da 3.4 (0.516) ----
//
// A 3.4d chama este ponto de "exatamente onde a regra se perde", e manda
// que ele tenha limites explicitos. Cada teste aqui mede UM desses
// limites, porque um limite que nao e medido nao e limite.

const GOOD_OPTIONS = [{ key: "glow", kind: "toggle", title: "Glow", default: true }];

function withScreen(screen, options, body) {
    withTempPlugin({}, (root) => {
        const file = join(root, "modules/hexclock/faces/neon/meta.json");
        const meta = JSON.parse(readFileSync(file, "utf8"));
        if (screen === null) delete meta.optionsScreen; else meta.optionsScreen = screen;
        meta.options = options;
        writeFileSync(file, JSON.stringify(meta));
        writeFileSync(join(root, "modules/hexclock/faces/neon/Options.qml"), "import QtQuick\nItem {}\n");
        body(buildCatalog([readPlugin(root, false)]));
    });
}

test("uma face sem tela propria continua sendo o caso normal", () => {
    withScreen(null, GOOD_OPTIONS, (catalog) => {
        assert.deepEqual(catalog.problems, []);
        assert.deepEqual(optionsScreenOf(catalog, "shapes.hexclock", "neon"), { url: "", rows: 0 },
            "url vazia e o sinal de cair nos controles gerados");
    });
});

test("uma face com tela propria entrega a URL dela e a altura declarada", () => {
    withScreen({ component: "Options.qml", rows: 5 }, GOOD_OPTIONS, (catalog) => {
        assert.deepEqual(catalog.problems, []);
        const screen = optionsScreenOf(catalog, "shapes.hexclock", "neon");
        assert.ok(screen.url.endsWith("/faces/neon/Options.qml"), `veio ${screen.url}`);
        assert.ok(screen.url.startsWith("file://"), "a Settings carrega por URL, como todo QML de plugin");
        assert.equal(screen.rows, 5);
    });
});

test("LIMITE 1: tela propria nao substitui o schema", () => {
    for (const options of [[], undefined]) {
        withScreen({ component: "Options.qml", rows: 3 }, options, (catalog) => {
            assert.equal(catalog.faces.length, 0, "a face nao podia entrar no catalogo");
            assert.ok(catalog.problems.some((problem) => problem.includes("continua obrigada a declarar options")),
                `e contra o schema que a shell valida toda escrita; problemas: ${catalog.problems}`);
        });
    }
});

test("LIMITE 2: a altura da tela propria tem teto", () => {
    for (const rows of [0, -1, OPTIONS_SCREEN_MAX_ROWS + 1, 999, 2.5, "muitas", undefined]) {
        withScreen({ component: "Options.qml", rows }, GOOD_OPTIONS, (catalog) => {
            assert.equal(catalog.faces.length, 0,
                `rows=${JSON.stringify(rows)} nao podia passar: sem teto, uma face de terceiro ` +
                `empurraria o resto da Settings para fora da tela so por declarar um numero grande`);
        });
    }
    withScreen({ component: "Options.qml", rows: OPTIONS_SCREEN_MAX_ROWS }, GOOD_OPTIONS, (catalog) => {
        assert.equal(catalog.faces.length, 1, "o teto em si e valido");
    });
});

test("a tela propria obedece as mesmas regras de caminho que todo o resto", () => {
    for (const component of ["../fora/Options.qml", "/etc/passwd", "Options.txt", "", undefined]) {
        withScreen({ component, rows: 3 }, GOOD_OPTIONS, (catalog) => {
            assert.equal(catalog.faces.length, 0, `component=${JSON.stringify(component)} nao podia passar`);
        });
    }
});

test("optionsScreen que nao e objeto e recusado, sem derrubar o catalogo", () => {
    for (const screen of ["Options.qml", [], 7]) {
        withScreen(screen, GOOD_OPTIONS, (catalog) => {
            assert.equal(catalog.faces.length, 0);
            assert.ok(catalog.problems.length > 0, "o motivo tem de ficar escrito");
        });
    }
});

// ---- LIMITE 3: a shell valida toda escrita, venha de onde vier ----
//
// Este e o limite central. Ate a 0.515 ele nao era preciso: um controle
// GERADO so produz valor valido por construcao - um toggle da booleano,
// um choice da um item da lista. Uma tela propria chama setOption com o
// que quiser, e sem esta conferencia seria ELA decidindo o que cabe na
// configuracao, em vez de so desenhar o que o schema declarou.

const SCHEMA = [
    { key: "glow", kind: "toggle", title: "Glow", default: true },
    { key: "raio", kind: "number", title: "Raio", default: 4, min: 0, max: 10, unit: "plain" },
    { key: "modo", kind: "choice", title: "Modo", default: "a",
      choices: [{ value: "a", title: "A" }, { value: "b", title: "B" }] },
];

test("uma opcao cuja DECLARACAO e invalida tambem some da escrita", () => {
    // usableSchema ja descarta a declaracao mal escrita (3.4d), e por isso
    // escrever nela cai na mesma recusa de chave inexistente. Vale medir:
    // sem isto, uma face poderia declarar lixo e continuar gravando.
    const quebrado = [{ key: "modo", kind: "choice", title: "Modo", default: "a",
                        choices: [{ value: "a", label: "A" }] }];
    assert.match(optionWriteProblem(quebrado, "modo", "a"), /nao esta no schema/);
});

test("uma chave fora do schema e recusada na escrita", () => {
    assert.match(optionWriteProblem(SCHEMA, "backdoor", 1), /nao esta no schema/,
        "uma tela propria nao pode INVENTAR opcao: o schema e o contrato");
    assert.match(optionWriteProblem(SCHEMA, "", 1), /nao esta no schema/);
});

test("um valor fora da faixa, da lista ou do tipo e recusado na escrita", () => {
    assert.ok(optionWriteProblem(SCHEMA, "raio", 99), "acima do max");
    assert.ok(optionWriteProblem(SCHEMA, "raio", -1), "abaixo do min");
    assert.ok(optionWriteProblem(SCHEMA, "glow", "sim"), "toggle nao e texto");
    assert.ok(optionWriteProblem(SCHEMA, "modo", "z"), "fora da lista fechada");
});

test("um valor bom passa, e e o unico caso que passa", () => {
    assert.equal(optionWriteProblem(SCHEMA, "glow", false), null);
    assert.equal(optionWriteProblem(SCHEMA, "raio", 0), null, "o limite em si e valido");
    assert.equal(optionWriteProblem(SCHEMA, "raio", 10), null);
    assert.equal(optionWriteProblem(SCHEMA, "modo", "b"), null);
});

test("o editor nao tem segundo caminho de escrita de opcao", () => {
    // Se alguem acrescentar outra chamada a withOption, a tela propria
    // ganha um caminho que nao passa pela conferencia - e o limite 3
    // deixa de valer sem que nada falhe.
    const source = readFileSync(join(import.meta.dirname, "../../modules/pages-editor/PagesEditor.qml"), "utf8");
    const writes = source.match(/FaceSchema\.withOption/g) ?? [];
    assert.equal(writes.length, 1, "withOption so pode ser chamado de dentro de setOption");
    assert.match(source, /optionWriteProblem/,
        "e setOption tem de conferir antes de gravar");
});

// ---- o namespace de CLI que um plugin declara para si (0.515) ----

function withCommands(commands, body) {
    withTempPlugin({}, (root) => {
        const meta = JSON.parse(readFileSync(join(root, "services/pulse/meta.json"), "utf8"));
        meta.commands = commands;
        writeFileSync(join(root, "services/pulse/meta.json"), JSON.stringify(meta));
        body(buildCatalog([readPlugin(root, false)]));
    });
}

test("um comando declarado aparece no catalogo com o service que o atende", () => {
    withCommands([{ name: "beat", verbs: ["call", "get"], summary: "Bate uma vez" }], (catalog) => {
        assert.deepEqual(catalog.problems, []);
        const declared = commandsOf(catalog, "shapes");
        assert.equal(declared.length, 1);
        assert.deepEqual(declared[0], {
            pluginId: "shapes", name: "beat", serviceId: "shapes.pulse",
            verbs: ["call", "get"], summary: "Bate uma vez",
        }, "o serviceId e o que diz a quem a shell entrega o comando");
        assert.equal(commandEntry(catalog, "shapes", "beat").serviceId, "shapes.pulse");
        assert.equal(commandEntry(catalog, "shapes", "naoexiste"), null);
        assert.equal(commandEntry(catalog, "outro", "beat"), null,
            "o comando e do plugin: o mesmo nome noutro plugin e outro comando");
    });
});

test("um plugin que declara comando nenhum nao ganha comandos por tabela", () => {
    withTempPlugin({}, (root) => {
        const catalog = buildCatalog([readPlugin(root, false)]);
        assert.deepEqual(commandsOf(catalog, "shapes"), []);
        assert.deepEqual(catalog.commands, []);
    });
});

test("um plugin nao pode declarar set nem list", () => {
    for (const verb of ["set", "list", "delete", "end"]) {
        withCommands([{ name: "beat", verbs: [verb], summary: "x" }], (catalog) => {
            assert.equal(catalog.commands.length, 0, `o verbo ${verb} nao podia entrar`);
            assert.ok(catalog.problems.some((problem) => problem.includes(verb)),
                `o motivo tinha de citar "${verb}", e os problemas foram: ${catalog.problems}`);
        });
    }
});

test("o mesmo nome de comando duas vezes no mesmo plugin e recusado", () => {
    withCommands([
        { name: "beat", verbs: ["call"], summary: "um" },
        { name: "beat", verbs: ["get"], summary: "dois" },
    ], (catalog) => {
        assert.ok(catalog.problems.some((problem) => problem.includes("duas vezes")),
            `na CLI um comando aparece como "vtnc shapes beat", sem dizer de que service veio, ` +
            `entao dois com o mesmo nome seriam indistinguiveis; problemas: ${catalog.problems}`);
        assert.equal(catalog.commands.length, 0);
    });
});

test("um comando sem summary e recusado", () => {
    withCommands([{ name: "beat", verbs: ["call"] }], (catalog) => {
        assert.ok(catalog.problems.some((problem) => problem.includes("summary")),
            "o summary e o que a ajuda mostra: sem ele o comando existe e ninguem descobre o que faz");
        assert.equal(catalog.commands.length, 0);
    });
});

test("um comando com nome qualificado e recusado", () => {
    withCommands([{ name: "shapes.beat", verbs: ["call"], summary: "x" }], (catalog) => {
        assert.equal(catalog.commands.length, 0,
            "o plugin ja e o namespace; repetir o id dentro do nome daria vtnc shapes shapes.beat");
    });
});

test("um plugin nao pode tomar um namespace que a CLI ja usa", () => {
    for (const reserved of RESERVED_NAMESPACES) {
        withTempPlugin({ id: reserved }, (root) => {
            const catalog = buildCatalog([readPlugin(root, false)]);
            assert.deepEqual(moduleIds(catalog), [],
                `um plugin chamado "${reserved}" nao podia carregar`);
            assert.equal(catalog.plugins[0].loaded, false);
            assert.ok(catalog.plugins[0].problems.some((problem) => problem.includes("namespace")),
                `o motivo tinha de dizer que o id e um namespace; veio: ${catalog.plugins[0].problems}`);
        });
    }
});

test("a lista de reservados cobre todo namespace que a CLI aceita", () => {
    const source = readFileSync(join(import.meta.dirname, "../../cli/vtnc"), "utf8");
    // A CLI deriva a lista dela do catalogo. Se alguem voltar a escrever
    // um Set literal aqui, as duas copias divergem e a divergencia so
    // aparece no dia em que um plugin tomar o nome novo.
    assert.ok(/const NAMESPACES = new Set\(RESERVED_NAMESPACES/.test(source),
        "a CLI tem de derivar NAMESPACES de RESERVED_NAMESPACES, nao reescrever a lista");
});

// ---- a fronteira: a subarvore de config e habilitado/desabilitado (0.514) ----

test("um plugin sem entrada na config conta como habilitado", () => {
    const config = defaultConfig();
    assert.deepEqual(config.plugins, {});
    assert.equal(pluginEnabled(config, "shapes"), true,
        "instalar e o ato de querer; um plugin recem-instalado que nao aparece parece quebrado");
    assert.deepEqual(pluginSettings(config, "shapes"), {});
    assert.deepEqual(pluginEntry(config, "shapes"), defaultPluginEntry());
});

test("desabilitar nao encosta no que o usuario ja configurou", () => {
    const config = defaultConfig();
    config.plugins.shapes = { enabled: false, settings: { glow: true, raio: 4 } };
    assert.equal(pluginEnabled(config, "shapes"), false);
    assert.deepEqual(pluginSettings(config, "shapes"), { glow: true, raio: 4 },
        "instalado e habilitado sao dois estados distintos (4.3): volta a ligar e esta tudo la");
    assert.deepEqual(disabledPlugins(config), ["shapes"]);
});

test("o vtnc nunca entra na lista de desabilitados", () => {
    const config = defaultConfig();
    config.plugins.vtnc = { enabled: false, settings: {} };
    assert.deepEqual(disabledPlugins(config), [],
        "desabilitar o embutido seria desabilitar a tela que o reabilitaria");
});

test("um plugin desabilitado continua listado e nao entrega nada", () => {
    withTempPlugin({}, (root) => {
        const on = buildCatalog([readPlugin(root, false)]);
        assert.deepEqual(moduleIds(on), ["shapes.hexclock"]);

        const off = buildCatalog([readPlugin(root, false)], { disabled: ["shapes"] });
        const entry = off.plugins[0];
        assert.equal(entry.id, "shapes", "continua na lista, com o caminho de volta a vista");
        assert.equal(entry.version, "1.0.0");
        assert.equal(entry.enabled, false);
        assert.deepEqual(moduleIds(off), []);
        assert.deepEqual(off.faces, []);
        assert.deepEqual(serviceIds(off), []);
        assert.deepEqual(entry.problems, [],
            "desabilitado nao e problema: foi o usuario que pediu");
        assert.deepEqual(off.problems, []);
    });
});

test("desabilitar um plugin nao afeta os outros", () => {
    withTempPlugin({}, (root) => {
        const other = mkdtempSync(join(tmpdir(), "vtnc-outro-"));
        try {
            writePlugin(other, { id: "dials" });
            const catalog = buildCatalog(
                [readPlugin(root, false), readPlugin(other, false)], { disabled: ["shapes"] });
            assert.deepEqual(moduleIds(catalog), ["dials.hexclock"]);
            assert.deepEqual(serviceIds(catalog), ["dials.pulse"]);
        } finally {
            rmSync(other, { recursive: true, force: true });
        }
    });
});

// ---- o vtnc, lido pelo mesmo caminho que qualquer plugin ----

const catalog = loadCatalog();

test("o vtnc e um plugin, e carrega sem problema nenhum", () => {
    const vtnc = catalog.plugins.find((plugin) => plugin.id === "vtnc");
    assert.ok(vtnc, "o plugin embutido precisa aparecer na varredura");
    assert.equal(vtnc.builtin, true);
    assert.equal(vtnc.compatible, true);
    assert.deepEqual(vtnc.problems, []);
    assert.deepEqual(catalog.problems, []);
});

// O indice no manifesto e o preco de nao varrer a arvore em tempo de
// execucao (ver core/plugin-manifest.mjs). Este teste e quem cobra o
// preco: acrescentar uma pasta sem lista-la no manifesto reprova aqui.
test("o manifesto do vtnc lista exatamente as pastas que existem no disco", () => {
    const manifest = JSON.parse(readFileSync(join(repoRoot, "plugin.json"), "utf8"));
    const moduleDirs = readdirSync(join(repoRoot, "modules"), { withFileTypes: true })
        .filter((entry) => entry.isDirectory()).map((entry) => `modules/${entry.name}`).sort();
    assert.deepEqual(manifest.modules.slice().sort(), moduleDirs);

    const faceDirs = [];
    for (const dir of moduleDirs) {
        const faces = join(repoRoot, dir, "faces");
        if (!existsSync(faces)) continue;
        for (const entry of readdirSync(faces, { withFileTypes: true })) {
            if (entry.isDirectory()) faceDirs.push(`${dir}/faces/${entry.name}`);
        }
    }
    assert.deepEqual(manifest.faces.slice().sort(), faceDirs.sort());

    const serviceDirs = readdirSync(join(repoRoot, "services"), { withFileTypes: true })
        .filter((entry) => entry.isDirectory()).map((entry) => `services/${entry.name}`).sort();
    assert.deepEqual((manifest.services ?? []).slice().sort(), serviceDirs);
});

test("o vtnc traz o service clock pela varredura, como qualquer plugin", () => {
    assert.deepEqual(serviceIds(catalog), ["vtnc.clock"]);
    assert.equal(serviceTitle(catalog, "vtnc.clock"), "Clock");
    assert.ok(existsSync(serviceUrl(catalog, "vtnc.clock").replace("file://", "")));
    assert.deepEqual(servicesOf(catalog, "vtnc.clock"), ["vtnc.clock"],
        "o module clock do vtnc pede o service do vtnc pelo endereco completo");
});

// A classe de erro que custou um chip na 0.512: injetar numa propriedade
// que o QML nao declarou nao quebra nada — a propriedade simplesmente nao
// existe, e o widget fica eternamente sem o service. Quem declara service
// no meta tem de declarar a propriedade que o recebe.
test("todo module que pede service declara a propriedade que o recebe", () => {
    for (const entry of catalog.modules) {
        if (servicesOf(catalog, entry.id).length === 0) continue;
        const source = readFileSync(entry.componentUrl.replace("file://", ""), "utf8");
        assert.ok(/^ {4}property var services\b/m.test(source),
            `${entry.id} pede service mas nao declara "property var services" na raiz`);
    }
});

// E o contrario: um module nao alcanca mais o registro por conta propria.
// Por caminho relativo funcionaria (e so o vtnc o faz), mas o module de
// terceiro veria uma COPIA do registro, com a propria contagem, invisivel
// para a CLI (decisao 4.14). Ter os dois caminhos vivos e como o erro
// volta: alguem copia o module do vtnc como exemplo.
test("nenhum module do vtnc liga service por conta propria", () => {
    for (const entry of catalog.modules) {
        const folder = join(repoRoot, entry.dir);
        for (const file of readdirSync(folder).filter((name) => name.endsWith(".qml"))) {
            const source = readFileSync(join(folder, file), "utf8");
            assert.ok(!/ServiceRegistry\s*\.\s*(acquire|release)/.test(source),
                `${entry.dir}/${file} chama ServiceRegistry diretamente; quem liga e a Page (5.2b)`);
        }
    }
});

test("todo module aponta para um QML que existe, e toda face tambem", () => {
    for (const entry of catalog.modules) {
        assert.ok(existsSync(entry.componentUrl.replace("file://", "")),
            `${entry.id}: ${entry.componentUrl} nao existe no disco`);
    }
    for (const entry of catalog.faces) {
        assert.ok(existsSync(entry.componentUrl.replace("file://", "")),
            `${entry.moduleId}/${entry.face}: ${entry.componentUrl} nao existe no disco`);
    }
});

// Quem desenha menu le a entrada do catalogo, e nao o meta dentro dela.
// Sem este teste, um campo que fica so em `meta` vira `undefined` no QML,
// que nao quebra nada: o rotulo some e o controle deixa de existir na
// tela, em silencio. Foi o que aconteceu com o chip de face na 0.512.
test("a entrada do catalogo carrega o que a tela precisa, sem abrir o meta", () => {
    for (const entry of catalog.modules) {
        assert.equal(typeof entry.title, "string");
        assert.ok(entry.title.length > 0, `${entry.id} sem title na entrada`);
    }
    for (const entry of catalog.faces) {
        assert.equal(typeof entry.title, "string");
        assert.ok(entry.title.length > 0, `${entry.moduleId}/${entry.face} sem title na entrada`);
        assert.ok(Array.isArray(entry.options), `${entry.moduleId}/${entry.face} sem options na entrada`);
    }
});

test("o defaultFace de cada module e uma face que ele realmente tem", () => {
    for (const entry of catalog.modules) {
        const fallback = defaultFaceOf(catalog, entry.id);
        assert.ok(fallback, `${entry.id} nao declara defaultFace`);
        assert.ok(faceMeta(catalog, entry.id, fallback),
            `${entry.id}: defaultFace "${fallback}" nao existe entre as faces dele`);
        assert.ok(facesOf(catalog, entry.id).length > 0, `${entry.id} nao tem face nenhuma`);
    }
});

test("uma face que nao existe cai no padrao do module, em vez de sumir", () => {
    const fallback = resolvedFaceUrl(catalog, "vtnc.clock", "nao-existe");
    assert.equal(fallback, resolvedFaceUrl(catalog, "vtnc.clock", defaultFaceOf(catalog, "vtnc.clock")));
    assert.notEqual(fallback, "");
});

// As `required property` de uma face sao exatamente o que ela exige do seu
// module. Fora as que o proprio QML declara dentro de um delegate
// (`modelData`, `index`), que vem do Repeater e nao do module - por isso a
// leitura so pega as declaradas na raiz do arquivo, com quatro espacos.
function requiredRootProperties(qmlPath) {
    const source = readFileSync(qmlPath, "utf8");
    const names = [];
    for (const line of source.split("\n")) {
        const match = /^ {4}required property \w+ (\w+)/.exec(line);
        if (match) names.push(match[1]);
    }
    return names;
}

// O coracao da 3.5b.
test("nenhuma face exige do module algo que o module nao publica", () => {
    for (const entry of catalog.faces) {
        const published = providesOf(catalog, entry.moduleId).map((published) => published.name);
        for (const name of requiredRootProperties(entry.componentUrl.replace("file://", ""))) {
            if (FRAMEWORK_PROPERTIES.includes(name)) continue;
            assert.ok(published.includes(name),
                `${entry.moduleId}/${entry.face} exige "${name}", que o meta do module nao publica (3.5b)`);
        }
    }
});

test("o que o module publica esta documentado, nao so nomeado", () => {
    for (const entry of catalog.modules) {
        const names = providesOf(catalog, entry.id).map((published) => published.name);
        assert.equal(new Set(names).size, names.length, `${entry.id} publica o mesmo nome duas vezes`);
        assert.equal(validateModuleMeta(entry.meta).ok, true,
            `${entry.id}: ${validateModuleMeta(entry.meta).errors.join("; ")}`);
    }
});

// A lista de faces nao pode voltar a existir escrita duas vezes: era isso
// que havia antes da 0.509, no meta do module e num switch dentro do QML.
test("nenhum module QML escolhe face por nome na mao", () => {
    for (const entry of catalog.modules) {
        const folder = join(repoRoot, entry.dir);
        for (const file of readdirSync(folder).filter((name) => name.endsWith(".qml"))) {
            const source = readFileSync(join(folder, file), "utf8");
            for (const face of facesOf(catalog, entry.id)) {
                assert.ok(!source.includes(`case "${face.face}":`),
                    `${entry.dir}/${file} ainda escolhe a face "${face.face}" num switch`);
            }
        }
    }
});

// O mesmo para o Page: ele era o outro lugar onde a lista de modules vivia
// escrita a mao, e e por causa dele que nada de fora da shell desenhava.
test("o Page nao nomeia module nenhum", () => {
    const source = readFileSync(join(repoRoot, "page", "Page.qml"), "utf8");
    for (const entry of catalog.modules) {
        assert.ok(!source.includes(entry.id), `page/Page.qml ainda nomeia ${entry.id}`);
    }
});

test("a varredura acha o vtnc mesmo sem pasta de plugins instalada", () => {
    const previous = process.env.VTNC_PLUGIN_DIR;
    process.env.VTNC_PLUGIN_DIR = join(tmpdir(), "vtnc-sem-plugins-nenhum");
    try {
        const scanned = scanPlugins();
        assert.equal(scanned.length, 1);
        assert.equal(scanned[0].manifest.id, "vtnc");
    } finally {
        if (previous === undefined) delete process.env.VTNC_PLUGIN_DIR;
        else process.env.VTNC_PLUGIN_DIR = previous;
    }
});

test("a varredura acha um plugin instalado na pasta de plugins", () => {
    const previous = process.env.VTNC_PLUGIN_DIR;
    const dir = mkdtempSync(join(tmpdir(), "vtnc-plugins-"));
    try {
        writePlugin(mkdirSync(join(dir, "shapes"), { recursive: true }) ?? join(dir, "shapes"));
        process.env.VTNC_PLUGIN_DIR = dir;
        const found = loadCatalog();
        assert.deepEqual(found.plugins.map((plugin) => plugin.id).sort(), ["shapes", "vtnc"]);
        assert.ok(moduleEntry(found, "shapes.hexclock"), "o module do plugin instalado precisa entrar");
        assert.ok(isPlaceableModule(found, "shapes.hexclock"));
        assert.equal(moduleMeta(found, "shapes.hexclock").title, "Hex clock");
    } finally {
        if (previous === undefined) delete process.env.VTNC_PLUGIN_DIR;
        else process.env.VTNC_PLUGIN_DIR = previous;
        rmSync(dir, { recursive: true, force: true });
    }
});
