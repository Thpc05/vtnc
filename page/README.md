# page

O grupo reutilizável de widgets, com grid próprio. É dona das instâncias de
widget — mexer numa page muda todas as islands que a usam (decisão 6.1).

`Page.qml` instancia um widget por entrada em `pageConfig.widgets` e
posiciona em células (convertidas para px pelo `cellPx` da tela que a
island está em).

**Ela não conhece module nenhum pelo nome.** Até a 0.511 havia aqui um
`switch` com todos os modules que a shell trazia, e era exatamente por isso
que nada de fora da pasta da shell podia desenhar. Hoje ela pergunta ao
`core/PluginRegistry` onde está o QML do module e carrega de lá — há um
teste de camada 1 que reprova este arquivo se ele voltar a nomear um module
que existe.

Desde a 0.513 ela é também **dona do ciclo de vida dos services** do
widget: lê o `services` do meta do module, chama `acquire` ao montar e
`release` ao desmontar, e injeta as instâncias no module por propriedade.
Quem contava antes era o próprio widget, o que só funcionava para os
modules do vtnc — ver `services/README.md` para o porquê.

Os ciclos de vida (`idle`/`called`/`popup`/`lock`) vivem na `Island`, que
decide qual `pageConfig` passar para cá — a `Page` em si não sabe em qual
ciclo está, não desenha chrome nenhum e não reage a Esc. Isso tudo é
`island/Island.qml` olhando para `pageConfig.lifecycle` (0.506) — ver
`island/README.md` para a conta inteira. A Settings (`../settings/`) usa
essa mesma `Page`, sem câmbio nenhum nela, com um `cellPx` próprio e um
`pageConfig` montado na hora a partir do `core/Config.qml` em vez de vir de
uma island — prova que o mecanismo não é exclusivo de islands de verdade
(decisão 8.3).

Uma page declara, além de `grid`/`widgets`:

- `lifecycle` (`"called"` por padrão, ou `"popup"`/`"lock"`) — decisões
  1e.0/1e.1.
- `needsKeyboard` (bool, padrão `false`) — decisão 1e.5: só quem declara
  rouba o teclado enquanto estiver chamada.
- `popupTimeout` (ms, padrão 5000) — só lido quando `lifecycle` é `"popup"`.

Nenhum dos três tem verbo de CLI nem controle na Settings ainda — como
`pages.<nome>.widgets`, são editados direto no `config.json` por enquanto
(nenhuma página da Settings edita pages, decisão de escopo da 0.503, e isso
não muda aqui).

## A casca do widget (0.533)

Até aqui um widget clicado não fazia nada. Agora cada widget é montado
dentro de uma **casca**: um `Item` com um `MouseArea`, um `WheelHandler`
e um `HoverHandler`, e a face num `Loader` irmão.

**Quem ouve o toque é a Page, não a face.** Uma face importa só QtQuick
(3.5b) e não alcança o `CliRunner` — e uma face de terceiro que
alcançasse estaria rodando comando da CLI por conta própria. A face
continua sendo só desenho.

A casca fica **atrás** da face (`z: -1`), então um botão dentro dela
continua recebendo o clique dele e a ação do widget pega o que sobrar. O
contrário faria toda face interativa parar de funcionar no dia em que
alguém configurasse um clique.

E ela só se **liga** quando a entrada faria alguma coisa
(`wouldAct`). Ligada à toa, engole o clique que a face poderia querer e
o widget fica morto sem ninguém ter mexido em nada — foi o que o
primeiro click-path deste passo pegou. A exceção é uma escolha
**quebrada**, que mantém a casca ligada: o clique não executa, mas
precisa chegar até o aviso, que é o único lugar onde o erro de config
aparece.

O que cada entrada faz vem de [`core/widget-inputs.mjs`](../core/widget-inputs.mjs);
o formato está em [`modules/README-inputs.md`](../modules/README-inputs.md).

### Uma coisa que o teste não consegue provar

Um `QQuickMouseEvent` não se constrói em QML, então um click-path não
emite um clique **com botão**. Por isso o mapeamento botão → entrada
mora em `kindOfButton`, na camada pura, onde há como prová-lo; a casca
trata um clique sem botão como esquerdo.
