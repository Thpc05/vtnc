# vtnc

Shell de desktop para [Hyprland](https://hypr.land), feita com
[Quickshell](https://quickshell.org), 100% local.

A ideia é montar o próprio desktop com **islands** e **widgets**:

- **Island**: uma área da tela que muda de tamanho e de conteúdo.
- **Group**: o conjunto de widgets que uma island mostra.
- **Widget**: uma peça visual, como relógio, launcher ou workspaces.

> Em desenvolvimento. Ainda não há versão para uso.

## Instalação no Hyprland

Requer Hyprland com configuração em Lua (testado na 0.57.2) e Quickshell. Os
comandos partem da pasta do repositório.

1. Copie os modelos. O `-n` protege o seu arquivo em `custom/`:

   ```sh
   mkdir -p ~/.config/hypr/vtnc/custom ~/.local/bin
   cp hypr/*.lua ~/.config/hypr/vtnc/
   cp -n hypr/custom/hyprland.lua ~/.config/hypr/vtnc/custom/
   ```

2. Ligue a CLI:

   ```sh
   ln -s "$PWD/bin/vtnc" ~/.local/bin/vtnc
   ```

3. No fim do `~/.config/hypr/hyprland.lua`, acrescente:

   ```lua
   require("vtnc.hyprland")
   ```

A partir daí, tocar em `Super` (a tecla da esquerda) abre e fecha o launcher, no
lugar do que estava nesse atalho. A shell passa a abrir junto com o Hyprland; na
sessão atual, abra com `vtnc start`. Se o terminal não achar o comando, inclua
`~/.local/bin` no `PATH`.

Os atalhos do vtnc se mudam na janela de settings (`vtnc open settings`), em
Keybinds. Ela gera o `~/.config/hypr/vtnc/keybinds.lua`: ao copiar os modelos de
novo, abra a página e use "Aplicar agora" para voltar aos seus. O que você escrever
em `~/.config/hypr/vtnc/custom/` vale acima de tudo.

### Como desfazer

Tire o `require` do `hyprland.lua` e rode `hyprctl reload`: os atalhos
anteriores voltam. Depois, se quiser, feche a shell com `vtnc stop` e apague o
link `~/.local/bin/vtnc` e os arquivos do vtnc em `~/.config/hypr/vtnc/`,
guardando a pasta `custom/`.
