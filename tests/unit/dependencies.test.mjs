import test from "node:test";
import assert from "node:assert/strict";
import {
    DEPENDENCY_KINDS, validateDependency, dependencyProblems,
    collectDependencies, summarise, installHint,
} from "../../core/dependencies.mjs";

const dep = (over) => Object.assign({
    need: "command", name: "matugen", what: "Builds a scheme from an image.",
    breaks: "Generating a theme from an image fails.",
}, over);

test("só existem dois tipos, e pacote NÃO é um deles", () => {
    // Verificar um pacote exigiria saber a distro e o gerenciador dela,
    // e erraria em metade das máquinas. O nome do pacote é dica de
    // instalação, que é texto, e texto não mente sobre o que está
    // instalado.
    assert.deepEqual(DEPENDENCY_KINDS, ["command", "font"]);
    assert.match(validateDependency(dep({ need: "package" }), 0), /must be one of command, font/);
});

test("uma dependência precisa dizer o que QUEBRA sem ela", () => {
    // É o campo que substitui severidade. Sem ele a tela só poderia
    // dizer "falta", que não ajuda ninguém a decidir se se importa.
    assert.equal(validateDependency(dep(), 0), null);
    assert.match(validateDependency(dep({ breaks: undefined }), 0), /what stops working/);
    assert.match(validateDependency(dep({ breaks: "" }), 0), /what stops working/);
    assert.match(validateDependency(dep({ what: undefined }), 0), /what it is/);
    assert.match(validateDependency(dep({ name: "" }), 0), /needs a "name"/);
});

test("o erro nomeia a dependência, para um manifesto com várias ser corrigível", () => {
    const problems = dependencyProblems({ dependencies: [dep(), dep({ name: "git", breaks: "" })] });
    assert.equal(problems.length, 1);
    assert.match(problems[0], /dependency 2 \("git"\)/);
});

test("um manifesto sem dependências nenhuma é válido, e não é caso especial", () => {
    assert.deepEqual(dependencyProblems({}), []);
    assert.deepEqual(dependencyProblems({ dependencies: [] }), []);
    assert.deepEqual(dependencyProblems({ dependencies: "git" }), ['"dependencies" must be an array']);
});

test("dois plugins pedindo o mesmo item viram UM, com os dois motivos", () => {
    const plugins = [
        { id: "a", enabled: true, dependencies: [dep({ breaks: "A para." })] },
        { id: "b", enabled: true, dependencies: [dep({ breaks: "B para." })] },
    ];
    const got = collectDependencies(plugins);
    assert.equal(got.length, 1, "um item só");
    // Os dois motivos, porque desinstalar um dos plugins muda o que se
    // perde, e o usuário precisa saber de onde vem a exigência.
    assert.deepEqual(got[0].breaks, ["A para.", "B para."]);
    assert.deepEqual(got[0].wantedBy, ["a", "b"]);
});

test("um plugin DESLIGADO não pede nada", () => {
    const plugins = [
        { id: "a", enabled: false, dependencies: [dep()] },
        { id: "b", enabled: true, dependencies: [dep({ name: "git", breaks: "O banco para." })] },
    ];
    assert.deepEqual(collectDependencies(plugins).map((e) => e.name), ["git"]);
});

test("uma dependência mal declarada é ignorada na lista, e não derruba as boas", () => {
    const plugins = [{ id: "a", enabled: true, dependencies: [dep({ breaks: "" }), dep({ name: "git" })] }];
    assert.deepEqual(collectDependencies(plugins).map((e) => e.name), ["git"]);
});

test("o resumo distingue 'nada é pedido' de 'nada falta'", () => {
    assert.match(summarise([]), /Nothing is required/);
    assert.match(summarise([{ found: true }, { found: true }]), /All 2 .* are installed/);
    const partial = summarise([{ found: true }, { found: false }]);
    assert.match(partial, /1 of 2 missing/);
    // A frase tem de dizer que nada está bloqueado, porque é a coisa que
    // o usuário mais provavelmente vai concluir errado.
    assert.match(partial, /reminder, not a gate/);
});

test("'não deu para conferir' não conta como faltando", () => {
    // found === null é o caso do fc-list ausente: acusar falta que pode
    // não existir é pior do que admitir que não se sabe.
    assert.match(summarise([{ found: true }, { found: null }]), /All 2/);
});

test("a dica de instalação cai na genérica, e some quando não há nenhuma", () => {
    const entry = { install: { arch: "pacman -S git", any: "install git" } };
    assert.equal(installHint(entry, "arch"), "pacman -S git");
    assert.equal(installHint(entry, "nixos"), "install git");
    assert.equal(installHint({ install: {} }, "arch"), "", "caixa de comando vazia é pior que nenhuma");
    assert.equal(installHint({}, "arch"), "");
});
