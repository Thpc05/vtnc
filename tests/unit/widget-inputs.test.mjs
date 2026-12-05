import test from "node:test";
import assert from "node:assert/strict";
import {
    INPUT_KINDS, splitCommand, moduleActions, declaredInput, configurableInputs,
    reservedInputs, validateInputChoice, validateWidgetInputs, resolveInput, resolveAll,
    wouldAct, kindOfButton, PLACEHOLDERS, placeholdersIn, expandCommand, commandToRun,
} from "../../core/widget-inputs.mjs";

const meta = {
    inputs: {
        click: { action: "mute" },
        rightClick: {},
        scroll: { reserved: true, why: "the volume lives on the scroll" },
    },
    actions: [
        { name: "mute", title: "Mute", command: ["service", "vtnc.audio", "call", "mute"] },
        { name: "next", command: ["service", "vtnc.player", "call", "next"] },
    ],
};

test("as quatro entradas, e nada além delas", () => {
    assert.deepEqual(INPUT_KINDS, ["click", "rightClick", "scroll", "hover"]);
    assert.deepEqual(validateWidgetInputs({ inputs: { middleClick: {} } }, meta),
                     ['"middleClick" is not an input (click, rightClick, scroll, hover)']);
});

test("um module só responde ao que declarou", () => {
    // Sem isto o usuário configuraria um clique que a face engole, e não
    // haveria como descobrir por quê.
    assert.equal(resolveInput(meta, {}, "hover").available, false);
    assert.deepEqual(validateWidgetInputs({ inputs: { hover: { command: "island bar end" } } }, meta),
                     ["Hover: this module does not take it"]);
    assert.deepEqual(configurableInputs(meta), ["click", "rightClick"]);
    assert.deepEqual(reservedInputs(meta), ["scroll"]);
});

test("uma entrada reservada vem travada e COM o motivo", () => {
    // Travada sem motivo parece defeito.
    const got = resolveInput(meta, {}, "scroll");
    assert.equal(got.locked, true);
    assert.equal(got.source, "reserved");
    assert.equal(got.why, "the volume lives on the scroll");
    assert.equal(got.command, null, "a Page não pode disparar o que o module guardou para si");
});

test("configurar o que o module reservou é ERRO, e não preferência ignorada", () => {
    const problems = validateWidgetInputs({ inputs: { scroll: { command: "island bar end" } } }, meta);
    assert.equal(problems.length, 1);
    assert.match(problems[0], /keeps this one for itself/);
    assert.match(problems[0], /the volume lives on the scroll/);
});

test("sem configuração, vale a ação padrão do module", () => {
    const got = resolveInput(meta, {}, "click");
    assert.equal(got.source, "module-default");
    assert.deepEqual(got.command, ["service", "vtnc.audio", "call", "mute"]);
});

test("declarada, livre e sem padrão: aceita e não faz nada", () => {
    // É o caso comum do hover (3b.5), aqui no rightClick.
    const got = resolveInput(meta, {}, "rightClick");
    assert.equal(got.available, true);
    assert.equal(got.source, "unset");
    assert.equal(got.command, null);
});

test("o usuário sobrescreve com uma ação do module, ou com um comando livre", () => {
    const byAction = resolveInput(meta, { inputs: { click: { action: "next" } } }, "click");
    assert.equal(byAction.source, "user-action");
    assert.deepEqual(byAction.command, ["service", "vtnc.player", "call", "next"]);
    // Sem título declarado, o nome serve de título — a tela nunca fica vazia.
    assert.equal(byAction.title, "next");

    const byCommand = resolveInput(meta, { inputs: { click: { command: "page launcher call bar" } } }, "click");
    assert.equal(byCommand.source, "user-command");
    assert.deepEqual(byCommand.command, ["page", "launcher", "call", "bar"]);
});

test("uma escolha quebrada NÃO cai para o padrão do module", () => {
    // Cair faria o widget fazer silenciosamente outra coisa que não a
    // que está escrita na config, e ninguém acharia o erro.
    const got = resolveInput(meta, { inputs: { click: { action: "nao-existe" } } }, "click");
    assert.equal(got.source, "broken");
    assert.equal(got.command, null);
    assert.match(got.problem, /no action called "nao-existe"/);
});

test("ação e comando juntos é erro, e nenhum dos dois é erro", () => {
    assert.match(validateInputChoice({ action: "mute", command: "x" }, meta, "click"), /not both/);
    assert.match(validateInputChoice({}, meta, "click"), /needs an "action" or a "command"/);
});

test("um meta errado é problema DO PLUGIN, e o usuário não configurou nada", () => {
    const broken = { inputs: { click: { action: "fantasma" } }, actions: [] };
    const got = resolveInput(broken, {}, "click");
    assert.equal(got.source, "broken");
    assert.match(got.problem, /the module's default action "fantasma" is not in its action list/);
});

test("o comando é quebrado em argumentos, com aspas agrupando", () => {
    assert.deepEqual(splitCommand("page launcher call bar").args, ["page", "launcher", "call", "bar"]);
    assert.deepEqual(splitCommand('page "my page" call bar').args, ["page", "my page", "call", "bar"]);
    assert.deepEqual(splitCommand("  espaços   demais  ").args, ["espaços", "demais"]);
    assert.deepEqual(splitCommand("").args, []);
    // Uma string vazia entre aspas é um argumento de verdade.
    assert.deepEqual(splitCommand('island bar set page ""').args, ["island", "bar", "set", "page", ""]);
});

test("não é um shell, e isso é a garantia de segurança do bloco", () => {
    // Nada aqui é interpretado: o comando vai como argv para a CLI, que
    // só conhece os verbos dela. Não há sh -c para $(...) ou ; alcançar.
    assert.deepEqual(splitCommand("island bar end; rm -rf /").args,
                     ["island", "bar", "end;", "rm", "-rf", "/"]);
    assert.deepEqual(splitCommand("island $(whoami) end").args,
                     ["island", "$(whoami)", "end"]);
});

test("aspas abertas reclamam em vez de perder o último argumento calada", () => {
    assert.equal(splitCommand('page "my page call bar').unterminated, true);
    assert.match(validateInputChoice({ command: 'page "my page' }, meta, "click"), /unbalanced quote/);
    // Só espaços é um comando escrito, e vazio — e a queixa diz isso,
    // em vez de fingir que o campo não foi preenchido.
    assert.match(validateInputChoice({ command: "   " }, meta, "click"), /the command is empty/);
});

test("ações mal declaradas somem da lista, e não derrubam as boas", () => {
    const messy = { actions: [{ name: "ok", command: ["x"] }, { name: "sem comando" }, null] };
    assert.deepEqual(moduleActions(messy).map((a) => a.name), ["ok"]);
});

test("resolveAll devolve só o que o module aceita, na ordem das entradas", () => {
    assert.deepEqual(resolveAll(meta, {}).map((e) => e.kind), ["click", "rightClick", "scroll"]);
    assert.equal(declaredInput(meta, "hover"), null);
});

test("a casca só se liga quando a entrada faria alguma coisa", () => {
    // Ligada à toa ela engole o clique que a face poderia querer, e o
    // widget fica morto sem ninguém ter mexido em nada. Foi o que o
    // primeiro click-path da 0.533 pegou.
    assert.equal(wouldAct(resolveInput(meta, {}, "click")), true, "tem ação padrão");
    assert.equal(wouldAct(resolveInput(meta, {}, "rightClick")), false, "declarada e sem nada");
    assert.equal(wouldAct(resolveInput(meta, {}, "hover")), false, "nem declarada");
    assert.equal(wouldAct(resolveInput(meta, {}, "scroll")), false, "reservada pelo module");
});

test("uma escolha quebrada mantém a casca ligada, para o aviso poder sair", () => {
    // Desligar aqui esconderia o único lugar onde o erro de config
    // aparece: o usuário clicaria num widget mudo, para sempre.
    const broken = resolveInput(meta, { inputs: { click: { action: "fantasma" } } }, "click");
    assert.equal(wouldAct(broken), true);
    assert.equal(broken.command, null);
});

test("qual botão é qual entrada", () => {
    // Provado aqui porque um QQuickMouseEvent não se constrói em QML:
    // o click-path não consegue emitir um clique COM botão, e sem isto
    // o mapeamento ficaria sem nenhuma prova.
    assert.equal(kindOfButton(2, 2), "rightClick");
    assert.equal(kindOfButton(1, 2), "click");
    // Sem botão (o caso do sinal emitido por um teste) é o esquerdo.
    assert.equal(kindOfButton(undefined, 2), "click");
});

test("os marcadores de contexto são dois, e só esses", () => {
    assert.deepEqual(PLACEHOLDERS, ["island", "page"]);
    assert.deepEqual(placeholdersIn(["page", "{island}", "call", "{page}"]), ["island", "page"]);
    assert.deepEqual(placeholdersIn(["page", "launcher"]), []);
});

test("o contexto entra no comando na hora do disparo", () => {
    // Sem isto, escrever o nome da island no comando amarraria o widget
    // àquela island — e a 1b.0 diz que uma page é reutilizável
    // justamente por não saber de island.
    const got = commandToRun({ command: ["page", "launcher", "call", "{island}"] },
                             { island: "bar", page: "top" });
    assert.deepEqual(got.args, ["page", "launcher", "call", "bar"]);
    assert.equal(got.problem, null);
});

test("um marcador sem o que substituir NÃO dispara", () => {
    // Mandar a string crua "{island}" para a CLI faria ela reclamar de
    // uma island inexistente, que é a pista errada. É o caso da
    // Settings, onde não há island nenhuma.
    const got = commandToRun({ command: ["page", "launcher", "call", "{island}"] }, { page: "top" });
    assert.equal(got.args, null);
    assert.match(got.problem, /\{island\} has nothing to stand for here/);
});

test("um marcador que não existe diz quais existem", () => {
    const got = commandToRun({ command: ["x", "{monitor}"] }, { island: "bar", page: "top" });
    assert.equal(got.args, null);
    assert.match(got.problem, /no such placeholder as \{monitor\}/);
    assert.match(got.problem, /there is \{island\}, \{page\}/);
});

test("um marcador no meio de um argumento também vale", () => {
    assert.deepEqual(expandCommand(["island", "{island}-copia", "create"], { island: "bar" }).args,
                     ["island", "bar-copia", "create"]);
});

test("um comando sem marcador nenhum passa intocado", () => {
    const got = commandToRun({ command: ["island", "bar", "end"] }, {});
    assert.deepEqual(got.args, ["island", "bar", "end"]);
    assert.equal(got.problem, null);
});

test("resolveInput devolve o comando COMO ESCRITO, com os marcadores à vista", () => {
    // A Settings mostra o que o usuário digitou; só a Page expande. Duas
    // versões do mesmo comando divergiriam, e a tela mostraria uma coisa
    // enquanto o clique faz outra.
    const got = resolveInput({ inputs: { click: {} } },
                             { inputs: { click: { command: "page launcher call {island}" } } }, "click");
    assert.deepEqual(got.command, ["page", "launcher", "call", "{island}"]);
});
