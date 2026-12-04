// A unica coisa aqui que toca o sistema: olhar se um binario esta no
// PATH e se uma fonte existe. Fica na CLI, e nao na shell, pela mesma
// regra do matugen (20.2) e do banco (0.517) — quem fala com o mundo e
// a CLI, sempre.
//
// Por que a checagem NAO roda a cada escrita de config: ela nao bloqueia
// nada (o Theo substituiu a 5.4 em 2026-12-04), entao procurar binarios
// no PATH e consultar o fontconfig a cada `vtnc island ... set` seria
// gasto puro, e ninguem estaria lendo o aviso. Um lembrete precisa
// aparecer onde se olha: ao iniciar, e na pagina Dependencies. As duas
// chamam `vtnc dependency list`.

import { execFileSync } from "node:child_process";
import { collectDependencies } from "../../core/dependencies.mjs";

function onPath(name) {
    try {
        execFileSync("sh", ["-c", `command -v -- "$1" >/dev/null 2>&1`, "sh", name],
                     { stdio: "ignore" });
        return true;
    } catch {
        return false;
    }
}

// `fc-list` e ele proprio uma dependencia, e se faltar nao da para
// afirmar nem que a fonte esta la nem que nao esta. Entao devolve null,
// e a tela diz "nao deu para conferir" em vez de acusar falta que pode
// nao existir — acusar errado e pior do que nao saber.
function fontInstalled(family) {
    try {
        const out = execFileSync("fc-list", ["--format", "%{family}\\n"],
                                 { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] });
        const wanted = family.toLowerCase();
        return out.toLowerCase().split("\n").some((line) =>
            line.split(",").some((name) => name.trim() === wanted));
    } catch {
        return null;
    }
}

export function checkDependency(entry) {
    const found = entry.need === "command" ? onPath(entry.name) : fontInstalled(entry.name);
    return Object.assign({}, entry, { found: found });
}

export function checkAll(plugins) {
    return collectDependencies(plugins).map(checkDependency);
}
