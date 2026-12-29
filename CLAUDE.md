# vtnc

Shell para Hyprland feita com Quickshell. Tudo que o usuário vê (settings, avisos,
CLI, README) e os comentários do código são em inglês. Este arquivo e a conversa com o
usuário são em português.

## Prioridades, em ordem
1. Usabilidade  2. Modularidade  3. Confiabilidade  4. Estilização

## Pastas
- `bin/vtnc`: a CLI, no formato `vtnc <verbo> <nome>`.
- `shell/shell.qml`: entrada do Quickshell.
- `shell/core/`: regras de island, group, morph e `manager`. Não conhece widgets.
- `shell/widgets/<nome>/`: um widget por pasta. Não controla a island.
- `shell/settings/`: a janela de settings. Monta as opções a partir dos
  `options.json` de `core/` e de cada widget, sem conhecer nenhum pelo nome.
- `config/`: desenho inicial das islands e os keybinds do próprio vtnc, com o nível de cada um.
- `hypr/`: modelos copiados para `~/.config/hypr/vtnc/`. O `keybinds.lua` é a saída do
  gerador de `shell/settings/Keybinds.js` para `config/keybinds.json`: mude os dois juntos.

## Regras
- Consulte a documentação da versão instalada do Quickshell e do Hyprland. Não
  programe de memória.
- O repositório é público: nada de dados pessoais, caminhos de usuário ou segredos.
- A configuração do usuário fica em `~/.config/vtnc/`, nunca aqui.
- Nunca altere nem apague `~/.config/hypr/vtnc/custom/`.
- Só o `manager` troca o group de uma island. O morph só anima tamanho.
- Não instale nada nem altere o desktop em uso sem aprovação do usuário.
