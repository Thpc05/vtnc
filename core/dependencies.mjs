// O que um plugin declara precisar, e como isso vira um lembrete.
//
// LEMBRETE, e nao portao. A decisao 5.4 mandava recusar a config quando
// faltasse algo, e a 5b.4 existia so para dar para onde voltar depois
// dessa recusa. O Theo substituiu as duas em 2026-12-04: faltar
// dependencia NAO impede nada. Nas palavras dele, se alguem quiser rodar
// o vtnc sem Hyprland, "mesmo q pareca ridiculo, a nossa cli nao vai
// fazer nada contra".
//
// Isso muda o que este arquivo tem de entregar. Nao basta responder
// "falta": ele tem de dizer o que PARA DE FUNCIONAR sem aquilo, que e a
// unica informacao capaz de fazer alguem decidir se se importa.

// Dois tipos, e nao tres.
//
// "Pacote" ficou de FORA de proposito. Verificar um pacote exige saber a
// distro e o gerenciador dela, e erraria em metade das maquinas. O nome
// do pacote entra como DICA de instalacao, que e texto, e assim pode ter
// uma por distro sem nunca mentir sobre o que esta instalado.
export const DEPENDENCY_KINDS = ["command", "font"];

export function validateDependency(dep, index) {
    const where = `dependency ${index + 1}`;
    if (!dep || typeof dep !== "object" || Array.isArray(dep))
        return `${where}: must be an object`;
    if (!DEPENDENCY_KINDS.includes(dep.need))
        return `${where}: "need" must be one of ${DEPENDENCY_KINDS.join(", ")}`;
    if (typeof dep.name !== "string" || dep.name.length === 0)
        return `${where}: needs a "name"`;
    if (typeof dep.what !== "string" || dep.what.length === 0)
        return `${where} ("${dep.name}"): needs a "what" saying what it is`;
    // `breaks` e obrigatorio, e e a escolha de desenho deste bloco. Ele
    // substitui um campo de severidade: "sem matugen, gerar tema a partir
    // de uma imagem falha" diz ao usuario se ele se importa, enquanto
    // `optional: true` nao diz nada. E, como nada bloqueia, severidade
    // nao teria consequencia alguma — seria enfeite.
    if (typeof dep.breaks !== "string" || dep.breaks.length === 0)
        return `${where} ("${dep.name}"): needs "breaks" saying what stops working without it`;
    if (dep.install !== undefined && (typeof dep.install !== "object" || Array.isArray(dep.install)))
        return `${where} ("${dep.name}"): "install" must be an object of distro -> command`;
    return null;
}

export function manifestDependencies(manifest) {
    const raw = manifest && Array.isArray(manifest.dependencies) ? manifest.dependencies : [];
    return raw;
}

export function dependencyProblems(manifest) {
    const out = [];
    if (manifest && manifest.dependencies !== undefined && !Array.isArray(manifest.dependencies))
        return [`"dependencies" must be an array`];
    manifestDependencies(manifest).forEach((dep, i) => {
        const problem = validateDependency(dep, i);
        if (problem) out.push(problem);
    });
    return out;
}

// Junta o que TODOS os plugins pedem, numa lista so, sem repetir.
//
// Dois plugins podem precisar do mesmo binario, e a tela mostra um item
// so — mas ela mostra os DOIS motivos, porque desinstalar um dos plugins
// muda o que se perde e o usuario precisa saber de onde vem a exigencia.
//
// Um plugin DESLIGADO nao conta. A decisao e do Theo: so o que esta em
// uso vira lembrete, senao desligar um plugin deixaria para tras um
// aviso sobre algo que ninguem mais usa.
export function collectDependencies(plugins) {
    const byKey = new Map();
    for (const plugin of plugins ?? []) {
        if (plugin.enabled === false) continue;
        // A entrada do catalogo, e nao o manifesto: ela guarda campos
        // escolhidos, e `dependencies` e um deles desde a 0.531.
        for (const dep of (Array.isArray(plugin.dependencies) ? plugin.dependencies : [])) {
            if (validateDependency(dep, 0)) continue;
            const key = dep.need + ":" + dep.name;
            if (!byKey.has(key)) {
                byKey.set(key, {
                    need: dep.need,
                    name: dep.name,
                    what: dep.what,
                    install: dep.install ?? {},
                    breaks: [],
                    wantedBy: [],
                });
            }
            const entry = byKey.get(key);
            if (!entry.breaks.includes(dep.breaks)) entry.breaks.push(dep.breaks);
            if (!entry.wantedBy.includes(plugin.id)) entry.wantedBy.push(plugin.id);
        }
    }
    return [...byKey.values()].sort((a, b) => (a.need + a.name).localeCompare(b.need + b.name));
}

// O resumo que a tela mostra no topo. "Tudo certo" e um estado que
// precisa de frase propria: uma lista vazia por nao faltar nada e uma
// lista vazia por nada ser pedido sao coisas diferentes.
export function summarise(checked) {
    const total = checked.length;
    const missing = checked.filter((entry) => entry.found === false).length;
    if (total === 0) return "Nothing is required — no plugin asks for anything outside vtnc.";
    if (missing === 0) return `All ${total} of the things vtnc uses are installed.`;
    return `${missing} of ${total} missing. Nothing is blocked — this is a reminder, not a gate.`;
}

// A dica de instalacao para a distro que se pediu, caindo no texto
// generico. Devolve "" quando nao ha dica: uma caixa de comando vazia e
// pior do que nenhuma.
export function installHint(entry, distro) {
    const install = entry.install ?? {};
    return install[distro] ?? install.any ?? "";
}
