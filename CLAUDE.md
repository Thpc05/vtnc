# vtnc

Shell para Hyprland feita com Quickshell. Tudo que o usuário vê (settings, avisos,
CLI, README) e os comentários do código são em inglês. Este arquivo e a conversa com o
usuário são em português.

## Prioridades, em ordem
1. Usabilidade  2. Modularidade  3. Confiabilidade  4. Estilização

## Pastas
- `bin/vtnc`: a CLI, no formato `vtnc <verbo> <nome>`. Também troca a base (`set base`), que pode
  ser a nossa ou uma de fora, em `~/.config/vtnc/bases/<nome>/`, com o nome da escolhida em
  `~/.config/vtnc/base`. `open`, `close`, `toggle` e `stop` valem para a que está aberta. A de fora é
  testada ao abrir; a troca, e o `start` com uma de fora, rodam em um processo à parte, para não
  morrerem com a base que fecha, com Ctrl+C ou com o terminal fechado. Entre fechar uma base e ter
  outra aberta, nada (nem uma mensagem que não se consegue escrever) pode encerrar o comando. O nome
  do scope vem sempre da pasta `shell/vtnc`, seja qual for a base.
- `VERSION`: o número da versão, que o `vtnc version` mostra. Só muda no fechamento de uma versão.
- `shell/vtnc/`: a base (islands, groups e widgets), um programa do Quickshell.
  `shell.qml` é a entrada; `preview.qml` desenha um widget.
- `shell/vtnc/core/`: regras de island, group, morph e `manager`. Não conhece widgets.
- `shell/vtnc/widgets/<nome>/`: um widget por pasta, com `Widget.qml`. Não controla a island.
  Os do usuário ficam em `~/.config/vtnc/widgets/`; um com o nome de um nosso é ignorado.
- `shell/settings/`: a janela de settings, outro programa do Quickshell, com `shell.qml` e
  `preview.qml` próprios. O `OpenBase.qml` pergunta ao `vtnc get base` se a base aberta é outra,
  para avisar. Monta as opções a partir dos `options.json` de `core/` e de cada
  widget, sem conhecer nenhum pelo nome. Lê o `vtnc.json`, mas não o escreve: o `Editor.qml`
  mostra cada mudança na hora e a manda, uma por vez, ao `vtnc set` ou `reset`. Os keybinds
  também vão por comandos (`KeybindStore.qml`: `add`, `set`, `reset` e `remove`), e a página só
  muda quando o arquivo muda; um atalho novo fica só na janela até ter tecla e ação. O
  `Command.qml` roda os comandos das duas partes.
- `shell/api/`: a API, outro programa do Quickshell, sem janela, que faz o `vtnc get`, `set`,
  `reset`, `add` e `remove` com as mesmas regras dos settings (os de atalho e os de
  `ready-keybinds`, em `KeybindCommands.qml`). O Hyprland é com a CLI, que sabe em qual sessão está: ela lê o que
  está em uso e pede para reler. Uma mudança de atalho é enviada uma só vez, para um pedido
  repetido não criar nem excluir duas vezes. Só a CLI fala com ela: abre quando precisa, recupera
  e, com o código alterado, abre de novo. O `start` a mantém aberta, o `stop` a fecha e, sem
  isso, ela fecha após 1 minuto sem uso.
- `shell/common/`: o que a base, os settings e a API usam. `Schema`, `Store` e `Values` (as
  regras das opções e do `vtnc.json`; o `Store` grava só para a API), `Keybinds.js` e
  `KeybindFile.qml` (as regras e os arquivos dos atalhos, para a janela e a API; só a API grava),
  `Theme.js` (cores, fontes, cantos e espaços), onde fica o arquivo de um widget, o fim da prévia (salvar a imagem) e o `open-app`,
  que põe um programa em um scope próprio do systemd: a CLI abre a base por ele, e o launcher os
  aplicativos, para o `vtnc stop` não os fechar. Cada
  programa o alcança pelo link `common`: o Quickshell não importa de fora da pasta do programa.
- `README.md`: curto, para quem chega: apresenta, instala, atualiza e desfaz.
- `docs/`: `commands.md`, com tudo que a CLI faz; guia e exemplo para quem cria widgets; e o
  `bases.md` para quem cria uma base. Mude junto quando mudar um comando, o que o group oferece
  a um widget ou o que o vtnc espera de uma base.
- `config/`: desenho inicial das islands, os keybinds do próprio vtnc, com o nível de cada um, e
  os conjuntos prontos (`ready-keybinds.json`; o `needs` de um conjunto fica em uma linha só, que
  a CLI lê).
- As ações do Hyprland que um atalho aceita estão só na tabela `DISPATCHES` de
  `shell/common/Keybinds.js`; a CLI, a janela e o gerador usam ela. Confira uma nova na versão
  instalada e valide o `keybinds.lua` com `Hyprland --verify-config`.
- `hypr/`: modelos copiados para `~/.config/hypr/vtnc/`. O `keybinds.lua` é a saída do
  gerador de `shell/common/Keybinds.js` para `config/keybinds.json`: mude os dois juntos.

## Nomes das peças
O nome é a árvore de dependência: `vtnc.launcher.algo` precisa do `vtnc.launcher`, que precisa
da base `vtnc`. A regra está em `shell/common/WidgetFiles.qml`.

## Regras
- Consulte a documentação da versão instalada do Quickshell e do Hyprland. Não
  programe de memória.
- O repositório é público: nada de dados pessoais, caminhos de usuário ou segredos.
- A configuração do usuário fica em `~/.config/vtnc/`, nunca aqui.
- Nunca altere nem apague `~/.config/hypr/vtnc/custom/`.
- Para conferir uma mudança visual sem abrir nada na tela: `vtnc preview <nome>`.
- Só o `manager` troca o group de uma island. O morph só anima tamanho.
- Não instale nada nem altere o desktop em uso sem aprovação do usuário.
