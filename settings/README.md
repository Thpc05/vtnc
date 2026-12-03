# settings

A Settings: uma janela comum do Hyprland, não uma superfície de layer-shell
(decisão 1d.6) — segue as regras de posicionamento de qualquer app e pode
ser morta por super+q. Verificável: aparece em `hyprctl clients`, nunca em
`hyprctl layers`.

- `Settings.qml` — a casca: a janela (`Window`, não `PanelWindow`) e a
  barra lateral, sem busca (decisão 8.4), com as dez páginas da decisão
  8.1. Só "Islands" está construída na 0.503; as outras nove mostram que
  ainda não existem.
- O conteúdo de cada página é uma `Page` real (`../page/`), montada com
  widgets reais (decisão 8.3) — a settings não inventa um segundo
  mecanismo de layout. "Islands" usa `modules/island-editor`; as outras
  nove usam `modules/not-built`.
- Edição é sempre ao vivo, sem botão de salvar (decisão 6.3 — salvar só
  existe em Presets, fora de escopo aqui).

**A afirmação que esta pasta prova**: a Settings não escreve configuração
por conta própria. Toda mudança passa por `core/CliRunner.qml`, que chama o
binário `cli/vtnc` de verdade — nunca `core/Config.qml` diretamente. É por
isso que `modules/island-editor` lê de `Config` (para refletir o estado ao
vivo) mas só escreve via `CliRunner.run(...)`.

A unidade de célula daqui (`Settings.cellPx`) é só um tamanho de painel
conveniente dentro de uma janela comum — não tem relação com a grade da
tela (`core/grid.mjs`), que é por monitor e não se aplica a uma janela.

## A altura de uma página, e a exceção dela (0.527)

A regra continua: a página calcula a própria altura **a partir da
config**, antes de montar coisa nenhuma. Não há medir-e-crescer.

A única coisa que não cabe nessa regra é a linha de renomear do painel
de island, que o usuário abre e fecha. Até a 0.527 a página reservava o
pior caso para todo painel — 16 linhas, 4 vazias em cada um enquanto
ninguém renomeia. Agora o painel fechado pede **12** e só o que está
renomeando pede **16**, lendo `core/EditorState.qml`. Como só um abre por
vez, a página cresce 4 linhas no máximo, nunca 4 por island.

Se outra tela precisar do mesmo, o caminho já está aberto: o estado vai
para o `EditorState`, nunca para a config e nunca para dentro do widget.

**Um efeito colateral que o render mostrou e que ainda não foi tratado:**
como as colunas são empacotadas pela altura (cada bloco vai para a coluna
mais curta), mudar a altura de um painel pode fazer **outro painel mudar
de coluna**. Visto em `tests/visual/islands-page-renaming.png`: abrir o
renomear da "barra" manda a "guardada" para a coluna da direita. Não
quebra nada e nada fica cortado, mas é um salto visível. Tratar isso
significa fixar a colocação pelas alturas fechadas e empurrar só o que
vem abaixo do painel aberto na mesma coluna — decisão do Theo, não
emendada aqui.
