// O manifesto de um plugin, e a validacao dele (0.512).
//
// Um plugin e uma pasta com um `plugin.json` na raiz. O manifesto diz quem
// o plugin e, contra qual nivel de API ele foi escrito, e ONDE estao as
// entradas que ele traz - uma lista de pastas, nao o conteudo delas. O
// conteudo de cada entrada fica no `meta.json` da propria pasta (decisao
// 19.1, "cada pasta se descreve"), e e o que um terceiro escreve.
//
// Por que o manifesto lista as pastas em vez de a shell varrer a arvore:
// varrer exige listar diretorio em QML, que so existe de forma assincrona
// (FolderListModel), e uma cascata assincrona dentro da carga da shell e
// bem mais fragil do que uma leitura por arquivo. Com o indice no
// manifesto a varredura e uma listagem so - a das pastas de plugin - e
// dali em diante tudo e leitura direta. O preco e o indice poder discordar
// do disco; um teste de camada 1 compara os dois e reprova a diferenca.
//
// Tudo aqui e funcao pura: o node importa este arquivo nos testes e na
// CLI, e o QML importa o mesmo arquivo na shell. Quem le disco e quem fala
// com o Qt esta em outro lugar (core/PluginRegistry.qml, cli/lib/plugins.js).

// O nivel de API e um inteiro cumulativo (decisao do Theo em 4.x, no molde
// do Noctalia): o plugin declara o nivel MAIS ANTIGO de que precisa, e a
// shell aceita de MIN ate CURRENT. Nao e semver da interface: a 5b.3 diz
// que nao existe versionamento da interface module-face, e isto nao e
// isso - e so uma faixa para a shell poder recusar com motivo em vez de
// quebrar no meio.
export const PLUGIN_API_MIN = 1;
export const PLUGIN_API_CURRENT = 1;

// Um segmento, sem ponto: o ponto separa o plugin do module
// ("vtnc.clock"), entao um id com ponto dentro tornaria o endereco
// ambiguo. A unicidade vem do banco curado pelo Theo (decisao 4.6), nao de
// um prefixo de autor - o autor e campo do manifesto.
const SEGMENT = /^[a-z][a-z0-9-]*$/;
const SEMVER = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/;
// O endereco de um module ou de um service: plugin.nome. O mesmo formato
// para os dois porque e o mesmo principio (decisao 4.2, "o prefixo
// identifica o pacote") - e porque um module precisa poder pedir o service
// de OUTRO plugin, que e o caso que a decisao 5.5 descreve: um pacote so
// visual declara que usa o module e o service do vtnc.
const QUALIFIED_ID = /^[a-z][a-z0-9-]*\.[a-z][a-z0-9-]*$/;

export function apiCompatible(pluginApi) {
    return Number.isInteger(pluginApi) && pluginApi >= PLUGIN_API_MIN && pluginApi <= PLUGIN_API_CURRENT;
}

// Um caminho dentro do plugin: relativo, sem subir de pasta, sem comecar
// na raiz. E a unica coisa estrutural que a shell impoe a um caminho; ela
// nao impede o QML de dentro da pasta de fazer o que quiser (4.6).
function pathProblem(value, label) {
    if (typeof value !== "string" || value.length === 0) return `${label} precisa ser um caminho`;
    if (value.startsWith("/")) return `${label} nao pode ser caminho absoluto`;
    if (value.startsWith("file:")) return `${label} nao pode ser URL`;
    const parts = value.split("/");
    if (parts.some((part) => part === "" || part === "." || part === ".."))
        return `${label} nao pode sair da pasta do plugin`;
    return null;
}

function stringList(value, label, errors, check) {
    if (value === undefined) return [];
    if (!Array.isArray(value)) {
        errors.push(`${label} precisa ser uma lista`);
        return [];
    }
    value.forEach((entry, i) => {
        const problem = check(entry, `${label}[${i}]`);
        if (problem) errors.push(problem);
    });
    return value;
}

export function validateManifest(manifest) {
    const errors = [];
    if (!manifest || typeof manifest !== "object" || Array.isArray(manifest)) {
        return { ok: false, errors: ["o manifesto precisa ser um objeto JSON"] };
    }
    if (!SEGMENT.test(manifest.id ?? ""))
        errors.push(`id "${manifest.id}" precisa ser um segmento minusculo, sem ponto`);
    if (!SEMVER.test(manifest.version ?? ""))
        errors.push(`version "${manifest.version}" precisa ser semver (1.2.3)`);
    if (!Number.isInteger(manifest.pluginApi))
        errors.push(`pluginApi "${manifest.pluginApi}" precisa ser um inteiro`);
    if (typeof manifest.author !== "string" || manifest.author.length === 0)
        errors.push("author precisa estar preenchido");

    stringList(manifest.modules, "modules", errors, pathProblem);
    stringList(manifest.faces, "faces", errors, pathProblem);
    // 0.513: `services` passou de lista de NOMES a lista de PASTAS, como
    // `modules` e `faces` ja eram. O nome agora vem do meta.json da pasta
    // (decisao 4.13), que e o unico lugar onde ele fica - antes o nome
    // estava no manifesto e o resto do service em services/<nome>/, e a
    // shell so encontrava o QML porque o caminho estava chumbado num
    // switch dentro dela.
    stringList(manifest.services, "services", errors, pathProblem);

    return { ok: errors.length === 0, errors };
}

export function validateModuleMeta(meta) {
    const errors = [];
    if (!meta || typeof meta !== "object" || Array.isArray(meta))
        return { ok: false, errors: ["o meta do module precisa ser um objeto JSON"] };
    if (!SEGMENT.test(meta.module ?? ""))
        errors.push(`module "${meta.module}" precisa ser um segmento minusculo, sem o prefixo do plugin`);
    if (typeof meta.title !== "string" || meta.title.length === 0) errors.push("title precisa estar preenchido");
    const componentProblem = pathProblem(meta.component, "component");
    if (componentProblem) errors.push(componentProblem);
    else if (!meta.component.endsWith(".qml")) errors.push("component precisa ser um .qml");
    if (!SEGMENT.test(meta.defaultFace ?? "")) errors.push("defaultFace precisa nomear uma face");
    // O module pede services pelo nome COMPLETO, plugin.service, pelo
    // mesmo motivo que uma face nomeia o module por inteiro: o service que
    // ele usa pode nao ser do plugin dele (decisao 5.5).
    stringList(meta.services, "services", errors, (entry, label) =>
        typeof entry === "string" && QUALIFIED_ID.test(entry)
            ? null : `${label} "${entry}" precisa ser o nome completo, plugin.service`);
    if (meta.placeable !== undefined && typeof meta.placeable !== "boolean")
        errors.push("placeable precisa ser booleano");
    if (meta.placeable) {
        const cell = meta.defaultCell;
        if (!cell || !Number.isInteger(cell.w) || !Number.isInteger(cell.h) || cell.w < 1 || cell.h < 1)
            errors.push("um module placeable precisa de defaultCell { w, h } em celulas");
    }
    if (meta.provides !== undefined) {
        if (!Array.isArray(meta.provides)) errors.push("provides precisa ser uma lista");
        else meta.provides.forEach((entry, i) => {
            if (!entry || typeof entry.name !== "string" || entry.name.length === 0)
                errors.push(`provides[${i}] precisa ter name`);
            if (!["string", "int", "real", "bool", "var"].includes(entry?.kind))
                errors.push(`provides[${i}].kind "${entry?.kind}" nao e um tipo QML conhecido`);
            if (typeof entry?.doc !== "string" || entry.doc.length <= 10)
                errors.push(`provides[${i}] precisa de doc (3.5b pede documentar, nao so listar)`);
        });
    }
    return { ok: errors.length === 0, errors };
}

export function validateFaceMeta(meta) {
    const errors = [];
    if (!meta || typeof meta !== "object" || Array.isArray(meta))
        return { ok: false, errors: ["o meta da face precisa ser um objeto JSON"] };
    if (!SEGMENT.test(meta.face ?? "")) errors.push(`face "${meta.face}" precisa ser um segmento minusculo`);
    // O module vem com o nome COMPLETO, de proposito: uma face pode vestir
    // um module de outro plugin (e o caso que faz "qualquer um escreve
    // estilos" ser verdade), entao ela precisa poder nomear quem nao e dela.
    if (!QUALIFIED_ID.test(meta.module ?? ""))
        errors.push(`module "${meta.module}" precisa ser o nome completo, plugin.module`);
    if (typeof meta.title !== "string" || meta.title.length === 0) errors.push("title precisa estar preenchido");
    const componentProblem = pathProblem(meta.component, "component");
    if (componentProblem) errors.push(componentProblem);
    else if (!meta.component.endsWith(".qml")) errors.push("component precisa ser um .qml");
    if (meta.options !== undefined && !Array.isArray(meta.options)) errors.push("options precisa ser uma lista");
    errors.push(...optionsScreenProblems(meta));
    return { ok: errors.length === 0, errors };
}

// O escape da 3.4: uma face traz a propria tela de configuracao (0.516).
// A 3.4d chama este ponto de "exatamente onde a regra se perde", e por
// isso ele vem com limites escritos, nao com confianca.
//
// LIMITE 1, aqui: a tela NAO substitui o schema. Uma face que traz tela
// propria continua obrigada a declarar `options`, porque o schema e
// contra o que a shell valida toda escrita - sem ele, `setOption` nao tem
// com o que conferir e a tela propria viraria escrita livre na config.
//
// LIMITE 2, aqui: a altura e declarada e LIMITADA. Sem teto, uma face de
// terceiro empurraria o resto da Settings para fora da tela so por
// declarar um numero grande.
export const OPTIONS_SCREEN_MAX_ROWS = 12;

function optionsScreenProblems(meta) {
    const screen = meta.optionsScreen;
    if (screen === undefined) return [];
    if (!screen || typeof screen !== "object" || Array.isArray(screen))
        return ["optionsScreen precisa ser um objeto { component, rows }"];

    const errors = [];
    const componentProblem = pathProblem(screen.component, "optionsScreen.component");
    if (componentProblem) errors.push(componentProblem);
    else if (!screen.component.endsWith(".qml")) errors.push("optionsScreen.component precisa ser um .qml");

    if (!Number.isInteger(screen.rows) || screen.rows < 1 || screen.rows > OPTIONS_SCREEN_MAX_ROWS)
        errors.push(`optionsScreen.rows precisa ser um inteiro de 1 a ${OPTIONS_SCREEN_MAX_ROWS}`);

    if (!Array.isArray(meta.options) || meta.options.length === 0)
        errors.push("uma face com optionsScreen continua obrigada a declarar options: e contra o schema que a shell valida toda escrita");

    return errors;
}

// O meta de um service. Menos campos que o de um module de proposito: um
// service nao tem aparencia, nao tem opcoes e nao vai para page nenhuma -
// ele e codigo que fala com o sistema, ligado e desligado pela shell
// (decisao 5.2). O que a shell precisa saber dele e so o nome, o titulo
// para listar, e qual QML instanciar.
// Os verbos que um plugin pode declarar para si (0.515). `call` e
// momentaneo e `get` devolve estado, como em toda a CLI (decisao 6.1).
//
// `set` NAO esta aqui, de proposito: quem escreve na subarvore de um
// plugin e `vtnc plugin <id> set` (0.514), que grava no arquivo sem a
// shell no ar. Deixar um plugin declarar o proprio `set` daria duas
// grafias para a mesma escrita, e a segunda passaria pela shell, que e
// justamente o caminho que a 4b.4 evita.
//
// `list` tambem nao: listar os comandos de um plugin e a shell que faz,
// a partir deste mesmo manifesto, e um plugin nao pode redefinir isso
// sem esconder os proprios comandos.
export const PLUGIN_VERBS = ["call", "get"];

function commandProblems(commands, seen) {
    const errors = [];
    if (commands === undefined) return errors;
    if (!Array.isArray(commands)) return ["commands precisa ser uma lista"];
    for (const command of commands) {
        if (!command || typeof command !== "object" || Array.isArray(command)) {
            errors.push("cada comando precisa ser um objeto JSON");
            continue;
        }
        if (!SEGMENT.test(command.name ?? "")) {
            errors.push(`o comando "${command.name}" precisa de um nome minusculo, sem pontos`);
            continue;
        }
        if (seen.has(command.name))
            errors.push(`o comando "${command.name}" esta declarado duas vezes no mesmo plugin`);
        seen.add(command.name);
        if (!Array.isArray(command.verbs) || command.verbs.length === 0)
            errors.push(`o comando "${command.name}" precisa declarar ao menos um verbo`);
        else
            for (const verb of command.verbs)
                if (!PLUGIN_VERBS.includes(verb))
                    errors.push(`o comando "${command.name}" declara o verbo "${verb}", que um plugin nao pode declarar (so ${PLUGIN_VERBS.join(", ")})`);
        if (typeof command.summary !== "string" || command.summary.length === 0)
            errors.push(`o comando "${command.name}" precisa de um summary, que e o que a ajuda mostra`);
    }
    return errors;
}

export function validateServiceMeta(meta, seenCommands = new Set()) {
    const errors = [];
    if (!meta || typeof meta !== "object" || Array.isArray(meta))
        return { ok: false, errors: ["o meta do service precisa ser um objeto JSON"] };
    if (!SEGMENT.test(meta.service ?? ""))
        errors.push(`service "${meta.service}" precisa ser um segmento minusculo, sem o prefixo do plugin`);
    if (typeof meta.title !== "string" || meta.title.length === 0) errors.push("title precisa estar preenchido");
    const componentProblem = pathProblem(meta.component, "component");
    if (componentProblem) errors.push(componentProblem);
    else if (!meta.component.endsWith(".qml")) errors.push("component precisa ser um .qml");
    errors.push(...commandProblems(meta.commands, seenCommands));
    return { ok: errors.length === 0, errors };
}
