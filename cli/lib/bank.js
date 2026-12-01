// O lado de I/O do banco (0.517): git, disco, e nada mais.
//
// A invariante do passo: a SHELL nunca abre socket. Só este arquivo, e só
// quando um comando `vtnc bank ...` pede. A página Plugins desenha a
// partir do que já está em disco.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, mkdirSync, rmSync, cpSync, readdirSync } from "node:fs";
import { join } from "node:path";
import { readIndex, sparseArgs, cloneArgs, fetchArgs, resetArgs, BANK_INDEX_FILE, BANK_DEFAULT_URL }
    from "../../core/bank.mjs";
import { stateDir, pluginDir } from "./paths.js";

export function bankRepoDir() {
    return join(stateDir(), "bank", "repo");
}

export function bankUrl(config) {
    return (config.bank ?? {}).url || process.env.VTNC_BANK_URL || BANK_DEFAULT_URL;
}

// Uma falha de git e a unica falha deste projeto que o usuario nao
// causou: sem rede, URL errada, repositorio privado. Ela vira mensagem, e
// nao a pilha do node - que foi o que apareceu na primeira vez que o
// `pull` recusou.
export class BankError extends Error {}

function git(args, cwd) {
    try {
        return gitRaw(args, cwd);
    } catch (error) {
        const said = (error.stderr ? error.stderr.toString() : "").trim() || error.message;
        throw new BankError(`git ${args[0]} falhou: ${said.split("\n").pop()}`);
    }
}

function gitRaw(args, cwd) {
    return execFileSync("git", args, {
        cwd: cwd,
        encoding: "utf8",
        stdio: ["ignore", "pipe", "pipe"],
        // Um clone que pede senha ficaria pendurado para sempre, e o
        // usuario veria a CLI travada sem dizer nada.
        env: Object.assign({}, process.env, { GIT_TERMINAL_PROMPT: "0" }),
    });
}

// Quais plugins ja estao instalados, para o checkout esparso continuar
// trazendo as pastas deles depois de um `pull`.
function installedIds() {
    const dir = pluginDir();
    if (!existsSync(dir)) return [];
    return readdirSync(dir, { withFileTypes: true })
        .filter((entry) => entry.isDirectory())
        .map((entry) => entry.name);
}

// Traz (ou atualiza) a copia local do banco. E o UNICO lugar do projeto
// que fala com a rede.
export function refreshBank(config) {
    const repo = bankRepoDir();
    const url = bankUrl(config);
    if (!existsSync(join(repo, ".git"))) {
        rmSync(repo, { recursive: true, force: true });
        mkdirSync(join(repo, ".."), { recursive: true });
        git(cloneArgs(url, repo));
    } else {
        git(fetchArgs(), repo);
        git(resetArgs(), repo);
    }
    git(sparseArgs(installedIds()), repo);
    return { repo, url };
}

export function localIndex() {
    const file = join(bankRepoDir(), BANK_INDEX_FILE);
    if (!existsSync(file))
        return { entries: [], problems: ["o banco ainda nao foi baixado — rode: vtnc bank refresh"] };
    return readIndex(readFileSync(file, "utf8"));
}

// Copia a pasta do banco para a pasta de plugins. COPIA, e nao link: o
// usuario tem de poder mexer no que baixou ("usa ele como bem entender"),
// e a remocao da 0.514 recusa seguir link para fora da pasta de plugins.
export function installFromBank(id) {
    const source = join(bankRepoDir(), "plugins", id);
    if (!existsSync(source))
        throw new Error(`a pasta plugins/${id} nao existe no banco baixado`);
    const target = join(pluginDir(), id);
    mkdirSync(pluginDir(), { recursive: true });
    rmSync(target, { recursive: true, force: true });
    cpSync(source, target, { recursive: true });
    return target;
}

// Acrescenta a pasta de um plugin ao checkout esparso e a traz.
export function fetchPluginFolder(id) {
    git(sparseArgs([...installedIds(), id]), bankRepoDir());
}
