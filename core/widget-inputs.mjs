// O que um widget faz quando alguem o toca (bloco 3b).
//
// Ate aqui um widget clicado nao fazia nada. Tres decisoes mandam neste
// arquivo:
//
//   3b.1 — o module entrega uma acao padrao e o usuario sobrescreve com
//          qualquer comando da CLI;
//   3b.2 — na configuracao, um dropdown com as acoes do module mais um
//          campo de comando livre;
//   3b.3 — o module declara quais entradas aceita e pode RESERVAR
//          algumas para si, porque o volume precisa do scroll.
//
// Uma coisa que nao e obvia e sustenta o resto: toda acao e um comando
// da **CLI**, passado como argumentos, e nunca uma linha de shell. Nao
// ha `sh -c` em lugar nenhum, entao nao ha aspas para escapar, nem
// `$(...)`, nem `;` que emende um segundo comando. O pior que um campo
// de comando mal escrito faz e a CLI recusar o verbo.

export const INPUT_KINDS = ["click", "rightClick", "scroll", "hover"];

export function inputTitle(kind) {
    return { click: "Click", rightClick: "Right click", scroll: "Scroll", hover: "Hover" }[kind] ?? kind;
}

// Quebra "page launcher call bar" em argumentos, respeitando aspas.
//
// Existe porque o usuario digita UMA linha (3b.2) e a CLI recebe uma
// lista. Nao e um shell: aspas agrupam e e so isso — `$HOME` fica
// `$HOME`, e um `;` e um argumento como outro qualquer.
export function splitCommand(text) {
    const out = [];
    let current = "";
    let quote = "";
    let started = false;
    for (const ch of String(text ?? "")) {
        if (quote !== "") {
            if (ch === quote) quote = "";
            else current += ch;
            continue;
        }
        if (ch === '"' || ch === "'") { quote = ch; started = true; continue; }
        if (ch === " " || ch === "\t" || ch === "\n") {
            if (started) { out.push(current); current = ""; started = false; }
            continue;
        }
        current += ch;
        started = true;
    }
    if (started) out.push(current);
    // Aspas abertas: devolve o que deu, em vez de perder o ultimo
    // argumento em silencio. Quem valida reclama; quem executa nao fica
    // com uma lista pela metade sem ninguem ter dito nada.
    return { args: out, unterminated: quote !== "" };
}

export function moduleActions(meta) {
    const raw = meta && Array.isArray(meta.actions) ? meta.actions : [];
    return raw.filter((a) => a && typeof a.name === "string" && Array.isArray(a.command));
}

export function findAction(meta, name) {
    return moduleActions(meta).find((a) => a.name === name) ?? null;
}

// O que o module diz sobre uma entrada. Um module que nao declara nada
// nao aceita nada: um widget so responde ao que ele proprio disse que
// aceita, para o usuario nunca configurar um clique que vai ser engolido
// pela face.
export function declaredInput(meta, kind) {
    const inputs = meta && meta.inputs && typeof meta.inputs === "object" ? meta.inputs : {};
    const decl = inputs[kind];
    if (!decl) return null;
    return {
        reserved: decl.reserved === true,
        why: typeof decl.why === "string" ? decl.why : "",
        action: typeof decl.action === "string" ? decl.action : "",
    };
}

// As entradas que o usuario pode configurar: declaradas e nao
// reservadas. A Settings mostra as reservadas travadas, com o motivo
// (3b.3) — travada sem motivo parece defeito.
export function configurableInputs(meta) {
    return INPUT_KINDS.filter((kind) => {
        const decl = declaredInput(meta, kind);
        return decl !== null && !decl.reserved;
    });
}

export function reservedInputs(meta) {
    return INPUT_KINDS.filter((kind) => (declaredInput(meta, kind)?.reserved) === true);
}

// O que o usuario escolheu para esta entrada, neste widget.
// `{ action: "<nome>" }` ou `{ command: "<linha>" }`, nunca os dois.
export function validateInputChoice(choice, meta, kind) {
    const where = inputTitle(kind);
    if (choice === null || choice === undefined) return null;
    if (typeof choice !== "object" || Array.isArray(choice))
        return `${where}: must be {"action": "..."} or {"command": "..."}`;
    const hasAction = typeof choice.action === "string" && choice.action !== "";
    const hasCommand = typeof choice.command === "string" && choice.command !== "";
    if (hasAction && hasCommand)
        return `${where}: pick an action or a command, not both`;
    if (!hasAction && !hasCommand)
        return `${where}: needs an "action" or a "command"`;
    if (hasAction && !findAction(meta, choice.action))
        return `${where}: this module has no action called "${choice.action}"`;
    if (hasCommand) {
        const split = splitCommand(choice.command);
        if (split.unterminated) return `${where}: unbalanced quote in the command`;
        if (split.args.length === 0) return `${where}: the command is empty`;
    }
    return null;
}

export function validateWidgetInputs(widget, meta) {
    const chosen = widget && widget.inputs && typeof widget.inputs === "object" ? widget.inputs : {};
    const problems = [];
    for (const kind of Object.keys(chosen)) {
        if (!INPUT_KINDS.includes(kind)) {
            problems.push(`"${kind}" is not an input (${INPUT_KINDS.join(", ")})`);
            continue;
        }
        const decl = declaredInput(meta, kind);
        if (decl === null) {
            problems.push(`${inputTitle(kind)}: this module does not take it`);
            continue;
        }
        // Configurar o que o module reservou e erro, e nao preferencia
        // ignorada: o usuario tem de saber que aquilo nunca vai disparar.
        if (decl.reserved) {
            problems.push(`${inputTitle(kind)}: the module keeps this one for itself`
                + (decl.why ? ` (${decl.why})` : ""));
            continue;
        }
        const problem = validateInputChoice(chosen[kind], meta, kind);
        if (problem) problems.push(problem);
    }
    return problems;
}

// A resposta que a shell usa na hora do clique, e que a Settings usa
// para desenhar a linha. Uma funcao so para as duas, porque duas
// divergem — e divergir aqui quer dizer a tela mostrar uma acao e o
// clique fazer outra.
export function resolveInput(meta, widget, kind) {
    const decl = declaredInput(meta, kind);
    const none = { kind: kind, available: false, locked: false, source: "none", command: null, problem: null };

    if (decl === null) return none;
    if (decl.reserved) {
        return { kind: kind, available: true, locked: true, source: "reserved",
                 command: null, why: decl.why, problem: null };
    }

    const chosen = (widget && widget.inputs && typeof widget.inputs === "object")
        ? widget.inputs[kind] : undefined;

    if (chosen !== undefined && chosen !== null) {
        const problem = validateInputChoice(chosen, meta, kind);
        // Uma escolha quebrada NAO cai para o padrao do module: o widget
        // faria silenciosamente outra coisa que nao a que esta escrita na
        // config, e ninguem acharia o erro.
        if (problem) return { kind: kind, available: true, locked: false,
                              source: "broken", command: null, problem: problem };
        if (typeof chosen.action === "string" && chosen.action !== "") {
            const action = findAction(meta, chosen.action);
            return { kind: kind, available: true, locked: false, source: "user-action",
                     action: action.name, title: action.title ?? action.name,
                     command: action.command.slice(), problem: null };
        }
        return { kind: kind, available: true, locked: false, source: "user-command",
                 command: splitCommand(chosen.command).args, problem: null };
    }

    if (decl.action !== "") {
        const action = findAction(meta, decl.action);
        if (!action) {
            // O meta do module esta errado, e isso e problema do plugin,
            // nao do usuario — que nao configurou nada.
            return { kind: kind, available: true, locked: false, source: "broken", command: null,
                     problem: `the module's default action "${decl.action}" is not in its action list` };
        }
        return { kind: kind, available: true, locked: false, source: "module-default",
                 action: action.name, title: action.title ?? action.name,
                 command: action.command.slice(), problem: null };
    }

    // Declarada, livre e sem padrao: o widget aceita a entrada e nao faz
    // nada ate alguem configurar. E o caso comum do hover (3b.5).
    return { kind: kind, available: true, locked: false, source: "unset", command: null, problem: null };
}

// Os marcadores de contexto, e por que eles existem (0.534).
//
// Uma acao e um comando FIXO, mas as uteis precisam saber onde estao:
// "chame a page launcher NESTA island" nao cabe no meta.json, porque o
// module nao sabe em que island foi posto. E escrever o nome da island
// no comando amarraria o widget aquela island — a 1b.0 diz que uma page
// e reutilizavel justamente por nao saber de island, e vesti-la em
// outra quebraria o clique em silencio.
//
// A alternativa era a CLI ganhar um alvo implicito. Daria no mesmo com
// mais pecas: a CLI e outro processo e nao sabe onde o widget esta,
// entao a shell teria de injetar o contexto de qualquer forma. Com
// marcador, o contexto fica VISIVEL no campo que o usuario edita.
export const PLACEHOLDERS = ["island", "page"];

export function placeholdersIn(args) {
    const found = [];
    for (const arg of args ?? []) {
        for (const match of String(arg).matchAll(/\{([a-z]+)\}/g)) {
            if (!found.includes(match[1])) found.push(match[1]);
        }
    }
    return found;
}

// Troca os marcadores pelo contexto. Devolve tambem o que NAO deu para
// trocar, porque disparar com um marcador por resolver mandaria a
// string crua "{island}" para a CLI como se fosse um nome — e ela
// recusaria com uma mensagem sobre uma island que nao existe, que e a
// pista errada.
export function expandCommand(args, context) {
    const ctx = context ?? {};
    const missing = [];
    const out = (args ?? []).map((arg) => String(arg).replace(/\{([a-z]+)\}/g, (whole, name) => {
        if (!PLACEHOLDERS.includes(name)) { if (!missing.includes(name)) missing.push(name); return whole; }
        const value = ctx[name];
        if (typeof value !== "string" || value === "") {
            if (!missing.includes(name)) missing.push(name);
            return whole;
        }
        return value;
    }));
    return { args: out, missing: missing };
}

// Se esta entrada FARIA alguma coisa. A casca do widget so se liga
// quando isto e verdade — uma casca ligada a toa engole o clique que a
// face poderia querer, e o widget fica morto sem ninguem ter mexido em
// nada.
//
// Uma escolha quebrada conta como "faria": o clique nao executa, mas
// precisa chegar ate o aviso. Desligar a casca aqui esconderia o unico
// lugar onde o erro de config aparece.
export function wouldAct(resolved) {
    if (!resolved || !resolved.available || resolved.locked) return false;
    if (resolved.problem) return true;
    return Array.isArray(resolved.command) && resolved.command.length > 0;
}

// Qual entrada um botao do mouse representa. Esta aqui, e nao dentro do
// handler da Page, porque um `QQuickMouseEvent` nao se constroi em QML:
// um teste nao consegue emitir um clicked com botao, e esta e a unica
// forma de provar o mapeamento sem fingir um evento.
export function kindOfButton(button, rightButton) {
    return button === rightButton ? "rightClick" : "click";
}

// O comando pronto para rodar, ja com o contexto dentro. Separado de
// `resolveInput` porque a Settings mostra o comando COMO ESCRITO, com os
// marcadores a vista, e so a Page precisa da versao expandida.
export function commandToRun(resolved, context) {
    if (!resolved || !Array.isArray(resolved.command) || resolved.command.length === 0)
        return { args: null, problem: null };
    const expanded = expandCommand(resolved.command, context);
    if (expanded.missing.length > 0) {
        const names = expanded.missing.map((n) => "{" + n + "}").join(", ");
        const known = PLACEHOLDERS.map((n) => "{" + n + "}").join(", ");
        return { args: null, problem: expanded.missing.some((n) => !PLACEHOLDERS.includes(n))
            ? `there is no such placeholder as ${names} (there is ${known})`
            : `${names} has nothing to stand for here` };
    }
    return { args: expanded.args, problem: null };
}

export function resolveAll(meta, widget) {
    return INPUT_KINDS.map((kind) => resolveInput(meta, widget, kind))
        .filter((entry) => entry.available);
}
