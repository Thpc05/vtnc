// O catalogo: o que a shell sabe depois de varrer os plugins (0.512).
//
// Substitui o core/widget-registry.mjs da 0.509, que importava cada meta a
// mao. A diferenca que importa nao e de estilo: ali a lista de quem existe
// era CODIGO, escrito dentro da shell, e por isso nada de fora dela podia
// entrar. Aqui a lista e DADO, montado em tempo de execucao a partir do
// disco, e o vtnc entra por ele como qualquer outro plugin.
//
// Este arquivo nao le disco nem conhece Qt. Ele recebe o que o scanner
// achou - um por plugin - e devolve o catalogo com tudo ja resolvido. Quem
// le disco: core/PluginRegistry.qml na shell, cli/lib/plugins.js no node.
//
// O formato que o scanner entrega:
//   { root, manifest, manifestError, modules: [{ dir, meta, error }],
//     faces: [{ dir, meta, error }], services: [{ dir, meta, error }] }

import {
    apiCompatible,
    validateManifest,
    validateModuleMeta,
    validateFaceMeta,
    validateServiceMeta,
    PLUGIN_API_MIN,
    PLUGIN_API_CURRENT,
} from "./plugin-manifest.mjs";

// Os canais que o vtnc da a TODA face, e que por isso nao entram no
// `provides` de module nenhum: eles nao sao algo que este ou aquele
// module inventou.
//
// `options` (3.4) sao as opcoes da face ja resolvidas; `palette` (0.526)
// e o mapa token->cor do modo atual. Os dois chegam por propriedade
// injetada pelo mesmo motivo: uma face importa so QtQuick (3.5b), e um
// plugin de terceiro nem poderia importar sem duplicar os singletons.
export const FRAMEWORK_PROPERTIES = ["options", "palette"];

function url(root, dir, component) {
    const base = dir ? root + "/" + dir : root;
    return "file://" + base + "/" + component;
}

// Os namespaces que a CLI ja usa (decisao 4b.3). Um plugin cujo id caia
// num destes e RECUSADO inteiro (0.515): o id de um plugin e o namespace
// dele na CLI, entao um plugin chamado "island" faria `vtnc island ...`
// deixar de ser inequivoco para sempre. Recusar e melhor do que deixar o
// embutido ganhar em silencio, porque ai os comandos do plugin ficariam
// inalcancaveis e nada diria por que.
//
// Esta lista e a mesma do `cli/vtnc`. Ela vive aqui porque e o catalogo
// que recusa, e a CLI a importa daqui - duas copias divergiriam no dia em
// que um namespace novo entrasse.
import { manifestDependencies, dependencyProblems } from "./dependencies.mjs";

export const RESERVED_NAMESPACES = [
    "island", "page", "widget", "service", "monitor",
    "preset", "theme", "autohide", "hyprland", "plugin", "bank", "dependency", "help",
];

export function emptyCatalog() {
    return { plugins: [], modules: [], faces: [], services: [], commands: [], problems: [] };
}

// Monta o catalogo. Nada aqui lanca excecao: um plugin quebrado vira um
// problema na lista e os outros continuam carregando (decisao 3.4d, a
// mesma regra que ja valia para uma declaracao de opcao invalida - um meta
// mal escrito de terceiro nao pode tirar a shell do ar).
export function buildCatalog(scanned, options = {}) {
    const catalog = emptyCatalog();
    const disabled = new Set(options.disabled ?? []);

    for (const found of scanned) {
        const manifest = found.manifest;
        const entry = {
            id: manifest && typeof manifest.id === "string" ? manifest.id : (found.id ?? "?"),
            root: found.root,
            version: manifest ? manifest.version : null,
            pluginApi: manifest ? manifest.pluginApi : null,
            author: manifest ? manifest.author : null,
            description: manifest ? manifest.description ?? "" : "",
            builtin: found.builtin === true,
            // O que este plugin precisa que exista FORA do vtnc (0.531).
            // Viaja na entrada do catalogo porque e quem monta a lista
            // de lembretes, e nao ha outra forma de alcancar o manifesto
            // depois: a entrada guarda campos escolhidos, nao o
            // manifesto inteiro.
            dependencies: manifestDependencies(manifest),
            loaded: false,
            compatible: false,
            enabled: true,
            problems: [],
        };
        catalog.plugins.push(entry);

        if (found.manifestError) {
            entry.problems.push(found.manifestError);
            catalog.problems.push(`${entry.id}: ${found.manifestError}`);
            continue;
        }
        const check = validateManifest(manifest);
        if (!check.ok) {
            for (const error of check.errors) {
                entry.problems.push(error);
                catalog.problems.push(`${entry.id}: ${error}`);
            }
            continue;
        }

        // A faixa de API e recusa por FAIXA, nao por erro de carga: o
        // plugin continua listado, com a versao e o nivel que pediu, para
        // o usuario entender por que ele nao aparece.
        // Instalado e habilitado sao dois estados distintos (4.3). Um
        // plugin desabilitado continua LISTADO, com versao e tudo, e nao
        // entrega module, face nem service nenhum - do contrario
        // desabilitar seria indistinguivel de desinstalar, e o usuario
        // perderia o caminho de volta.
        entry.enabled = !disabled.has(entry.id);

        if (RESERVED_NAMESPACES.includes(entry.id)) {
            const problem = `o id "${entry.id}" e um namespace que a CLI ja usa, entao nao pode ser o id de um plugin`;
            entry.problems.push(problem);
            catalog.problems.push(`${entry.id}: ${problem}`);
            continue;
        }

        // Uma dependencia mal declarada e problema DO PLUGIN, como
        // qualquer outro erro de manifesto, e aparece na pagina de
        // Plugins junto dos demais. Nao impede o plugin de carregar:
        // seria estranho recusar o plugin inteiro por causa do texto de
        // um lembrete que, ele proprio, nao bloqueia nada.
        for (const problem of dependencyProblems(manifest)) {
            entry.problems.push(problem);
            catalog.problems.push(`${entry.id}: ${problem}`);
        }

        entry.compatible = apiCompatible(manifest.pluginApi);
        if (!entry.compatible) {
            entry.problems.push(
                `pluginApi ${manifest.pluginApi} fora da faixa que esta shell suporta (${PLUGIN_API_MIN}-${PLUGIN_API_CURRENT})`);
            continue;
        }

        // Desabilitado nao e problema: foi o usuario que pediu. Por isso
        // sai aqui sem acrescentar nada a `problems` - um aviso por plugin
        // desligado encheria o log de ruido a cada carga.
        if (!entry.enabled) continue;

        for (const candidate of (found.modules ?? [])) {
            const problem = moduleProblem(entry, candidate);
            if (problem) {
                entry.problems.push(problem);
                catalog.problems.push(`${entry.id}: ${problem}`);
                continue;
            }
            catalog.modules.push({
                id: entry.id + "." + candidate.meta.module,
                pluginId: entry.id,
                // `title` sobe do meta porque quem desenha menu le a
                // entrada do catalogo, nao o meta cru. Deixar so em
                // `meta` ja custou um chip sem rotulo: o QML pegou
                // `undefined`, nao quebrou, e o controle simplesmente
                // nao existiu na tela.
                title: candidate.meta.title,
                dir: candidate.dir,
                meta: candidate.meta,
                componentUrl: url(entry.root, candidate.dir, candidate.meta.component),
                // A tela propria da face (0.516), resolvida aqui como o
                // componente: "" quando ela nao traz nenhuma, que e o
                // caso normal e faz a Settings cair nos controles
                // gerados.
                optionsScreenUrl: candidate.meta.optionsScreen
                    ? url(entry.root, candidate.dir, candidate.meta.optionsScreen.component) : "",
                optionsScreenRows: candidate.meta.optionsScreen
                    ? candidate.meta.optionsScreen.rows : 0,
            });
        }

        for (const candidate of (found.faces ?? [])) {
            const problem = faceProblem(entry, candidate);
            if (problem) {
                entry.problems.push(problem);
                catalog.problems.push(`${entry.id}: ${problem}`);
                continue;
            }
            catalog.faces.push({
                face: candidate.meta.face,
                moduleId: candidate.meta.module,
                pluginId: entry.id,
                title: candidate.meta.title,
                options: candidate.meta.options ?? [],
                dir: candidate.dir,
                meta: candidate.meta,
                componentUrl: url(entry.root, candidate.dir, candidate.meta.component),
                // A tela propria da face (0.516), resolvida aqui como o
                // componente: "" quando ela nao traz nenhuma, que e o
                // caso normal e faz a Settings cair nos controles
                // gerados.
                optionsScreenUrl: candidate.meta.optionsScreen
                    ? url(entry.root, candidate.dir, candidate.meta.optionsScreen.component) : "",
                optionsScreenRows: candidate.meta.optionsScreen
                    ? candidate.meta.optionsScreen.rows : 0,
            });
        }

        // 0.513: a camada servico entra pela mesma porta. Antes a
        // ServiceRegistry resolvia o nome de um service num switch escrito
        // dentro da shell (decisao 0.502i, que ja dizia que isto viraria um
        // passo proprio quando um service de terceiro precisasse entrar).
        // Os nomes de comando sao unicos DENTRO do plugin, nao dentro do
        // service: na CLI eles aparecem como `vtnc <plugin> <nome>`, sem
        // dizer de que service vieram. Por isso o conjunto atravessa o
        // laco inteiro.
        const seenCommands = new Set();
        for (const candidate of (found.services ?? [])) {
            const problem = serviceProblem(entry, candidate, seenCommands);
            if (problem) {
                entry.problems.push(problem);
                catalog.problems.push(`${entry.id}: ${problem}`);
                continue;
            }
            catalog.services.push({
                id: entry.id + "." + candidate.meta.service,
                pluginId: entry.id,
                title: candidate.meta.title,
                dir: candidate.dir,
                meta: candidate.meta,
                componentUrl: url(entry.root, candidate.dir, candidate.meta.component),
            });
            for (const command of (candidate.meta.commands ?? [])) {
                catalog.commands.push({
                    pluginId: entry.id,
                    name: command.name,
                    serviceId: entry.id + "." + candidate.meta.service,
                    verbs: command.verbs.slice(),
                    summary: command.summary,
                });
            }
        }

        entry.loaded = true;
    }

    // Um module que pede um service que nao existe nao vai funcionar, e
    // isso nao da para saber antes de ler todos os plugins: o service pode
    // ser de outro pacote (decisao 5.5). Mesmo tratamento da face orfa -
    // o module sai do catalogo e o motivo fica escrito, para o usuario
    // entender por que o widget nao desenha em vez de so nao desenhar.
    catalog.modules = catalog.modules.filter((entry) => {
        const missing = (entry.meta.services ?? []).filter((name) => !serviceEntry(catalog, name));
        if (missing.length === 0) return true;
        const problem = `o module ${entry.id} pede o service ${missing.join(", ")}, que nao existe`;
        catalog.problems.push(problem);
        const owner = catalog.plugins.find((plugin) => plugin.id === entry.pluginId);
        if (owner) owner.problems.push(problem);
        return false;
    });

    // Uma face pode vestir o module de outro plugin, entao so da para
    // conferir se o alvo existe depois que todos foram lidos. E depois do
    // filtro acima, nao antes: uma face cujo module caiu por falta de
    // service tem de cair com ele. Na primeira versao deste passo a ordem
    // era a inversa e a face ficava no catalogo, orfa e carregavel.
    catalog.faces = catalog.faces.filter((face) => {
        if (moduleEntry(catalog, face.moduleId)) return true;
        const problem = `a face ${face.pluginId}/${face.face} veste o module ${face.moduleId}, que nao existe`;
        catalog.problems.push(problem);
        const owner = catalog.plugins.find((plugin) => plugin.id === face.pluginId);
        if (owner) owner.problems.push(problem);
        return false;
    });

    return catalog;
}

function moduleProblem(plugin, found) {
    if (found.error) return `${found.dir}: ${found.error}`;
    const check = validateModuleMeta(found.meta);
    if (!check.ok) return `${found.dir}: ${check.errors.join("; ")}`;
    return null;
}

function serviceProblem(plugin, found, seenCommands = new Set()) {
    if (found.error) return `${found.dir}: ${found.error}`;
    const check = validateServiceMeta(found.meta, seenCommands);
    if (!check.ok) return `${found.dir}: ${check.errors.join("; ")}`;
    return null;
}

function faceProblem(plugin, found) {
    if (found.error) return `${found.dir}: ${found.error}`;
    const check = validateFaceMeta(found.meta);
    if (!check.ok) return `${found.dir}: ${check.errors.join("; ")}`;
    return null;
}

// ---- as consultas, todas sobre um catalogo ja montado ----

export function moduleEntry(catalog, moduleId) {
    return catalog.modules.find((entry) => entry.id === moduleId) ?? null;
}

export function moduleMeta(catalog, moduleId) {
    const entry = moduleEntry(catalog, moduleId);
    return entry ? entry.meta : null;
}

export function moduleIds(catalog) {
    return catalog.modules.map((entry) => entry.id);
}

export function moduleUrl(catalog, moduleId) {
    const entry = moduleEntry(catalog, moduleId);
    return entry ? entry.componentUrl : "";
}

// Quais faces um module tem. Derivado do `module` declarado por cada face
// (decisao 3.5), nunca de uma lista no meta do module: a lista escrita duas
// vezes era justamente o que podia discordar em silencio.
export function facesOf(catalog, moduleId) {
    return catalog.faces.filter((entry) => entry.moduleId === moduleId);
}

export function faceEntry(catalog, moduleId, face) {
    return catalog.faces.find((entry) => entry.moduleId === moduleId && entry.face === face) ?? null;
}

export function faceMeta(catalog, moduleId, face) {
    const entry = faceEntry(catalog, moduleId, face);
    return entry ? entry.meta : null;
}

export function defaultFaceOf(catalog, moduleId) {
    const meta = moduleMeta(catalog, moduleId);
    return meta ? meta.defaultFace : null;
}

export function faceUrl(catalog, moduleId, face) {
    const entry = faceEntry(catalog, moduleId, face);
    return entry ? entry.componentUrl : "";
}

// A face que vale: a pedida, se existir neste module, senao a padrao dele.
// E o que o QML do module chama, para nao repetir essa queda em cada um.
export function resolvedFaceUrl(catalog, moduleId, face) {
    return faceUrl(catalog, moduleId, face) || faceUrl(catalog, moduleId, defaultFaceOf(catalog, moduleId));
}

export function providesOf(catalog, moduleId) {
    const meta = moduleMeta(catalog, moduleId);
    return meta && meta.provides ? meta.provides : [];
}

export function optionSchemaOf(catalog, moduleId, face) {
    const meta = faceMeta(catalog, moduleId, face);
    return meta && meta.options ? meta.options : [];
}

// O que o editor de Pages pode oferecer para acrescentar. Antes era uma
// lista escrita a mao em core/widget-catalog.mjs; agora cada module diz de
// si mesmo se da para coloca-lo numa page, e com que tamanho.
export function placeableModules(catalog) {
    return catalog.modules
        .filter((entry) => entry.meta.placeable === true)
        .map((entry) => ({ module: entry.id, title: entry.meta.title, defaultCell: entry.meta.defaultCell }));
}

export function isPlaceableModule(catalog, moduleId) {
    const meta = moduleMeta(catalog, moduleId);
    return meta ? meta.placeable === true : false;
}

// Quais services este module pede, pelo nome completo. E a lista que a
// Page usa para ligar e desligar - quem mantem a contagem e a shell, nao o
// widget (decisao 5.2b), e desde a 0.513 e literalmente a shell: o module
// nao alcanca mais o registro.
export function servicesOf(catalog, moduleId) {
    const meta = moduleMeta(catalog, moduleId);
    return meta && meta.services ? meta.services : [];
}

// Os comandos que um plugin declara (0.515). A CLI chama isto para saber
// se um namespace desconhecido e, na verdade, o id de um plugin.
export function commandsOf(catalog, pluginId) {
    return catalog.commands.filter((entry) => entry.pluginId === pluginId);
}

export function commandEntry(catalog, pluginId, name) {
    return catalog.commands.find(
        (entry) => entry.pluginId === pluginId && entry.name === name) ?? null;
}

// A tela propria de uma face (0.516). Devolve "" quando a face nao traz
// nenhuma - e o caso normal, e quem chama cai nos controles gerados.
export function optionsScreenOf(catalog, moduleId, face) {
    const entry = faceEntry(catalog, moduleId, face);
    if (!entry) return { url: "", rows: 0 };
    return { url: entry.optionsScreenUrl, rows: entry.optionsScreenRows };
}

export function serviceEntry(catalog, serviceId) {
    return catalog.services.find((entry) => entry.id === serviceId) ?? null;
}

export function serviceIds(catalog) {
    return catalog.services.map((entry) => entry.id);
}

export function serviceUrl(catalog, serviceId) {
    const entry = serviceEntry(catalog, serviceId);
    return entry ? entry.componentUrl : "";
}

export function serviceTitle(catalog, serviceId) {
    const entry = serviceEntry(catalog, serviceId);
    return entry ? entry.title : "";
}
