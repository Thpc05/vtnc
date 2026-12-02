import { join } from "node:path";
import { homedir } from "node:os";

export function configDir() {
    return process.env.VTNC_CONFIG_DIR || join(homedir(), ".config", "vtnc");
}

export function configFile() {
    return join(configDir(), "config.json");
}

// Onde moram os plugins instalados (decisao do Theo em 2026-11-24): em
// ~/.local/share, nao em ~/.config. Plugin e codigo baixado, nao
// configuracao escrita pelo usuario - quem faz backup ou git da propria
// config nao leva codigo de terceiro junto.
export function pluginDir() {
    const override = process.env.VTNC_PLUGIN_DIR;
    if (override) return override;
    const dataHome = process.env.XDG_DATA_HOME || join(homedir(), ".local", "share");
    return join(dataHome, "vtnc", "plugins");
}

// A raiz do plugin embutido: a propria pasta da shell. Ele nao e um caso
// especial do carregador - e so mais uma raiz na lista que o scanner
// recebe (ver core/plugin-catalog.mjs).
export function builtinPluginRoot() {
    return process.env.VTNC_BUILTIN_ROOT || new URL("../..", import.meta.url).pathname.replace(/\/$/, "");
}

// A pasta de estado de UM plugin (0.514): a outra metade da fronteira, ao
// lado da subarvore em config.json. Fica debaixo do estado do vtnc e nao
// junto do codigo do plugin, para sobreviver a atualizacao dele - trocar a
// pasta do plugin por uma versao nova nao pode apagar o que ele guardou.
export function pluginStateDir(id) {
    return join(stateDir(), "plugins", id);
}

export function stateDir() {
    return process.env.VTNC_STATE_DIR || join(homedir(), ".local", "state", "vtnc");
}

// Onde o matugen deixa a saida dele (0.524). E estado, e nao config
// (criterio 6.5): e 100% operado pela shell e pela CLI, ninguem abre
// este arquivo a mao. A imagem escolhida, essa sim, seria config — mas
// escolher wallpaper esta fora do vtnc por enquanto.
export function matugenFile() {
    return join(stateDir(), "matugen.json");
}
