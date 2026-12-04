# core

A base que não conhece ninguém acima dela: nenhum arquivo aqui importa
`island/`, `page/` ou `modules/`.

- `grid.mjs` — matemática pura (célula base × fator do monitor, âncora +
  deslocamento → geometria em pixels). Testada em node (`tests/unit/`).
- `config-shape.mjs` — defaults e lookups sobre o documento de config. Pura,
  sem I/O, também testada em node.
- `Paths.qml` — onde o config/estado do vtnc vivem (`~/.config/vtnc`,
  `~/.local/state/vtnc`), com override por `VTNC_CONFIG_DIR`/`VTNC_STATE_DIR`
  para o ambiente de teste descartável.
- `Config.qml` — lê `config.json` com `FileView`/`watchChanges`, para captar
  um `set` da CLI sem round-trip de IPC.
- `IslandState.qml` — só em memória: a pilha de pages que um `call` empilha
  por cima da idle de cada island (até 5, decisão 1e.2), e qual page cada
  espelho está de fato desenhando (0.506, para o critério 3 — observável
  por `vtnc island <nome> get`'s `mirrors`, sem olhar pixel). Nunca grava em
  disco; é isso que faz `call` ser momentâneo e `set` permanente. A pilha e
  o desempilhar (`end`) são `ConfigShape.pushCall`/`popCall`/`topOfCall`,
  puros e testados em node — este arquivo só guarda o estado reativo por
  cima.
- `CliRunner.qml` — a única porta para o binário `cli/vtnc` de verdade
  (`Quickshell.shellDir` acha onde ele mora). A Settings usa isto para toda
  mudança (decisão 6.3): nunca escreve em `Config` nem no arquivo
  diretamente.
- `HoverCursor.qml` (0.505) — pergunta a posição do mouse a `hyprctl
  cursorpos` de tempos em tempos (só leitura — ver `island/README.md`'s
  seção de autohide para o motivo de não dar para fazer isso com uma
  superfície de verdade).
- `HyprlandSync.qml` (0.507) — fica de olho na seção `hyprland` da config e,
  quando ela muda **e** o consentimento foi dado (decisão 10.3b), dispara
  `vtnc hyprland generate`. É isto que quer dizer "a shell roda `hyprctl
  reload` sozinha" (decisão 7.2): quem dispara é a shell em execução, nunca
  o `vtnc hyprland set`, que só escreve o `config.json` como todo `set`
  (decisão 4b.4). Compara `JSON.stringify` da seção, não a config inteira,
  para não re-gerar quando o que mudou foi uma island; e como a assinatura
  começa vazia, uma shell recém-aberta re-sincroniza por conta própria se o
  consentimento já tinha sido dado antes.
- `plugin-manifest.mjs` (0.512) — o que um `plugin.json` precisa ter, e o
  que um `meta.json` de module, de face e de service precisam ter. Tudo funcao pura: o
  node valida nos testes e na CLI, o QML valida na shell, com o mesmo
  codigo. Aqui tambem mora a faixa de API (`PLUGIN_API_MIN`/`CURRENT`): um
  inteiro cumulativo, e um plugin fora da faixa e recusado **pela faixa**,
  com motivo escrito, em vez de quebrar no meio da carga.
- `plugin-catalog.mjs` (0.512) — o catalogo montado a partir do que a
  varredura achou: quais plugins existem, quais modules e faces cada um
  traz, e a URL do QML de cada coisa. Substituiu o `widget-registry.mjs` e o
  `widget-catalog.mjs` da 0.509/0.508, que importavam cada meta **a mao** —
  ali a lista de quem existe era codigo escrito dentro da shell, e era por
  isso que nada de fora dela podia entrar. Aqui ela e dado, e o proprio vtnc
  entra por ele como qualquer plugin.

  A lista de faces de um module nao mora aqui nem no meta do module: ela e
  **derivada** do `module` que cada face declara (decisao 3.5), que era a
  unica forma de ela nao existir escrita em dois lugares que podem
  discordar. Como a face nomeia o module pelo nome completo, uma face pode
  vestir o module de **outro plugin** — e o que faz "qualquer um escreve
  estilos" ser verdade. Daqui tambem sai a URL de uma face, com queda para
  o `defaultFace` do module quando o nome pedido nao existe: a config e um
  arquivo que o usuario edita a mao, e um nome errado nao pode fazer o
  widget sumir da tela.

  Desde a 0.513 os **services** entram pelo mesmo caminho: o catalogo
  carrega `services`, com id `<plugin>.<service>` e a URL do QML, e a
  `ServiceRegistry` instancia dali. Antes ela resolvia nome de service num
  `switch` escrito dentro da shell — a decisao 0.502i registrava esse
  switch como provisorio e dizia que ele viraria um passo proprio quando um
  service de terceiro precisasse entrar.

  Dois filtros rodam depois de todos os plugins serem lidos, e **nesta
  ordem**: um module que pede service inexistente sai do catalogo, e so
  entao as faces orfas saem. A ordem importa porque uma face cujo module
  caiu por falta de service tem de cair com ele; na primeira versao da
  0.513 ela era a inversa e a face ficava no catalogo, orfa e carregavel.

  `buildCatalog` recebe na 0.514 um segundo argumento com os plugins
  desabilitados. Um desabilitado continua LISTADO, com versao e nivel de
  API, e nao entrega module, face nem service nenhum - e sai sem
  acrescentar nada a `problems`, porque foi o usuario que pediu e um aviso
  por plugin desligado encheria o log a cada carga.

  Nada aqui lanca excecao. Um plugin quebrado vira um problema na lista e
  os outros continuam carregando — a mesma regra da 3.4d que ja valia para
  uma declaracao de opcao invalida.
- `PluginRegistry.qml` (0.512) — a varredura do lado da shell; o lado node
  e `cli/lib/plugins.js`, e os dois chamam o mesmo `buildCatalog`. Medido
  com `qs` antes de escrever: `Qt.labs.folderlistmodel` lista pastas, e um
  `FileView { blockLoading: true }` criado em tempo de execucao le arquivo
  de forma **sincrona** — o catalogo inteiro se monta dentro de uma funcao,
  sem cascata de callbacks. So a listagem de pastas e assincrona, e por
  isso um plugin instalado entra no catalogo um instante depois de a shell
  subir; quem desenha reage a `catalog` mudar.

  Pegadinha medida aqui: com uma pasta que nao existe, o `FolderListModel`
  nao fica vazio — ele continua listando o diretorio corrente, e a shell
  "achou" um plugin para cada pasta do proprio repositorio. Confere-se a
  pasta que ele de fato abriu antes de acreditar no que ele lista.
- `config-shape.mjs` ganhou na 0.514 a **subarvore por plugin**:
  `plugins["<id>"] = { enabled, settings }`, mais `pluginEnabled`,
  `pluginSettings` e `disabledPlugins`. `enabled` fica separado de
  `settings` porque instalado e habilitado sao dois estados distintos
  (4.3) - desabilitar nao pode encostar no que o usuario ja configurou,
  senao religar nao traz nada de volta. Um plugin sem entrada nenhuma
  conta como habilitado: instalar e o ato de querer. O vtnc nunca entra
  em `disabledPlugins`, porque desabilitar o embutido seria desabilitar a
  tela que o reabilitaria.
- `plugin-catalog.mjs` ganhou na 0.515 `RESERVED_NAMESPACES`, `catalog.commands`,
  `commandsOf` e `commandEntry`. A lista de reservados vive AQUI e nao na
  CLI, e a CLI a importa: e o catalogo que recusa um plugin cujo id caia
  num desses nomes, e duas copias divergiriam no dia em que um namespace
  novo entrasse - divergencia que so apareceria quando alguem publicasse
  um plugin com o nome novo. Um teste de unidade confere que a CLI
  continua derivando a dela daqui.
- `shell-url.mjs` (0.513) — uma funcao so, e e a fronteira do plugin
  escrita em codigo: o que esta **dentro** da arvore da shell carrega por
  caminho relativo, o que esta **fora** carrega por URL absoluta. Errar
  nisso nao da erro nenhum — o componente carrega noutro contexto de
  tipos, ve uma copia de cada singleton da shell, e tudo parece funcionar
  do lado dele (decisao 4.14). Usada pela `page/Page.qml` e pela
  `services/ServiceRegistry.qml`, com teste de camada 1 propria.
- `face-schema.mjs` (0.510) — o que uma face pode declarar como opcao, e
  o que a shell aceita como valor. A decisao 3.4d da a forma ao arquivo
  inteiro: a face DESCREVE, a shell DECIDE. Por isso `min`/`max`, a lista
  do `choice`, os papeis de cor e o teto do texto sao impostos aqui, de
  fora, e por isso uma declaracao ruim e DESCARTADA (`partitionSchema`) em
  vez de derrubar a face inteiro — a shell tem de ser modulavel e
  confiavel ao mesmo tempo, e um meta mal escrito de terceiro nao pode
  tirar tudo do ar. `resolveOptions` entrega so o que a face declarou, com
  o default no lugar de qualquer valor que nao sirva mais; `withOption` e
  `storedOptionsFor` guardam por nome de face, que e o que faz a 4.4
  funcionar sem codigo nenhum "lembrando" das opcoes antigas.
- `palette.mjs` (0.510) — papel de cor em cor de verdade, **provisorio**
  (decisao 3.4c) ate o bloco de Appearance existir. Nenhuma face conhece
  estes valores: a cor ja chega resolvida a ele. Trocar esta tabela troca a
  shell inteira de uma vez, que e exatamente o motivo de o controle ser
  `role` e nao um seletor de cor livre.
- `hyprland-lua.mjs` (0.507) — a geração do texto Lua, pura, sem I/O (quem
  escreve e recarrega é `cli/lib/hyprland-write.js`). Fica separada do
  `config-shape.mjs` porque trata da sintaxe do Hyprland, não da forma do
  documento de config. As teclas saem em `[[...]]` (string de colchete longo
  do Lua) porque uma tecla ou comando digitado pelo usuário pode conter
  aspas ou contrabarra; isso só quebra se o texto contiver `]]`, contra o
  que nada aqui protege.

Os tipos QML daqui são expostos via `qmldir` (singletons), não por import de
arquivo único — ver nota em `../AGENTS.md`-adjacente: imports de arquivo
único com `as` não funcionam de forma confiável neste Quickshell.

## `EditorState.qml` — estado transitório da tela de Settings (0.527)

Vive em memória, nunca no disco, e **nunca é lido pela CLI**. É disso que
ele se distingue do `IslandState`, que é estado da island viva e sai no
`island get`.

Hoje guarda uma coisa só: `renamingIsland`, o nome da única island com a
linha de renomear aberta.

Por que precisou existir. A altura de uma página sai da config, e só
dela — o que estava certo enquanto nada na tela mudava de tamanho, e
deixou de estar quando o painel de island ganhou a linha de renomear.
Como abrir era estado interno do widget, a página não tinha como saber e
reservava sempre o pior caso: **16 linhas por painel, 4 delas vazias**
enquanto ninguém renomeia. Com as duas colunas da 0.525 esse vazio ficou
visivelmente dobrado.

A saída não foi a página adivinhar: foi o estado subir um nível, para
onde a página já olha. A face continua sem saber que isto existe — ela
recebe `renaming` e `setRenaming` por propriedade, como tudo o mais
(3.5b), e é o module que fala com o singleton. Um plugin de terceiro
ganha o mesmo canal sem importar nada.

**Uma island renomeando por vez**, e não um conjunto: o aviso da 14.1
fala dos keybinds *daquele* nome, e duas linhas abertas poriam dois
avisos na tela sem dizer qual é de qual. Abrir a segunda fecha a
primeira.

## `Presets.qml` — a última resposta da CLI sobre presets (0.529)

Não é um `FileView` como o `Config`, e não podia ser: um preset é um
arquivo numa **pasta**, mais a pasta de fábrica dentro da shell. Um
índice escrito pela CLI — como o do banco, na 0.517 — não veria um
arquivo que alguém largasse ali à mão.

Então a tela **pergunta**, e quem responde é a mesma CLI de sempre, com o
mesmo JSON que o usuário veria no terminal. Isso trouxe
`CliRunner.query(args, onResult)` ao lado do `run`: perguntar, e não só
mandar. A fronteira da 6.3 não muda — a Settings continua sem lógica
própria.

Dois modules leem daqui (a página de Presets e o Revert de cada página),
e por isso a pergunta é feita num lugar só. Quem muda alguma coisa chama
`refresh()` depois; não há observador de pasta, de propósito, porque um
observador veria a escrita pela metade.

**Por que o motivo viaja junto.** `revertProblem(page)` devolve uma
frase, não um booleano. A 6.2 deixa um preset ser parcial, então "este
preset não tinha esta parte" vai acontecer o tempo todo, e um botão
apagado sem explicação faria o usuário procurar defeito onde não há.

## `Dependencies.qml` — a última resposta sobre o que falta (0.531)

Mesma forma do [`Presets.qml`](#presetsqml--a-última-resposta-da-cli-sobre-presets-0529),
e pelo mesmo motivo: quem olha o PATH e o fontconfig é a CLI.

Está em `core/` e não dentro do module porque a **altura** da página
depende de quantos itens há e de qual está aberto, e a página calcula a
própria altura antes de montar qualquer coisa (20.6). Um item aberto por
vez, e o crescimento viaja como `grow` (20.7) — somá-lo em `rows` faria
abrir um item mandar outro de coluna.
