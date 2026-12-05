// Pure shape helpers for the config document: defaults and lookups, no I/O.
// Shared between the CLI (node) and the shell (QML import as ECMAScript
// module) so the two never disagree about what a valid config looks like.

import { optionSchemaOf, faceMeta, moduleMeta } from "./plugin-catalog.mjs";
import { validateWidgetInputs } from "./widget-inputs.mjs";
import { usableSchema, validateOptionValue } from "./face-schema.mjs";
import { tokenMeta, specProblem } from "./tokens.mjs";

export function defaultConfig() {
    return {
        cell: { base: 8 },
        monitors: {},
        islands: [],
        pages: {},
        autohide: defaultAutohide(),
        hyprland: defaultHyprland(),
        plugins: {},
        theme: defaultTheme(),
    };
}

// O tema (0.524). `mode` e claro ou escuro; `colors` guarda, por modo, o
// spec que o usuario escolheu para cada token — e so os que ele mexeu.
// Um token sem spec cai no padrao dele, entao esta subarvore comeca vazia
// e fica pequena: ela guarda as EXCECOES, nao o tema.
export function defaultTheme() {
    return { mode: "dark", scheme: "scheme-tonal-spot", colors: { light: {}, dark: {} } };
}

export const THEME_MODES = ["light", "dark"];
export const THEME_GLOBAL_KEYS = ["mode", "scheme"];

// Os esquemas do matugen 4.2. A lista esta escrita aqui, e nao lida do
// binario, porque a CLI precisa recusar um esquema errado ANTES de
// gastar um processo — e porque a pagina de Appearance precisa oferecer
// as opcoes sem rodar nada.
export const THEME_SCHEMES = [
    "scheme-content", "scheme-expressive", "scheme-fidelity",
    "scheme-fruit-salad", "scheme-monochrome", "scheme-neutral",
    "scheme-rainbow", "scheme-tonal-spot", "scheme-vibrant", "scheme-smart",
];

export function themeScheme(config) {
    const scheme = (config.theme ?? {}).scheme;
    return THEME_SCHEMES.includes(scheme) ? scheme : "scheme-tonal-spot";
}

export function themeMode(config) {
    const mode = (config.theme ?? {}).mode;
    return THEME_MODES.includes(mode) ? mode : "dark";
}

export function themeColors(config) {
    const colors = (config.theme ?? {}).colors ?? {};
    return { light: colors.light ?? {}, dark: colors.dark ?? {} };
}

export function themeSpec(config, mode, token) {
    return (themeColors(config)[mode] ?? {})[token] ?? "";
}

export function validateThemeGlobalSet(key, value) {
    if (!THEME_GLOBAL_KEYS.includes(key))
        return `unknown key "${key}" for theme set (try: ${THEME_GLOBAL_KEYS.join(", ")})`;
    if (key === "mode")
        return THEME_MODES.includes(value)
            ? null
            : `invalid mode: "${value}" (must be one of: ${THEME_MODES.join(", ")})`;
    if (key === "scheme")
        return THEME_SCHEMES.includes(value)
            ? null
            : `invalid scheme: "${value}" (must be one of: ${THEME_SCHEMES.join(", ")})`;
    return null;
}

// `vtnc theme <token> set <modo> <spec>`: o modo entra onde a `chave` de
// um `set` normal entraria, e o spec onde entraria o valor. Mesma forma
// de `island <nome> set <chave> <valor>`, entao nao ha gramatica nova
// para aprender.
export function validateThemeSet(token, mode, spec) {
    if (!tokenMeta(token))
        return `no such color token: "${token}"`;
    if (!THEME_MODES.includes(mode))
        return `invalid mode: "${mode}" (must be one of: ${THEME_MODES.join(", ")})`;
    return specProblem(spec);
}

// A subarvore de um plugin (0.514). Tudo o que um plugin guarda na
// configuracao mora debaixo de `plugins["<id>"]`, e so ali - e a metade em
// config da fronteira da decisao 4.10. A outra metade e a pasta de estado
// (Paths.pluginStateDir), e as duas juntas sao o que a remocao apaga.
//
// `enabled` e separado de `settings` de proposito: instalado e habilitado
// sao dois estados distintos (decisao 4.3), entao desabilitar um plugin nao
// pode encostar no que o usuario ja configurou nele. Volta a ligar e esta
// tudo como estava.
export function defaultPluginEntry() {
    return { enabled: true, settings: {} };
}

export function pluginEntry(config, id) {
    const entry = (config.plugins ?? {})[id];
    if (!entry) return defaultPluginEntry();
    return {
        enabled: entry.enabled !== false,
        settings: entry.settings ?? {},
    };
}

// Um plugin sem entrada nenhuma na config conta como habilitado: instalar e
// o ato de querer. Caso contrario, instalar um plugin exigiria um segundo
// comando para ele fazer qualquer coisa, e um plugin recem-instalado que
// nao aparece parece quebrado.
export function pluginEnabled(config, id) {
    return pluginEntry(config, id).enabled;
}

export function pluginSettings(config, id) {
    return pluginEntry(config, id).settings;
}

// Quem a shell deve ignorar. O vtnc nunca entra nesta lista: desabilitar o
// plugin embutido seria desabilitar a propria shell, inclusive a tela que
// voltaria a habilita-lo.
export function disabledPlugins(config) {
    return Object.keys(config.plugins ?? {})
        .filter((id) => id !== "vtnc" && config.plugins[id].enabled === false);
}

// 0.507: consent (decision 10.3b) plus the keybinds themselves. `enabled`
// gates every write under ~/.config/hypr/vtnc — false (the default) means
// nothing on disk, ever, regardless of what `keybinds` holds; the Settings
// Keybinds page keeps editing this array freely either way (config.json
// always receives the edit), only generation is gated. Each keybind is
// { key, commands, enabled, description } (decision 7.5) — `enabled` here
// is per-bind (on/off), unrelated to the top-level consent flag above.
export function defaultHyprland() {
    return { enabled: false, keybinds: [] };
}

// The global autohide defaults (0.505, decision 11.2c/12.4): enabled/mode
// are the fallback an island uses when it doesn't set its own autohide/
// autohideMode; distance is global-only, never per-island (12.4). fade/
// slideSpeed/shrinkSize tune the two animations (11.2b) but, unlike the
// three above, don't get a CLI verb or a Settings control in 0.505 — the
// step's own scope names only "os atributos [autohide, autohideMode] e a
// distância" as entering the CLI and the Settings page; the rest is a
// config.json-only knob for now, not the "resto do sistema de animação"
// that's explicitly out of scope.
export function defaultAutohide() {
    return { enabled: false, mode: "always", distance: 2, fade: 150, slideSpeed: 150, shrinkSize: 1 };
}

// island.autohide / island.autohideMode are optional overrides (decision
// 11.2c): absent means "use the global value". Resolving them here, once,
// keeps that fallback in one place for the CLI's `get`/`list` and for
// Island.qml alike.
export function resolveAutohide(config, island) {
    const global = config.autohide ?? defaultAutohide();
    return {
        enabled: island.autohide ?? global.enabled ?? false,
        mode: island.autohideMode ?? global.mode ?? "always",
    };
}

// The page lifecycle (0.506, decisions 1e.0/1e.1/1e.2/1e.4/1e.5): how a
// called page behaves once it's on top of an island's stack. Declared on
// the page itself, not the island (1e.1) — a page is "called" by default,
// "popup" adds the auto-dismiss timer and the corner close button, "lock"
// ignores Esc and the click-outside watcher below (1e.4's exception) and
// only ever leaves by the CLI's own `island <name> end` (or another call
// replacing it). "idle" isn't a lifecycle a page declares — it's just
// whatever island.page points at, with nothing on the stack above it.
export const PAGE_LIFECYCLES = ["called", "popup", "lock"];

export function pageLifecycle(page) {
    return page?.lifecycle ?? "called";
}

// Decision 1e.5: a page declares whether it needs the keyboard; only a page
// that says yes steals it (WlrKeyboardFocus.Exclusive in island/Island.qml)
// while it's on top. Everything else gets OnDemand — eligible for focus
// once the user clicks into it, never grabbed outright.
export function pageNeedsKeyboard(page) {
    return page?.needsKeyboard ?? false;
}

// How long a "popup" lifecycle page stays up before it dismisses itself
// (decision 1e.0's "some por tempo"). Only read when pageLifecycle(page)
// is "popup" — called/lock pages ignore it entirely.
export function pagePopupTimeout(page) {
    return page?.popupTimeout ?? 5000;
}

// The call stack an island's mirror renders from (decision 1e.2): invoking
// a page pushes it, keeping at most this many entries — the oldest falls
// off the bottom first, never the page just invoked. Each entry is
// { page, monitor } — decision 1e.3b: a called page sticks to whichever
// monitor was focused at the moment of its own call, not wherever focus
// is right now (measuring the live-focus reading showed it dragging the
// page from one mirror to another the instant focus moved, which is not
// what "aparece no monitor focado" meant). pushCall/popCall don't care
// what an entry contains — generic push/trim/drop over an array — only
// topOfCall below reads the shape.
export const CALL_STACK_LIMIT = 5;

export function pushCall(stack, entry) {
    return [...(stack ?? []), entry].slice(-CALL_STACK_LIMIT);
}

// Unstacking: drop the top entry. An empty result means "back to idle" —
// island/Island.qml's currentPageName falls back there on its own, nothing
// special-cased here.
export function popCall(stack) {
    return (stack ?? []).slice(0, -1);
}

// The top entry ({ page, monitor }), or null once the stack is empty.
export function topOfCall(stack) {
    const current = stack ?? [];
    return current.length > 0 ? current[current.length - 1] : null;
}

export function findIsland(config, name) {
    return (config.islands ?? []).find((island) => island.name === name);
}

export function findPage(config, name) {
    return (config.pages ?? {})[name];
}

export function listIslands(config) {
    return config.islands ?? [];
}

// What the CLI's `set` accepts on an island, and what makes a value valid
// (decision 0.502i: a fixed list, not inferred from the config's shape — an
// unknown key or a value pointing at something that doesn't exist is
// refused, config.json stays untouched). 0.503 adds anchor/offset/size;
// 0.504 adds gap — exactly what the Settings Islands page needs, nothing
// more.
export const ISLAND_SETTABLE_KEYS = ["page", "layer", "anchor", "offset", "size", "gap", "autohide", "autohideMode", "enabled"];
export const VALID_LAYERS = ["background", "bottom", "top", "overlay"];
export const ANCHOR_EDGES = ["top", "bottom", "left", "right"];
export const AUTOHIDE_MODES = ["always", "window", "fullscreen"];

// What `vtnc autohide set` accepts — the global side of decision 11.2c/
// 12.4, the same closed-list pattern as ISLAND_SETTABLE_KEYS.
export const AUTOHIDE_GLOBAL_KEYS = ["enabled", "mode", "distance"];

// ---------------------------------------------------------------------
// Monitores (0.523)
//
// Dois assuntos vivem aqui, e os dois ja estavam decididos ha tempo sem
// ninguem poder escreve-los: o fator de celula por monitor (2c.1), que
// `core/grid.mjs` le desde a 0.501 e nenhuma parte do projeto escrevia, e
// a politica de islands por monitor (1c.4).

export const MONITOR_SETTABLE_KEYS = ["factor", "policy", "islands"];

// "Por padrao a island aparece em todos os monitores. Na pagina Monitors o
// usuario escolhe entre mostrar todas as islands, bloquear as de sua
// escolha ou permitir apenas as de sua escolha." (1c.4, palavra por
// palavra.) Tres modos, e nao um par de listas: uma lista de bloqueio e
// uma de permissao ao mesmo tempo criariam um caso em que as duas
// discordam, e aquele monitor nao teria resposta.
export const MONITOR_POLICIES = ["all", "block", "only"];

export function defaultMonitorEntry() {
    return { factor: 1.0, policy: "all", islands: [] };
}

export function monitorEntry(config, monitorName) {
    const entry = (config.monitors ?? {})[monitorName];
    return Object.assign(defaultMonitorEntry(), entry ?? {});
}

// Um monitor sem entrada aceita tudo, e e por isso que `monitors: {}` e o
// padrao: plugar uma tela nova nao pode fazer a shell sumir dela ate
// alguem configurar. O mesmo principio da 4.3 para plugins.
export function islandAllowedOn(config, monitorName, islandName) {
    const entry = monitorEntry(config, monitorName);
    const listed = (entry.islands ?? []).includes(islandName);
    if (entry.policy === "block") return !listed;
    if (entry.policy === "only") return listed;
    return true;
}

// O que uma tela recebe: as islands ativas (14.4) que a politica dela
// deixa passar. E a unica funcao que o IslandManager precisa chamar.
export function islandsForMonitor(config, monitorName) {
    return enabledIslands(config)
        .filter((island) => islandAllowedOn(config, monitorName, island.name));
}

export function parseMonitorSetValue(key, raw) {
    if (key === "factor") return Number(raw);
    if (key === "islands") {
        try {
            return JSON.parse(raw);
        } catch (error) {
            return undefined;
        }
    }
    return raw; // policy: uma string da lista fechada
}

export function validateMonitorSet(key, value, config) {
    if (!MONITOR_SETTABLE_KEYS.includes(key))
        return `unknown key "${key}" for monitor set (try: ${MONITOR_SETTABLE_KEYS.join(", ")})`;

    if (key === "factor") {
        if (typeof value !== "number" || !Number.isFinite(value))
            return `invalid factor: must be a number`;
        // 2c.1 chama o fator de "ajuste fino em cima da escala do
        // Hyprland". Um fator de 0 some com a shell e um negativo inverte
        // a geometria - os dois sao irrecuperaveis sem editar o JSON, que
        // e justamente o que esta etapa veio evitar. O teto nao e
        // arbitrario: acima de 4x uma island de 40 celulas passa de
        // qualquer tela que exista hoje.
        if (value <= 0) return `invalid factor: must be greater than zero`;
        if (value > 4) return `invalid factor: ${value} is beyond 4.0, which no screen can show`;
        return null;
    }

    if (key === "policy") {
        return MONITOR_POLICIES.includes(value)
            ? null
            : `invalid policy: "${value}" (must be one of: ${MONITOR_POLICIES.join(", ")})`;
    }

    if (key === "islands") {
        if (!Array.isArray(value))
            return `invalid islands: must be a JSON array of island names, e.g. ["barra"]`;
        for (const name of value) {
            if (typeof name !== "string") return `invalid islands: every entry must be a name`;
            // Nomear uma island que nao existe e quase sempre erro de
            // digitacao, e uma lista com um nome errado nao avisa nada
            // sozinha: ela simplesmente nao faz o que o usuario queria.
            if (!findIsland(config, name)) return `no such island: "${name}"`;
        }
        return null;
    }

    return null;
}

// What `vtnc hyprland set` accepts (0.507). Same closed-list pattern again:
// "enabled" is the consent flag (decision 10.3b), "keybinds" replaces the
// whole array in one shot, the same way anchor/offset/size travel as one
// JSON object for `island set` below.
export const HYPRLAND_SETTABLE_KEYS = ["enabled", "keybinds"];

// O que `vtnc page <nome> set` aceita (0.508). Mesma lista fechada de
// sempre. As duas viajam como um argumento JSON unico, do mesmo jeito que
// `anchor`/`offset`/`size` do island e `keybinds` do hyprland: a grade e um
// objeto, e `widgets` e a lista inteira de uma vez - a page e dona das
// instancias (decisao 6.1), entao trocar a lista e a operacao natural.
export const PAGE_SETTABLE_KEYS = ["grid", "widgets"];

export function defaultPage() {
    return { grid: { cols: 10, rows: 4 }, widgets: [] };
}

// ---------------------------------------------------------------------
// Criar uma island (0.521)
//
// Ate aqui uma island so existia se alguem a escrevesse no config.json a
// mao: nem a CLI nem a Settings sabiam criar uma. Pages tinham `create`
// desde a 0.508; islands, nao.

// O nome de uma island e endereco: a CLI procura por ele (`vtnc island
// <nome> ...`), e um keybind do usuario pode cita-lo. Por isso ele segue a
// mesma regra de segmento que um id de plugin - minusculo, sem ponto, sem
// espaco. Um nome com espaco funcionaria dentro do JSON e quebraria na
// linha de comando, que e o pior dos dois mundos.
const ISLAND_NAME = /^[a-z][a-z0-9-]*$/;

export function islandNameProblem(name) {
    if (!name) return "a island precisa de um nome";
    if (!ISLAND_NAME.test(name))
        return `"${name}" precisa ser minusculo, comecar com letra e usar so letras, numeros e hifen`;
    return null;
}

// Uma island nova nasce ANCORADA E VISIVEL, nao solta no meio da tela.
//
// Sem page ela desenha o estado empty (decisao 14.3): a bolinha de 2x2, no
// topo, onde da para ver e clicar. O `size` abaixo so passa a valer quando
// o usuario escolher uma page - ate la ele esta guardado, nao aplicado.
// Nascer invisivel seria pior do que nao criar: o usuario clica em "new",
// nada acontece na tela, e ele conclui que o botao esta quebrado.
//
// `page: ""` e deliberado e nao e um buraco: escolher a page e o proximo
// gesto do usuario, e adivinhar uma page existente aqui faria a island
// nova aparecer vestida de outra coisa qualquer.
export function defaultIsland(name) {
    return {
        name: name,
        anchor: { top: true },
        offset: { x: 0, y: 0 },
        size: { w: 8, h: 3 },
        gap: 0,
        layer: "top",
        page: "",
    };
}

// O nome automatico da decisao 14.1. O usuario nao precisa inventar um
// nome para ver uma island na tela; renomear vem depois, e e dele.
// Procura o primeiro livre em vez de contar quantas existem, senao apagar
// a island2 e criar outra devolveria um nome ja usado.
// Desativada guarda tudo e so sai de cena (decisao 14.4). Ausente conta
// como ligada, pela mesma razao que um plugin sem entrada conta como
// habilitado: a island existe porque alguem a criou, e exigir um segundo
// comando para ela aparecer faria toda island antiga sumir nesta versao.
export function islandEnabled(island) {
    return (island?.enabled ?? true) !== false;
}

export function enabledIslands(config) {
    return listIslands(config).filter(islandEnabled);
}

// Duplicar muda SO o nome e a posicao (decisao 14.5): page, gatilhos e
// configuracoes continuam iguais, apontando para as mesmas pages.
//
// O nome ganha "-copia" e, se ja houver uma copia, um numero - nao
// "_copia", porque sublinhado nao passa na regra de segmento da 14.7.
export function copyIslandName(config, name) {
    const taken = new Set(listIslands(config).map((island) => island.name));
    const base = `${name}-copia`;
    if (!taken.has(base)) return base;
    for (let n = 2; ; n += 1) {
        const candidate = `${base}${n}`;
        if (!taken.has(candidate)) return candidate;
    }
}

// "procurando um lugar vazio proximo do original" (14.5). Lugar vazio aqui
// e deslocamento livre: duas islands com a MESMA ancora e o MESMO
// deslocamento se sobrepoem, e a 1c.6 diz que islands nao se sobrepoem.
//
// Desce no eixo que a ancora deixa livre - para quem esta preso em cima,
// o caminho e para baixo - e anda de uma altura por vez, para a copia
// encostar na original em vez de aparecer do outro lado da tela.
export function freeOffsetNear(config, island) {
    const anchor = island.anchor ?? {};
    const size = island.size ?? { w: 1, h: 1 };
    const base = island.offset ?? { x: 0, y: 0 };
    const vertical = !anchor.left || !anchor.right || anchor.top || anchor.bottom;
    const step = vertical
        ? { x: 0, y: (size.h ?? 1) }
        : { x: (size.w ?? 1), y: 0 };
    // Uma ancora presa em baixo cresce para cima: somar iria para fora.
    const sign = anchor.bottom && !anchor.top ? -1 : 1;

    const occupied = new Set(listIslands(config)
        .filter((other) => sameAnchor(other.anchor ?? {}, anchor))
        .map((other) => `${(other.offset ?? {}).x ?? 0},${(other.offset ?? {}).y ?? 0}`));

    for (let n = 1; n <= 64; n += 1) {
        const candidate = {
            x: (base.x ?? 0) + step.x * n * sign,
            y: (base.y ?? 0) + step.y * n * sign,
        };
        if (!occupied.has(`${candidate.x},${candidate.y}`)) return candidate;
    }
    // 64 copias na mesma ancora: devolve o original em vez de girar para
    // sempre. Sobrepostas, mas existentes e moviveis pela tela.
    return { x: base.x ?? 0, y: base.y ?? 0 };
}

function sameAnchor(a, b) {
    return ANCHOR_EDGES.every((edge) => !!a[edge] === !!b[edge]);
}

// Quais keybinds citam este nome. Renomear NAO reescreve os comandos do
// usuario (decisao 14.1 manda "avisar", nao adivinhar): um comando e texto
// livre (7.5), e trocar pedaco de string dentro dele acertaria o caso
// facil e estragaria o dificil. Entao a shell aponta onde vai quebrar e
// deixa a edicao com quem escreveu.
export function keybindsMentioning(config, name) {
    const keybinds = (config.hyprland ?? {}).keybinds ?? [];
    return keybinds
        .filter((bind) => (bind.commands ?? []).some((command) => mentionsIsland(command, name)))
        .map((bind) => bind.key);
}

function mentionsIsland(command, name) {
    // "island <nome>" como palavras inteiras: sem isto, renomear "bar"
    // acusaria todo comando que cite "barra".
    return new RegExp(`(^|\\s)island\\s+${name}(\\s|$)`).test(String(command ?? ""));
}

export function nextIslandName(config, prefix = "island") {
    const taken = new Set(listIslands(config).map((island) => island.name));
    for (let n = 1; ; n += 1) {
        const candidate = prefix + n;
        if (!taken.has(candidate)) return candidate;
    }
}

// anchor/offset/size travel through the CLI as a single JSON-encoded
// argument (they're objects, not scalars like page/layer); this turns the
// raw command-line string into the value validateIslandSet checks and
// island[key] eventually stores. Invalid JSON becomes undefined, which the
// shape checks below already reject with a clear message — no special case
// needed for "that wasn't JSON at all". gap (0.504) is a plain number, one
// cell count, never four sides (decision 2d.3) — Number() on a non-numeric
// string gives NaN, which the gap check below also rejects on its own.
export function parseIslandSetValue(key, raw) {
    if (key === "anchor" || key === "offset" || key === "size") {
        try {
            return JSON.parse(raw);
        } catch (error) {
            return undefined;
        }
    }
    if (key === "gap") {
        return Number(raw);
    }
    if (key === "autohide" || key === "enabled") {
        if (raw === "true") return true;
        if (raw === "false") return false;
        return undefined;
    }
    return raw; // layer, page, autohideMode: plain strings already
}

// Same shape as parseIslandSetValue, for the global `vtnc autohide set`
// (0.505). Kept separate because the two closed key lists don't overlap
// and mixing them would let a typo'd namespace silently parse the other
// one's keys.
export function parseAutohideGlobalValue(key, raw) {
    if (key === "enabled") {
        if (raw === "true") return true;
        if (raw === "false") return false;
        return undefined;
    }
    if (key === "distance") {
        return Number(raw);
    }
    return raw; // mode
}

// Same shape as parseIslandSetValue, for `vtnc hyprland set` (0.507).
// "keybinds" is the whole array, JSON-encoded the same way anchor/offset/
// size are for `island set` — invalid JSON becomes undefined, which
// validateHyprlandSet below already rejects on its own.
export function parseHyprlandSetValue(key, raw) {
    if (key === "enabled") {
        if (raw === "true") return true;
        if (raw === "false") return false;
        return undefined;
    }
    if (key === "keybinds") {
        try {
            return JSON.parse(raw);
        } catch (error) {
            return undefined;
        }
    }
    return raw;
}

function isValidKeybind(value) {
    if (!isPlainObject(value)) return false;
    if (typeof value.key !== "string" || value.key.trim() === "") return false;
    if (!Array.isArray(value.commands) || !value.commands.every((c) => typeof c === "string")) return false;
    if (typeof value.enabled !== "boolean") return false;
    if (value.description !== undefined && typeof value.description !== "string") return false;
    return true;
}

// Returns an error string, or null if `value` (already run through
// parseHyprlandSetValue) is fine for `key` on the global hyprland config.
export function validateHyprlandSet(key, value) {
    if (!HYPRLAND_SETTABLE_KEYS.includes(key)) {
        return `unknown key "${key}" for hyprland set (try: ${HYPRLAND_SETTABLE_KEYS.join(", ")})`;
    }
    if (key === "enabled") {
        return typeof value === "boolean" ? null : `invalid enabled: must be true or false`;
    }
    if (key === "keybinds") {
        if (!Array.isArray(value)) return `invalid keybinds: must be a JSON array`;
        for (const keybind of value) {
            if (!isValidKeybind(keybind)) {
                return `invalid keybinds: each entry needs a non-empty "key" (string), a "commands" array of strings and an "enabled" boolean — "description" is an optional string`;
            }
        }
        return null;
    }
    return null;
}

// Mesma forma do parseIslandSetValue: as duas chaves do page sao objetos,
// entao as duas chegam como JSON. JSON invalido vira undefined, que o
// validatePageSet abaixo ja recusa sozinho.
export function parsePageSetValue(key, raw) {
    if (key === "grid" || key === "widgets") {
        try {
            return JSON.parse(raw);
        } catch (error) {
            return undefined;
        }
    }
    return raw;
}

function isWholeNumber(value, min) {
    return typeof value === "number" && Number.isInteger(value) && value >= min;
}

// Uma celula precisa dos quatro numeros: sem w/h o widget nasce invisivel, e
// sem x/y ele empilha no canto sem o usuario entender por que.
function isValidCell(cell) {
    if (!isPlainObject(cell)) return false;
    return isWholeNumber(cell.x, 0) && isWholeNumber(cell.y, 0)
        && isWholeNumber(cell.w, 1) && isWholeNumber(cell.h, 1);
}

function isValidWidgetInstance(value) {
    if (!isPlainObject(value)) return false;
    if (typeof value.module !== "string" || value.module.trim() === "") return false;
    if (value.face !== undefined && typeof value.face !== "string") return false;
    if (value.options !== undefined) {
        if (!isPlainObject(value.options)) return false;
        for (const perFace of Object.values(value.options)) {
            if (!isPlainObject(perFace)) return false;
        }
    }
    return isValidCell(value.cell);
}

// As opcoes guardadas numa instancia, conferidas contra o schema que o
// face declarou (0.510, decisao 3.4d: quem impoe min/max, a lista fechada
// e o papel de cor e a shell, nao a face). Devolve uma string de erro ou
// null.
//
// Confere SO o que da para conferir. Opcoes guardadas debaixo de uma face
// que nao existe (ou nao existe mais) ficam onde estao sem reclamacao: sao
// a memoria da decisao 4.4, e recusa-las aqui faria "trocar de face e
// voltar" perder tudo. Chave desconhecida dentro de uma face conhecido
// tambem passa, pelo mesmo motivo — o que ela NAO faz e chegar à face,
// que so recebe o que declarou.
function optionsError(widget, catalog) {
    if (!isPlainObject(widget.options)) return null;
    if (!catalog) return null;
    for (const [faceName, values] of Object.entries(widget.options)) {
        if (!faceMeta(catalog, widget.module, faceName)) continue;
        const schema = usableSchema(optionSchemaOf(catalog, widget.module, faceName));
        for (const [key, value] of Object.entries(values)) {
            const declaration = schema.find((entry) => entry.key === key);
            if (!declaration) continue;
            const error = validateOptionValue(declaration, value);
            if (error) {
                return `invalid widgets: option "${key}" of face "${faceName}" on ${widget.module}: ${error}`;
            }
        }
    }
    return null;
}

// 0.533: a acao que o usuario ligou a um clique. Recusada AQUI, na
// escrita, e nao so na hora do clique — senao a tela de configuracao
// teria de validar por conta propria, que e exatamente o que a 6.3
// proibe, e o usuario so descobriria o erro clicando.
//
// Sem catalogo nao da para dizer se o module aceita a entrada, e um
// `vtnc` rodando sem a shell nao pode recusar config por isso: na
// duvida, deixa passar e a Page avisa no clique.
function inputsError(widget, catalog) {
    if (!isPlainObject(widget.inputs)) return null;
    if (!catalog) return null;
    const meta = moduleMeta(catalog, widget.module);
    if (!meta) return null;
    const problems = validateWidgetInputs(widget, meta);
    if (problems.length === 0) return null;
    return `invalid widgets: ${widget.module}: ${problems[0]}`;
}

// Devolve uma string de erro, ou null se `value` (ja passado pelo
// parsePageSetValue) serve para `key` numa page.
export function validatePageSet(key, value, catalog = null) {
    if (!PAGE_SETTABLE_KEYS.includes(key)) {
        return `unknown key "${key}" for page set (try: ${PAGE_SETTABLE_KEYS.join(", ")})`;
    }
    if (key === "grid") {
        if (!isPlainObject(value)) return "invalid grid: must be a JSON object";
        if (!isWholeNumber(value.cols, 1) || !isWholeNumber(value.rows, 1)) {
            return "invalid grid: cols and rows must be whole numbers of at least 1";
        }
        return null;
    }
    if (key === "widgets") {
        if (!Array.isArray(value)) return "invalid widgets: must be a JSON array";
        for (const widget of value) {
            if (!isValidWidgetInstance(widget)) {
                return 'invalid widgets: each entry needs a non-empty "module" and a "cell" with whole-number x, y (0 or more) and w, h (1 or more) — "face" is an optional string and "options" an optional object keyed by face name';
            }
            const optionError = optionsError(widget, catalog);
            if (optionError) return optionError;
            const inputError = inputsError(widget, catalog);
            if (inputError) return inputError;
        }
        return null;
    }
    return null;
}

function isPlainObject(value) {
    return typeof value === "object" && value !== null && !Array.isArray(value);
}

// Returns an error string, or null if `value` (already run through
// parseIslandSetValue) is fine for `key` on an island in this `config`.
export function validateIslandSet(key, value, config) {
    if (!ISLAND_SETTABLE_KEYS.includes(key)) {
        return `unknown key "${key}" for island set (try: ${ISLAND_SETTABLE_KEYS.join(", ")})`;
    }

    // A string vazia e o estado em que uma island NASCE (0.521): sem page,
    // desenhando o estado empty da 14.3. Antes da 0.522 ela so era
    // alcancavel na criacao - `set page ""` era recusado, porque nenhuma
    // page se chama assim - e o resultado era que vestir uma island nao
    // tinha volta a nao ser apagando e criando de novo. Desvestir e uma
    // operacao legitima, e agora ela existe.
    if (key === "page") {
        if (value === "") return null;
        return findPage(config, value) ? null : `no such page: "${value}"`;
    }

    if (key === "enabled") {
        return typeof value === "boolean" ? null : `invalid enabled: must be true or false`;
    }

    if (key === "layer") {
        return VALID_LAYERS.includes(value) ? null : `invalid layer: "${value}" (must be one of: ${VALID_LAYERS.join(", ")})`;
    }

    if (key === "anchor") {
        if (!isPlainObject(value)) return `invalid anchor: must be a JSON object, e.g. {"top":true,"left":true}`;
        for (const edge of Object.keys(value)) {
            if (!ANCHOR_EDGES.includes(edge)) return `invalid anchor: unknown edge "${edge}" (must be one of: ${ANCHOR_EDGES.join(", ")})`;
            if (typeof value[edge] !== "boolean") return `invalid anchor: "${edge}" must be true or false`;
        }
        return null;
    }

    if (key === "offset" || key === "size") {
        const fields = key === "offset" ? ["x", "y"] : ["w", "h"];
        if (!isPlainObject(value)) return `invalid ${key}: must be a JSON object with ${fields.join(" and ")}`;
        for (const field of fields) {
            if (typeof value[field] !== "number" || !Number.isFinite(value[field])) {
                return `invalid ${key}: "${field}" must be a number`;
            }
            if (key === "size" && value[field] <= 0) return `invalid size: "${field}" must be greater than zero`;
        }
        return null;
    }

    if (key === "gap") {
        return Number.isInteger(value) && value >= 0 ? null : `invalid gap: must be a whole number of cells, zero or more`;
    }

    if (key === "autohide") {
        return typeof value === "boolean" ? null : `invalid autohide: must be true or false`;
    }

    if (key === "autohideMode") {
        return AUTOHIDE_MODES.includes(value) ? null : `invalid autohideMode: "${value}" (must be one of: ${AUTOHIDE_MODES.join(", ")})`;
    }

    return null;
}

// Returns an error string, or null if `value` (already run through
// parseAutohideGlobalValue) is fine for `key` on the global autohide
// config (0.505, decision 12.4: distance is global-only, never per-island).
export function validateAutohideGlobalSet(key, value) {
    if (!AUTOHIDE_GLOBAL_KEYS.includes(key)) {
        return `unknown key "${key}" for autohide set (try: ${AUTOHIDE_GLOBAL_KEYS.join(", ")})`;
    }
    if (key === "enabled") {
        return typeof value === "boolean" ? null : `invalid enabled: must be true or false`;
    }
    if (key === "mode") {
        return AUTOHIDE_MODES.includes(value) ? null : `invalid mode: "${value}" (must be one of: ${AUTOHIDE_MODES.join(", ")})`;
    }
    if (key === "distance") {
        return Number.isInteger(value) && value >= 0 ? null : `invalid distance: must be a whole number of cells, zero or more`;
    }
    return null;
}
