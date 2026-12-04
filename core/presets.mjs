// O que e um preset, e o que ele faz com a config (bloco 6).
//
// Puro, num .mjs: o node testa isto direto, a CLI o importa para escrever
// e a shell o importa para desenhar a tela, entao os tres nunca discordam
// sobre o que um preset contem.

// As FATIAS. Cada uma junta as chaves de config que uma pagina da Settings
// edita, e e por fatia que se salva (6.2: "o preset pode ser salvo
// parcialmente") e por fatia que se faz Revert.
//
// O nome da fatia e o nome da PAGINA, e nao o da chave de config, porque e
// na pagina que o usuario marca a caixa e aperta o Revert. Que "Islands"
// leve junto o `autohide` global e detalhe de implementacao: aquele botao
// mora naquela pagina.
export const PRESET_SLICES = [
    { slice: "appearance", page: "Appearance", title: "Colours and theme", keys: ["theme"] },
    { slice: "islands", page: "Islands", title: "Islands and autohide", keys: ["islands", "autohide"] },
    { slice: "pages", page: "Pages", title: "Pages and their widgets", keys: ["pages"] },
    { slice: "monitors", page: "Monitors", title: "Per-monitor grid and policy", keys: ["monitors", "cell"] },
    { slice: "keybinds", page: "Keybinds", title: "Keybinds and Hyprland files", keys: ["hyprland"] },
    { slice: "plugins", page: "Plugins", title: "Which plugins are on", keys: ["plugins"] },
];

export const SLICE_NAMES = PRESET_SLICES.map((s) => s.slice);

const BY_SLICE = {};
const BY_PAGE = {};
for (const entry of PRESET_SLICES) {
    BY_SLICE[entry.slice] = entry;
    BY_PAGE[entry.page] = entry;
}

export function sliceMeta(slice) {
    return BY_SLICE[slice] ?? null;
}

// A fatia que uma pagina da Settings edita, ou null se aquela pagina nao
// edita config nenhuma (About, Services, Dependencies, a propria Presets).
export function sliceOfPage(page) {
    return BY_PAGE[page] ? BY_PAGE[page].slice : null;
}

export function validateSliceName(slice) {
    if (typeof slice !== "string" || !BY_SLICE[slice])
        return `unknown part "${slice}" — expected one of: ${SLICE_NAMES.join(", ")}`;
    return null;
}

// O nome de um preset vira nome de ARQUIVO, entao e restrito. Sem barra,
// sem ponto inicial, sem nome vazio: um preset chamado "../config" nao
// pode existir.
export function validatePresetName(name) {
    if (typeof name !== "string" || name.length === 0)
        return "a preset needs a name";
    if (name.length > 64)
        return "that name is too long (64 characters at most)";
    if (!/^[A-Za-z0-9][A-Za-z0-9 _-]*$/.test(name))
        return "a preset name may only contain letters, digits, spaces, - and _, and must not start with a space";
    return null;
}

export function presetFileName(name) {
    return name + ".json";
}

export function presetNameFromFile(file) {
    return file.endsWith(".json") ? file.slice(0, -5) : file;
}

export const PRESET_FORMAT = 1;

// Monta um preset a partir da config ATUAL, com as fatias pedidas.
//
// Guarda a lista de fatias explicitamente, ao lado dos dados, e nao a
// deduz das chaves presentes: uma fatia salva cujo valor e vazio (nenhuma
// island) e diferente de uma fatia que nao foi salva, e so a lista separa
// as duas. E a diferenca que a 6.2 depende - aplicar deixa intocado o que
// o preset nao contem.
export function buildPreset(config, slices, now) {
    const chosen = [];
    for (const slice of slices ?? []) {
        if (BY_SLICE[slice] && !chosen.includes(slice)) chosen.push(slice);
    }
    const data = {};
    for (const slice of chosen) {
        for (const key of BY_SLICE[slice].keys) {
            if (config && key in config) data[key] = config[key];
        }
    }
    return {
        format: PRESET_FORMAT,
        savedAt: now ?? new Date().toISOString(),
        slices: chosen,
        data: data,
    };
}

export function presetSlices(preset) {
    if (!preset || !Array.isArray(preset.slices)) return [];
    return preset.slices.filter((s) => !!BY_SLICE[s]);
}

export function presetHasSlice(preset, slice) {
    return presetSlices(preset).includes(slice);
}

export function validatePreset(preset) {
    if (!preset || typeof preset !== "object" || Array.isArray(preset))
        return "this file is not a preset";
    if (preset.format !== PRESET_FORMAT)
        return `this preset was written in format ${preset.format ?? "?"}, and this vtnc reads format ${PRESET_FORMAT}`;
    if (!Array.isArray(preset.slices))
        return "this preset does not say which parts it contains";
    if (!preset.data || typeof preset.data !== "object" || Array.isArray(preset.data))
        return "this preset has no contents";
    for (const slice of preset.slices) {
        const problem = validateSliceName(slice);
        if (problem) return problem;
    }
    return null;
}

// Aplicar escreve TUDO o que o preset contem, e so isso (6.2). As chaves
// de uma fatia que o preset nao traz ficam exatamente como estavam.
export function applyPreset(config, preset, only) {
    const next = Object.assign({}, config);
    const wanted = only ? presetSlices(preset).filter((s) => s === only) : presetSlices(preset);
    for (const slice of wanted) {
        for (const key of BY_SLICE[slice].keys) {
            if (key in preset.data) next[key] = preset.data[key];
        }
    }
    return next;
}

// --- o Revert (6.3) ---------------------------------------------------
//
// A Settings nao tem logica propria e a CLI escreve direto no config.json
// (4b.4), entao todo clique ja e permanente: nao existe edicao nao salva
// para descartar. Revert so pode ser voltar a um ponto conhecido, e o
// ponto e o ultimo preset APLICADO.
//
// Por que a copia e nao o nome: o arquivo do preset pode mudar depois de
// aplicado, e voltar para algo diferente do que se aplicou nao e voltar.
export function buildAppliedRecord(name, preset, now) {
    return {
        format: PRESET_FORMAT,
        name: name,
        appliedAt: now ?? new Date().toISOString(),
        preset: preset,
    };
}

export function appliedPresetOf(record) {
    if (!record || typeof record !== "object") return null;
    if (!record.preset || validatePreset(record.preset)) return null;
    return record.preset;
}

// Por que o Revert de uma fatia esta indisponivel, em uma frase para o
// usuario — ou null quando ele esta disponivel.
//
// Devolver o MOTIVO, e nao um booleano, e deliberado: um botao desligado
// sem explicacao e pior do que botao nenhum, e a 6.2 garante que o caso
// "o preset nao tinha esta parte" vai acontecer sempre.
export function revertProblem(record, slice) {
    const unknown = validateSliceName(slice);
    if (unknown) return unknown;
    const preset = appliedPresetOf(record);
    if (!preset)
        return "no preset has been applied yet, so there is nothing to go back to";
    if (!presetHasSlice(preset, slice))
        return `the preset "${record.name}" did not include this part, so it is unchanged by it`;
    return null;
}

export function revertSlice(config, record, slice) {
    const problem = revertProblem(record, slice);
    if (problem) return { config: config, problem: problem };
    return { config: applyPreset(config, appliedPresetOf(record), slice), problem: null };
}
