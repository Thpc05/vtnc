// Onde os presets moram, e como se le e escreve um (bloco 6).
//
// So a CLI toca estes arquivos. A shell LE o que estiver aqui, pelo mesmo
// arranjo do banco da 0.517 e do matugen da 0.524: quem fala com o disco
// e com o mundo e a CLI, sempre.

import { readFileSync, writeFileSync, mkdirSync, readdirSync, rmSync, existsSync } from "node:fs";
import { join } from "node:path";
import { configDir, stateDir, builtinPluginRoot } from "./paths.js";
import {
    presetFileName, presetNameFromFile, validatePreset, buildAppliedRecord,
} from "../../core/presets.mjs";

export class PresetError extends Error {}

// Os do usuario, ao lado do config.json dele.
export function userPresetDir() {
    return process.env.VTNC_PRESET_DIR || join(configDir(), "presets");
}

// Os de FABRICA, dentro da pasta da shell e nao em ~/.config (6.4):
// "assim e impossivel de corromper, que e o ponto dele". A CLI nunca
// escreve aqui — nem com `save`, nem com `delete`.
//
// Hoje ela nasce VAZIA, e a maquinaria tem de funcionar vazia: o Theo vai
// criar os presets de fabrica com o proprio vtnc depois que a shell
// estiver estilizada, e um deles sera o padrao e o fallback (20.9).
export function factoryPresetDir() {
    return process.env.VTNC_FACTORY_PRESET_DIR || join(builtinPluginRoot(), "presets");
}

// O retrato do ultimo preset aplicado. Estado, nao config (6.5): ninguem
// abre isto a mao, e quem o escreve e quem o le e a propria shell.
export function appliedPresetFile() {
    return join(stateDir(), "applied-preset.json");
}

function readJson(path) {
    try {
        return JSON.parse(readFileSync(path, "utf8"));
    } catch {
        return null;
    }
}

export function readPresetAt(path) {
    const parsed = readJson(path);
    if (parsed === null) return { preset: null, problem: "this file is missing or is not valid JSON" };
    const problem = validatePreset(parsed);
    return problem ? { preset: null, problem: problem } : { preset: parsed, problem: null };
}

function listDir(dir, factory) {
    if (!existsSync(dir)) return [];
    const out = [];
    for (const file of readdirSync(dir).sort()) {
        if (!file.endsWith(".json")) continue;
        const { preset, problem } = readPresetAt(join(dir, file));
        out.push({
            name: presetNameFromFile(file),
            factory: factory,
            // Um preset ilegivel aparece na lista COM o motivo, em vez de
            // sumir: sumir faz o usuario procurar um arquivo que esta la.
            problem: problem,
            slices: preset ? preset.slices : [],
            savedAt: preset ? preset.savedAt : null,
        });
    }
    return out;
}

// Os de fabrica primeiro, e um do usuario com o mesmo nome GANHA: e o que
// deixa alguem partir de um de fabrica e salvar por cima sem perder o
// original, que continua intocado dentro da pasta da shell.
export function listPresets() {
    const byName = new Map();
    for (const entry of listDir(factoryPresetDir(), true)) byName.set(entry.name, entry);
    for (const entry of listDir(userPresetDir(), false)) byName.set(entry.name, entry);
    return [...byName.values()].sort((a, b) => a.name.localeCompare(b.name));
}

export function findPresetPath(name) {
    const user = join(userPresetDir(), presetFileName(name));
    if (existsSync(user)) return { path: user, factory: false };
    const factory = join(factoryPresetDir(), presetFileName(name));
    if (existsSync(factory)) return { path: factory, factory: true };
    return null;
}

export function readPreset(name) {
    const found = findPresetPath(name);
    if (!found) throw new PresetError(`no preset called "${name}" (vtnc preset list shows them all)`);
    const { preset, problem } = readPresetAt(found.path);
    if (problem) throw new PresetError(`the preset "${name}" cannot be read: ${problem}`);
    return { preset: preset, factory: found.factory };
}

export function writePreset(name, preset) {
    const dir = userPresetDir();
    mkdirSync(dir, { recursive: true });
    writeFileSync(join(dir, presetFileName(name)), JSON.stringify(preset, null, 4) + "\n");
}

export function deletePreset(name) {
    const found = findPresetPath(name);
    if (!found) throw new PresetError(`no preset called "${name}"`);
    if (found.factory)
        throw new PresetError(`"${name}" is a factory preset and is read-only (decision 6.4) — save your own under a different name instead`);
    rmSync(found.path);
}

export function readApplied() {
    return readJson(appliedPresetFile());
}

export function writeApplied(name, preset) {
    mkdirSync(stateDir(), { recursive: true });
    writeFileSync(appliedPresetFile(), JSON.stringify(buildAppliedRecord(name, preset), null, 4) + "\n");
}
