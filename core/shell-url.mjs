// Como carregar um QML que o catalogo achou (0.513).
//
// Esta funcao de uma linha e a fronteira do plugin inteira, escrita em
// codigo. O que ela resolve foi MEDIDO na 0.512 e esta na decisao 4.14: um
// QML carregado por URL absoluta (`file://...`) cai num contexto de tipos
// PROPRIO, e todo `pragma Singleton` que ele importar vira uma SEGUNDA
// instancia. O Quickshell serve a arvore da shell sob um esquema de URL
// dele (`qs:@/qs/...`), entao o mesmo arquivo alcancado por `file://` e
// outra URL e, portanto, outro registro de tipo.
//
// Consequencia pratica: o que esta DENTRO da arvore da shell tem de ser
// carregado por caminho relativo, senao a shell ganha uma copia paralela
// de si mesma - um segundo ServiceRegistry, com a propria contagem, que a
// CLI nao enxerga. O que esta FORA da arvore nao tem caminho relativo que
// ajude, e carrega absoluto mesmo, aceitando a copia (ver
// modules/README.md: o canal que atravessa de verdade e o das
// propriedades injetadas).
//
// `upPrefix` e quantos niveis o chamador esta abaixo da raiz da shell -
// "../" para quem mora em page/ ou services/. Fica no chamador porque e
// ele que sabe onde mora; passar errado nao da erro de sintaxe nenhum,
// so um componente que nao carrega, entao os dois chamadores de hoje tem
// teste de camada 1 sobre esta funcao.
export function loadableUrl(componentUrl, shellDir, upPrefix) {
    if (typeof componentUrl !== "string" || componentUrl.length === 0) return "";
    const prefix = "file://" + shellDir + "/";
    return componentUrl.startsWith(prefix) ? upPrefix + componentUrl.slice(prefix.length) : componentUrl;
}
