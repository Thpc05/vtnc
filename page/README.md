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
