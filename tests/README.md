# tests

As quatro camadas da decisão 17.2:

1. **`unit/`** — lógica pura em JS, testada em node (`node --test
   tests/unit`). Cobre `core/grid.mjs` e `core/config-shape.mjs`, incluindo
   `validateIslandSet` (0.502: a validação do `set` da CLI).
2. **`qml/check-compile.sh`** — todo o QML compila. Roda sob
   `QT_QPA_PLATFORM=offscreen`, sem compositor: para exatamente no ponto
   esperado ("No PanelWindow backend loaded"). Verificado na marra, quebrando
   `Default.qml` e `Page.qml` de propósito: o Qt reporta o erro real e omite
   a mensagem do PanelWindow, então o script acusa. Mas ele depende dessa
   ordem — se um dia as duas mensagens saírem juntas, ele dirá OK com o QML
   quebrado.

   Outra pegadinha notada na 0.503: o `shell.qml` para no primeiro filho que
   falha (hoje, `IslandManager`, por causa do PanelWindow). Um irmão
   declarado **depois** dele (como `Settings {}`) só é checado se também for
   alcançado por um import de algo que JÁ está na cadeia que falha — no caso
   da 0.503, `page/Page.qml` importava `widgets/island-editor` incondicionalmente
   (não só dentro do `switch`), e é isso que garante que o tipo seja
   verificado mesmo sem a Settings chegar a instanciar. Sem essa importação
   cruzada, um erro só na Settings passaria batido neste script. Confirmei
   isolado (reordenando `Settings {}` antes de `IslandManager {}` só para o
   teste, depois revertido) que ela compila e instancia sozinha sob
   offscreen — mas isso não é algo que este script cobre sozinho hoje.
3. **`cli/contract.sh`** — contrato da CLI contra uma shell de verdade, no
   Hyprland aninhado (`tools/headless/nested.sh`). Serve como teste de
   aceite dos seis critérios da 0.501, dos seis da 0.502, e agora de dois
   da 0.503: a Settings aparece em `hyprctl clients` e nunca em
   `hyprctl layers` (critério 1), já que ela é janela comum, não
   layer-shell (decisão 1d.6).
3c. **`cli/exclusive-zone.sh`** — os quatro primeiros critérios da 0.504,
   contra o `reserved` de `hyprctl monitors -j`, que é a medida exata (não
   depende de interpretar o tamanho de uma janela). Quatro islands, uma por
   canto do critério 4: `bar` (faixa de borda a borda, reserva), `dock`
   (canto puro, ambíguo para o Hyprland mesmo com zona explícita — ver
   `core/grid.mjs`), `float` (sem âncora nenhuma) e `silent` (ancorada, mas
   sem page idle) — as três últimas não devem somar nada ao que `bar`
   reserva sozinha. Confirma também com uma janela de verdade (`kitty`,
   liberado para teste): ela tem de aparecer abaixo da faixa reservada, não
   por baixo dela — fácil de repetir na tela real do Theo.

   Duas coisas que o coordenador ajustou ao verificar a 0.504. Primeira: o
   teste lia só o lado `top` do `reserved`, então uma reserva vazando para
   outra borda passaria sem ser vista — agora ele compara os quatro lados de
   uma vez (`[0, 32, 0, 0]`) e o `silent` ficou ancorado em `right`, para
   que um vazamento dele caia num lado que o `bar` não ocupa. Segunda: a
   regra de canto do `primaryExclusiveEdge` **não é observável daqui**. Quem
   a impõe é o próprio Hyprland: o protocolo `wlr-layer-shell` diz que uma
   zona positiva numa âncora de canto (ou em duas bordas opostas, ou nas
   quatro) é tratada como zero. Quebrei a regra no `grid.mjs` de propósito e
   o `reserved` não se mexeu. Quem cobre essa regra são os testes unitários,
   não este. A falsificação que este teste de fato acusa é a da page idle:
   com `hasIdlePage` forçado a `true`, ele reprova cinco das seis linhas e
   sai com 1.

   Pegadinha encontrada aqui: depois de um `set gap`, `IslandManager.qml`
   reconstrói o `Variants` inteiro de islands (o modelo é
   `config.data.islands`, e qualquer mudança no config troca a identidade
   do array inteiro) — por um instante a superfície antiga e a nova
   coexistem, e o Hyprland soma as duas zonas exclusivas. Ler
   `hyprctl monitors -j` cedo demais pegou 32+56=88px uma vez; o teste
   agora espera meio segundo depois de cada `set` antes de medir. Isto é
   uma característica de arquitetura de antes da 0.504 (o `Variants` nunca
   diferenciou by-key), não algo que este passo tenha introduzido — vale a
   pena o coordenador saber que existe, caso afete algum teste futuro mais
   sensível a tempo.

   Cuidado observado aqui: o Hyprland aninhado sempre reporta **três**
   monitores, não dois — além dos dois `HEADLESS-*` que `nested.sh` declara,
   a própria janela do aninhado conta como uma tela (`WAYLAND-1`), e toda
   island mirra em todas as telas (decisão 1c.4). Contagem de `holders`
   esperada é `telas × widgets`, não `widgets` sozinho — o teste lê
   `hyprctl monitors -j` para não fixar esse número na marra.
3b. **`cli/settings-write-boundary.sh`** — o critério 4 da 0.503: chama as
   funções reais de `vtnc.island-editor` (as mesmas que um clique no
   `Panel` chamaria) e confere que a mudança chega em `config.json` com
   `cli/vtnc` executável, e **não** chega com `cli/vtnc` tornado
   inexecutável. Não precisa de compositor — `vtnc.island-editor` é um
   `Item` comum, e `core/CliRunner.qml` só precisa de
   `Quickshell.shellDir`, que `qs -p` dá sem backend Wayland nenhum.

   Pegadinha de `Quickshell.shellDir`: ele é "o diretório de onde este
   arquivo rodou", não "onde a `vtnc-dev` mora" — e a resolução de import
   via `qmldir` só enxerga a árvore abaixo desse diretório, nunca um `../`
   que suba para fora dela. Por isso o harness (`settings-write-boundary.qml`,
   que mora em `tests/cli/` com um import relativo correto dali) é copiado
   para a raiz da `vtnc-dev` antes de rodar, com o import reescrito por
   `sed` para ficar relativo à raiz — o fonte versionado em `tests/` não
   muda, só a cópia descartável usada na hora do teste.
4. **`visual/render-check.sh`** — renderiza uma page para PNG, para ser
   **olhada**, não comparada pixel a pixel. Sobe o aninhado sozinho, a menos
   que `NESTED_PID` já esteja no ambiente. Desde a 0.502, a page renderizada
   traz os dois faces do `vtnc.clock` (`digital` e `compact`) lado a lado
   com o `vtnc.square` da 0.501.
4b. **`visual/settings-render-check.sh`** — o critério 6 da 0.503: abre a
   Settings de verdade (`settings/Settings.qml`) na página Islands e tira
   um PNG. Ao contrário de `render-check.sh`, roda via `qs -p`, não
   `qml6` puro — `Settings` depende de `core/Config.qml`, um singleton
   `pragma Singleton`, que só funciona com o runtime do Quickshell por
   trás; `qml6` sozinho carrega o arquivo mas falha em silêncio ("Did not
   load any objects") nesse caso. Mesma pegadinha de import do item acima,
   mesma solução (copia para a raiz, reescreve o import). `qs` também não
   repassa argumentos depois de `--` do jeito que `qml6` repassa, então o
   caminho de saída vai por `VTNC_RENDER_OUT` (variável de ambiente), não
   por `Qt.application.arguments`.

**`cli/settings-click-path.sh`** (do coordenador) fecha o centímetro que os
outros não alcançam: não "as funções do module chegam ao `config.json`", mas
"clicar o controle chama a função". Ele caminha a árvore de objetos até o
`MouseArea` dentro do chip `overlay` da face `panel` e emite o `clicked`
dele, então a corrente inteira roda — `MouseArea` → `Chip.activated` →
`IslandEditor.setLayer` → `CliRunner` → `cli/vtnc` → `config.json`.
Falsificado na marra: trocando o `onActivated` do chip por um `console.log`,
o teste acusa.

**`cli/settings-gap-click-path.sh`** (0.504) é o mesmo modelo aplicado ao
botão "+" do novo Stepper de gap: acha o `MouseArea` pelo texto "+" do seu
próprio filho (o `Stepper` não dá outro jeito de diferenciar de "-" por
fora — só tem `id`, que o JS não enxerga), emite o `clicked`, confere que
`config.json` ganhou um `gap` a mais. Falsificado do mesmo jeito, também
acusa.

**`cli/settings-autohide-click-path.sh`** (0.505) é o mesmo modelo aplicado
ao chip de autohide: como o rótulo do chip muda com o próprio estado
("on"/"off"), ele acha o chip pelo texto literal "off" (a fixture começa
sem sobrescrita, lendo o global — que é `off` por padrão), emite o
`clicked`, confere que `config.json` ganhou `"autohide": true` na island.
Falsificado na marra (trocando `onActivated` por um `console.log`),
também acusa — e depois restaurado, confirmado via `git diff --stat` que o
diff final só tem a mudança real do stepper, nada da falsificação.

**`cli/autohide.sh`** (0.505) é o teste de aceite dos seis critérios —
três islands, uma por modo (`always`/`window`/`fullscreen`), medindo a
reserva liberada/devolvida contra `hyprctl monitors -j`, um `kitty` de
verdade abrindo/fechando/ficando em tela cheia, e `hyprctl dispatch
movecursor` simulando o mouse chegando na borda. **Foi escrito, mas não
rodado pelo implementador** — rodá-lo, mesmo com toda chamada ao Hyprland
explicitamente escopada à instância aninhada (`HYPRLAND_INSTANCE_SIGNATURE`
reafirmado em cada `hyprctl`/`kitty`, nunca confiando num `export` herdado;
uma checagem no início recusa continuar se a assinatura aninhada vier vazia
ou igual à da sessão real), chegou a fechar/abrir janelas da sessão real do
Theo duas vezes nesta etapa, sem causa raiz confirmada. Fica para o
coordenador rodar no arranjo dele. O resto da etapa (unidade, compilação
QML, os `*-click-path.sh` acima, que não tocam em janela nenhuma) foi
rodado normalmente.

**A causa raiz foi encontrada, e eram duas.** Ambas consertadas aqui:

1. O `trap cleanup EXIT` é armado **antes** da checagem de assinatura, e
   rodava também no `exit 1` dela — momento em que `nested_sig` ainda
   guarda o que foi herdado, isto é, possivelmente a assinatura da sessão
   **real**. O `[[ -n "$nested_sig" ]]` não bastava: o cleanup então rodava
   `hyprctl dispatch closewindow class:kitty` contra a sessão do Theo, e ele
   tem exatamente duas janelas kitty. Reproduzido com um `nested.sh` falso
   que escreve um env-file vazio, com o `closewindow` trocado por um aviso:
   o caminho é alcançado. Agora existe um `nested_ok`, posto em 1 **só**
   depois da checagem passar, e nada que mexa em janela roda sem ele.
2. Se `WAYLAND_DISPLAY` chegasse vazio ao `kitty`, ele não falharia — cairia
   no XWayland (`DISPLAY=:0` existe nesta máquina) e abriria uma janela na
   sessão **real**, que nada aqui fecharia depois. O `nkitty` agora recusa.

**E o teste não rodava por um terceiro motivo, nada a ver com isso:** o
Hyprland 0.57 moveu os dispatchers para Lua. `hyprctl dispatch
movetoworkspacesilent 99,title:...` devolve erro de parse e código 7 — e
como o `hyprctl` imprime o erro no **stdout**, o `>/dev/null` engolia tudo e
o `set -e` matava o script antes da primeira asserção, sem uma linha de
saída. Ver a tabela de sintaxe no `AGENTS.md`. Toda chamada agora passa por
um `ndispatch` que falha alto, o `movetoworkspacesilent` sumiu (a shell sobe
num workspace descartável e o teste sai dele, em vez de mover a Settings
depois) e o `closewindow` virou `kill` do PID que o próprio teste abriu.

Outras duas correções de expectativa, depois que ele passou a rodar:

- `winhide` reserva **160px**, não os 80px da própria largura: o Hyprland
  **soma a margem da âncora** à zona exclusiva, e ela mora 10 células (80px)
  da borda. Troquei a altura dela de 160 para 40 para ter certeza de que não
  era a altura — a reserva não mudou. A 0.504 nunca pegou isso porque todas
  as islands que ela mediu tinham offset 0 na borda ancorada. **Se a reserva
  certa é o retângulo da island ou tudo da borda até o lado mais distante
  dela é pergunta para o Theo**, não algo que esta expectativa decide.
- A janela não começa em `y=0` e sim no gap do aninhado. O que o critério
  quer provar é que ela está **acima** da faixa de 32px que o `bar`
  reservaria — é isso que o teste afere agora.

E uma corrida no próprio teste: `ensure_fullscreen False` lia `False` logo
depois de o kitty aparecer em `clients`, **antes** de ele virar tela cheia,
voltava satisfeito, e o kitty virava tela cheia em seguida — escondendo a
island do modo `fullscreen` e reprovando o critério do modo `window` pelo
motivo errado. Agora exige duas leituras iguais, meio segundo apart.
Com isso, 10 de 10 verdes, três rodadas seguidas.

**`cli/autohide-per-monitor.sh`** (0.505, do coordenador) fecha a única
ambiguidade que sobrou da etapa: a decisão dizia "o workspace em foco", no
singular, e com vários monitores existem vários ao mesmo tempo. Três
monitores em workspaces vazios, a island visível nos três, uma janela aberta
em **um** deles — e só aquele espelho some. Repetido na tela real do Theo
com os dois monitores dele, mesmo resultado.

O arranjo é o que torna isso mensurável, e foi o Theo quem apontou: a shell
sobe num **workspace descartável**, de modo que a janela da Settings fique
lá e não conte como "existe janela" em nenhum dos workspaces que o teste
usa. Sem isso a leitura embaralha — foi exatamente o que estragou a primeira
tomada na tela real, em que a Settings nasceu no workspace medido e a island
já apareceu escondida de saída.

**`cli/lifecycle.sh`** (0.506, do coordenador) cobre os critérios 1, 2, 3 e
5 contra uma shell viva: a gramática velha (`island <nome> call`) recusada
com um erro que diz para onde ela foi, a pilha de cinco com a mais antiga
caindo fora e o desempilhar pousando na idle, o `popupTimeout` sumindo
sozinho, o `lock` não sumindo, e — a afirmação nova do passo — qual page
cada **espelho** está vestindo, lido do campo `mirrors` que o
`island <nome> get` ganhou justamente para isso. Falsificado tirando o
`&& isFocusedMonitor` do `showingCalled`: o espelho do outro monitor passa a
mostrar a page chamada e o teste acusa.

Uma asserção dele merece nota, porque as duas óbvias não bastavam: medir os
espelhos **logo depois** do call dá a mesma resposta tanto na leitura "foco
gravado no instante do call" quanto na "foco ao vivo". O que separa as duas é
**trocar o foco de monitor depois** e conferir que a page chamada não vai
junto (decisão 1e.3b). Falsificado voltando os quatro arquivos de código ao
commit anterior: a page migra, e só essas duas asserções acusam.

O critério 4 não está aqui de propósito: provar Esc exige teclar de verdade,
e não há injeção de input escopada a um compositor nesta máquina. Ele vive em
`tools/manual/lifecycle.sh`.

Nada de injeção de input: `wlrctl` não está instalado e o `ydotool` passa
pelo `uinput` do kernel, que não é escopado por compositor e vazaria para a
sessão real do Theo. Se um dia um teste precisar de ponteiro de verdade,
instale um cliente do protocolo `virtual-pointer` do wlroots, que passa pelo
socket Wayland e portanto atinge só o aninhado.

**0.506 (o ciclo de vida das pages)** moveu o gatilho da island para a page
(decisão 1b.5: `vtnc island <nome> call` virou `vtnc page <nome> call
<island>`) e deu um verbo de verdade a desempilhar (`vtnc island <nome>
end`, substituindo o `core/IslandState.clearCall` da 0.505, que nunca era
chamado por ninguém). Isso quebrou três testes já existentes de passos
anteriores — `contract.sh` (0.501/0.502), `exclusive-zone.sh` (0.504) e
`autohide.sh` (0.505) — que ainda falavam a gramática velha; os três foram
corrigidos aqui para a nova (`page <nome> call <island>` / `island <nome>
end`), já que o próprio AGENTS.md autoriza mexer num teste existente que o
passo quebrou, sem precisar de aviso.

`contract.sh` também precisou de um ajuste de expectativa, não só de
gramática: a contagem de holders do service `clock` esperava
`screen_count * 2` depois de chamar `dashboard`/`dashboard-compact` nas
duas islands — contava com toda ilha mirrando em toda tela (decisão 1c.4).
A 0.506 (decisão 1e.3) faz uma page chamada aparecer só no espelho do
monitor focado; os outros continuam na idle, que não usa o widget de
relógio. A expectativa agora é `2` (um holder por island, não um por
tela × island) — não é uma correção de teste quebrado por acaso, é o
critério novo mudando o que o critério velho media.

Nenhuma dessas três correções foi **rodada** pelo implementador — abrem
janela de verdade e/ou mandam `hyprctl dispatch` contra o aninhado, e a
regra em vigor desde o incidente da 0.505 (a sessão real do Theo foi
perturbada duas vezes rodando `autohide.sh`, mesmo escopado) é não rodar
teste de janela real por conta própria. As três foram só editadas, por
texto, para a gramática/expectativa novas — ficam para o coordenador
confirmar que ainda passam.

**Correção, antes de fechar o passo**: a primeira entrega comparava o
monitor em foco ao vivo para decidir qual espelho veste a page chamada —
o coordenador mediu, e mudar o foco com uma call aberta arrastava a page
junto. Decisão 1e.3b fechou isso: o monitor é gravado uma vez, no instante
do `call` (`core/IslandState.call`'s terceiro argumento), nunca mais
comparado ao vivo. E o clique-fora saiu do contrato por inteiro (decisão
1e.4b) — meio comportamento (só cobre clicar numa janela de verdade) foi
julgado pior que nenhum. `tests/cli/lifecycle.sh`, do coordenador, não
precisou de nenhuma mudança: seu fluxo nunca troca o foco depois do
`call`, então as duas leituras do critério 3 davam o mesmo resultado nele.

**`tests/unit/lifecycle.test.mjs`** (0.506) cobre a parte pura e testável
em node sem compositor nenhum: `pageLifecycle`/`pageNeedsKeyboard`/
`pagePopupTimeout` (os defaults de uma page que não declara nada) e
`pushCall`/`popCall`/`topOfCall` — o limite de 5, a ordem de desempilhar,
o pouso na idle (`null` agora, não mais string vazia — `topOfCall` devolve
a entrada `{ page, monitor }` inteira, decisão 1e.3b) quando a pilha
esvazia. Rodado, 50/50 com o resto da suíte.

**`tools/manual/lifecycle.sh`** (0.506, novo) é para o Theo olhar, não para
rodar sozinho: Esc com e sem `needsKeyboard` (a diferença entre OnDemand e
Exclusive), popup por tempo e pelo ×, lock não saindo sozinha, e uma prova
automática (não só para olhar) de que a page chamada não migra de monitor
quando o foco muda (decisão 1e.3b) — só roda de verdade com dois monitores
conectados, com um só ela avisa e pula. Não tem mais passo de clique fora:
a decisão 1e.4b tirou o mecanismo do contrato depois que o coordenador
mediu a primeira versão deste passo seguindo o foco ao vivo em vez de ficar
fixa onde foi chamada — ver `island/README.md` para o raciocínio inteiro
por trás das duas correções.

A camada 4 **precisa de compositor**: sob `QT_QPA_PLATFORM=offscreen` o
`grabToImage` nunca chama o callback de volta, com qualquer combinação de
`QT_QUICK_BACKEND` e `QSG_RENDER_LOOP`. Dentro do aninhado ele responde na
hora. Só as camadas 1 e 2 — e os testes de fronteira/clique da Settings
(3b, `settings-click-path.sh`, `settings-gap-click-path.sh`,
`settings-autohide-click-path.sh`), que não dependem de superfície
nenhuma — dispensam compositor. `exclusive-zone.sh` (3c) e `autohide.sh`
(0.505) precisam dele: medem `hyprctl monitors -j` de verdade e abrem
janelas de verdade — `autohide.sh` também dispara `hyprctl dispatch`
(movecursor, fullscreen, workspace), liberado só para teste (AGENTS.md).

Nenhuma delas precisa de permissão nem da tela do Theo.

## 0.507 — os keybinds do Hyprland

`tests/cli/hyprland-keybinds.sh` é a camada 3 deste passo, e `hyprctl binds
-j` é a medida exata dele, do mesmo jeito que o `reserved` do `monitors -j`
foi o da 0.504: lista as teclas que o compositor **de fato** registrou, com
`modmask` (64 é SUPER) e `key`. O `arg` do dispatcher vem como **número**,
não como o texto do comando, então este teste afirma tecla e modificador —
o conteúdo do comando se confere lendo o arquivo gerado, não os binds.

Ele é o primeiro teste que faz a shell escrever **fora** da pasta de
configuração dela e rodar `hyprctl reload` depois, que é o risco
`gerar-arquivo-no-hypr-real`. A guarda é a mesma forma do trap da 0.505: a
flag `safe` só vira 1 depois da prova, e nada que escreva roda sem ela. E a
prova **não olha a variável de ambiente** — ela pergunta ao próprio
`cli/lib/hyprland-paths.js`, com o ambiente que a shell vai receber, para
onde o caminho resolve, e recusa se não for a pasta descartável ou se for
igual ao real. Conferir `XDG_CONFIG_HOME` não provaria nada: o que importa é
o caminho resolvido.

`tools/headless/nested.sh` ganhou `NESTED_HYPR_CONFIG` para isto. A config
padrão do aninhado não declara bind nenhum nem faz `require` do arquivo do
vtnc, e os dois são o objeto deste passo — uma config própria resolve sem
mexer no que os outros testes usam. Quem passa uma config por ali é
responsável pelas próprias regras de monitor.

Quatro coisas foram medidas no aninhado antes de escrever o teste, porque o
wiki do Hyprland segue devolvendo 404 nas páginas de dispatchers e a fonte
confiável é o binário (`strings /usr/bin/Hyprland`):

- **`hl.unbind` existe** como função global do 0.57 e aceita a tecla como
  string. Ele não aparece num `grep 'hl\.'` do binário porque a mensagem de
  erro dele é `unbind: bad argument 1`, sem o prefixo — o nome está no
  cluster de strings registrado na tabela `hl`, junto de `define_submap`,
  `exec_cmd` e `is_key_down`. Desvincular uma tecla que nunca esteve
  vinculada é inócuo.
- **`require` resolve a partir da pasta da config** (`require("vtnc/
  keybinds")` acha `<config>/hypr/vtnc/keybinds.lua`) e **não fica em cache
  entre `reload`s** — se ficasse, mudar um keybind não surtiria efeito e o
  critério 5 cairia. O teste afirma isso explicitamente no último check.
- **um erro de Lua aborta dali para baixo, e só.** Tudo o que já tinha sido
  aplicado continua valendo: com um `require` nu que falha, os binds
  declarados acima dele sobrevivem e o que vem abaixo não chega a rodar. O
  modo de emergência — aquele em que sobram só `SUPER+Q`, `SUPER+R` e
  `SUPER+M` — só aparece quando o erro acontece **antes de qualquer bind ter
  sido registrado**. Medidos os dois casos. É por isso que a linha do vtnc
  vai no **fim** do `hyprland.lua`, depois da config do próprio usuário: aí
  uma falha do vtnc não pode custar um atalho dele nem levá-lo à emergência.
  O `pcall` deixa de ser proteção contra catástrofe e vira só silêncio para
  o caso de o arquivo ainda não existir.
- **`require("vtnc")` resolve `vtnc/init.lua`** (regra padrão do Lua, que o
  Hyprland mantém), e o que vem depois de um require bem-sucedido segue
  executando. É isso que deixa o usuário nomear um ponto de entrada só, uma
  vez, e o vtnc acrescentar arquivos atrás dele depois (decisão 7.6).

Precisa de compositor, não precisa de permissão nem da tela do Theo, e em
nenhum momento toca o `~/.config/hypr` de verdade.

## 0.508 — o editor de Pages

`tests/cli/pages-editor.sh` e a camada 3. Duas coisas se medem ali que nao
dao para medir em node:

- **a decisao 6.1**, duas islands vestindo a mesma page mudando juntas. Para
  isso o `island <nome> get` ganhou `widgetCount` e `empty`, pelo mesmo
  motivo que ganhou `mirrors` na 0.506: um campo que existe para tornar a
  decisao observavel de fora sem olhar um pixel. `widgetCount` e contado
  pela **shell**, a partir da page que a island veste agora, entao ele so
  muda se a shell de fato enxergou a mudanca.
- **o estado empty da 14.3 chegando ao compositor**. A bolinha nao e so
  desenho: ela encolhe o retangulo da island, e portanto a reserva. O teste
  le o `reserved` do `monitors -j` antes e depois de apagar a page e exige
  32 px (4 celulas) virando 16 px (2 celulas).

Na camada 1, `tests/unit/page-editing.test.mjs` tem um teste que vale
apontar: ele **le o `page/Page.qml`** e falha se um module do catalogo nao
tiver `case` la, e tambem se um widget da propria Settings aparecer no
catalogo. Os dois erros seriam silenciosos de outro jeito — o primeiro da um
widget que o editor oferece e a page desenha em branco.

`tests/cli/settings-pages-click-path.sh` e o critério 5. Ele sozinho nao
prova muita coisa: se o widget escrevesse a configuracao por conta propria,
passaria igual. Quem prova a fronteira e o `settings-write-boundary.sh`, que
deixa o `cli/vtnc` sem permissao de execucao e exige que o `config.json`
fique intacto. Os dois andam juntos.

Foi esse click-path que pegou um defeito real: o editor escolhia a page
aberta no `Component.onCompleted`, que corre antes de o `Config` ter lido o
arquivo, e o editor ficava preso no vazio para sempre. Virou ligacao, que
esta sempre certa e ainda resolve de graca o caso de a page aberta ser
apagada.


## 0.509 — a interface que o module publica

A camada 1 e onde este passo tem dentes. `tests/unit/plugin-catalog.test.mjs`
le o QML de cada face, pega as `required property` da raiz e reprova se
alguma nao estiver publicada no `provides` do meta do module (decisao 3.5b).
Falsificado na marra: acrescentei uma `required property string inventado`
ao `Digital.qml` e o teste acusou pelo nome, dizendo qual face exigia o
que. Sem ele, `provides` seria mais um comentario que envelhece — basta
alguem acrescentar uma propriedade e passar a entrega-la na mao.

O mesmo arquivo confere o registro contra o **disco**: toda pasta de widget
esta registrada, as faces de um module sao exatamente as pastas em
`faces/`, e todo `component` nomeado por um meta existe. E ha um teste que
impede a regressao estrutural: nenhum QML de module pode voltar a escolher
face com `case "<nome>":`, porque quem sabe isso e o registro.

Esses testes pegaram uma inconsistencia que ja estava la: o meta da face
`panel` do `pages-editor` nao declarava a que module pertencia, e carregava um
`options: {}` que nada lia. Ninguem notaria enquanto os metas fossem
decoracao.

`tests/cli/face-switch.sh` e a camada 3, sete medidas. O que so se mede ali
e que a shell **resolve** a face pelo registro em vez de repetir o que esta
no `config.json`: uma instancia sem `face` tem de aparecer vestindo o
`defaultFace` do module. Para isso o `island <nome> get` ganhou `widgets`,
com o `module` e o `face` de cada instancia — mesmo motivo do `mirrors` na
0.506 e do `widgetCount` na 0.508. O teste tambem exige que uma face
inexistente na config nao faca o widget sumir.

`tests/cli/settings-face-click-path.sh` e o critério 4, no molde dos
outros click-paths. O chip de face e o mais frágil de achar que temos: o
rótulo é o **título** da face, que vem do meta pelo registro, e não um
texto escrito no painel — se o registro deixar de ser lido, o chip não
existe e o teste reprova por não encontrá-lo.

## 0.510 — o schema de opcoes

`tests/unit/face-schema.test.mjs` e o grosso. Quase todo teste ali existe
por causa da decisao 3.4d — a face descreve, a shell decide — e conferem
que a shell recusa e limita por conta propria, sem depender de a face ter
se comportado: controle fora da lista fechada, chave que nao e
identificador, default que nao serve para o proprio controle, numero fora
da faixa, escolha fora da lista, papel de cor inventado, texto acima do
teto. Ha tambem o caso do schema que nem e uma lista (`undefined`, numero,
objeto): ele devolve vazio em vez de explodir, porque um meta de terceiro
pode ser qualquer coisa.

Um teste anda junto com as faces de verdade: **toda face que existe tem
de declarar opcoes que a shell aceita inteiras**. Se um dia alguem escrever
uma declaracao torta, ela e descartada em silencio na tela — este teste e
quem grita.

`tests/cli/face-options.sh` e a camada 3, nove medidas, e mede o que o
node nao alcanca: que o caminho inteiro, da CLI ate a shell viva, obedece.
Os defaults declarados aparecem no `island get` sem nada guardado; mudar
uma opcao chega; as tres recusas (faixa, lista, papel) acontecem **antes**
do `config.json` e nao mexem no que ja estava la; trocar de face mostra as
opcoes do novo e voltar reencontra as do antigo intactas (4.4). O ultimo
caso escreve `fontSize: 999` **direto no arquivo**, por fora da CLI, para
provar que um valor impossivel editado a mao cai no default em vez de
chegar torto à face.

`tests/cli/settings-option-click-path.sh` e o mais indireto dos
click-paths: o chip "on" que ele procura nao existe escrito em lugar
nenhum. Ele aparece porque o meta da face `digital` declara uma opcao
`showSeconds` do tipo toggle, o registro entrega a declaracao ao editor e o
painel desenha o controle que a declaracao pediu. Qualquer elo que quebre
tira o chip da tela, e o teste reprova por nao acha-lo.

A camada 4 pegou defeito de novo, o mesmo de sempre: os sete papeis de cor
em fila vazavam para fora do painel. Viraram chip menor dentro de um
`Flow`, e a conta de altura da Settings passou a reservar uma linha a mais
por opcao de cor, porque o `Flow` quebra em duas.

## 0.512 — o plugin de terceiro

`tests/unit/plugin-catalog.test.mjs` nao se contenta em validar manifesto:
ele **monta um plugin inteiro** numa pasta descartavel e manda varrer. E a
unica forma de provar que o mecanismo nao e so para o vtnc, e e o mesmo
plugin que prova a recusa por faixa de API — a promessa que mais vai
importar quando a shell atualizar e o plugin de terceiro nao acompanhar. Um
teste a parte monta um SEGUNDO plugin que traz so uma face, vestindo o
module do primeiro: e o caso que faz "qualquer um escreve estilos" ser
verdade, e ele nao tem como ser verificado sem dois plugins no disco.

Um teste cobra o preco do indice no manifesto: as pastas listadas no
`plugin.json` do vtnc tem de ser exatamente as que existem no disco.
Acrescentar uma pasta e esquecer de lista-la reprova ali.

`tests/cli/plugins.sh` e a camada 3, treze medidas, com a mesma recusa
explicita da 0.507: se `VTNC_PLUGIN_DIR` nao apontar para a pasta
temporaria que o proprio script criou, ele nao roda. Ele mede o que node
nenhum mede — a shell viva lista os plugins, resolve o module e a face de
um terceiro, e marca o incompativel com o motivo escrito.

**Mas ele nao prova que desenha.** O `island get` le a CONFIG, nao a arvore
viva: ele diz que a shell resolveu, nao que apareceu alguma coisa na tela.
A prova de que desenha e `tests/visual/plugin-render-check.sh`, camada 4,
olhada: o relogio do vtnc e o widget do plugin lado a lado, mais um module
que nao existe, que nao pode deixar buraco. Na primeira vez que rodou, o
widget do plugin **nao apareceu** — e foi assim que se descobriu que a
listagem de pastas e assincrona e que um plugin precisa perguntar ao
registro por ligacao, nao uma vez so em `Component.onCompleted`.

## 0.513 — a camada servico de um terceiro

O passo anterior deixou o plugin de terceiro **desenhar**; este deixou ele
ter **service**. A diferenca muda o que cada camada consegue provar, e vale
escrever qual prova o que, porque e facil achar que a camada 3 ja basta.

`tests/unit/plugin-catalog.test.mjs` — o plugin descartavel agora traz
tambem `services/pulse`, e o module dele pede `shapes.pulse`. Testes novos:
um module que pede service inexistente sai do catalogo com o motivo
escrito (e a face dele cai junto); um module pode pedir o service de OUTRO
plugin (decisao 5.5); e dois invariantes sobre o codigo do vtnc — todo
module que declara service declara a `property var services` que o recebe,
e nenhum module chama `ServiceRegistry.acquire` direto.

`core/shell-url.mjs` ganhou teste proprio nesta camada. E uma funcao de uma
linha, mas errar nela **nao da erro**: o componente carrega noutro contexto
de tipos e ve uma copia de cada singleton da shell.

`tests/cli/plugins.sh` — a shell viva lista `shapes.pulse` ao lado de
`vtnc.clock`, o widget de terceiro liga o service **no registro da shell**,
a contagem sobe com dois widgets, cai com um, e zera com a page vazia. Esta
e a medida que nao existia: antes da 0.513 um service de terceiro nem podia
ser instanciado.

Uma expectativa deste script estava errada na primeira versao e vale ficar
registrada: esperava-se UM dono por widget da page, e vieram tres. A island
da config nasce **uma vez por monitor**, e o aninhado tem tres — a contagem
estava certa, a expectativa e que nao. Hoje o script conta os monitores e
diz isso em voz alta.

**E a camada 3 continua nao provando que o valor chegou.** Ela prova que o
service ligou e que a contagem e a da shell; nao prova que a instancia
chegou ao module e virou pixel. Essa e `tests/visual/plugin-render-check.sh`:
o widget rosa desenha o texto que nasceu no QML do service do plugin, e se
o canal nao funcionar ele desenha **"SEM SERVICE"** — sem erro, sem aviso,
sem sumir. Foi o que ele mostrou na primeira vez que rodou, e foi assim que
se achou que ler um binding dentro de um `onXChanged` de outra propriedade
devolve o valor velho.

## 0.514 — a fronteira, e a remocao

`tests/cli/plugin-boundary.sh` mede os tres lugares onde um plugin existe
- a subarvore em config.json, a pasta de estado, e as instancias de widget
nas pages - antes e depois. Sao 29 medidas, contra shell viva no aninhado,
porque `plugin list` e IPC: ele mostra o que a SHELL enxerga, nao o que a
CLI recalcularia. E isso que da valor as medidas de desabilitar - a
varredura tem de refazer-se sozinha quando o config.json muda.

Duas coisas que ele mede e que seriam faceis de assumir:

**Desabilitar nao e remover.** O plugin continua listado com a versao
dele, as opcoes que o usuario ja tinha configurado continuam no arquivo, e
o widget dele continua na page. Religar traz tudo de volta. Sem esta
medida, "desabilitado" poderia ser implementado como uma remocao disfarcada
e ninguem notaria ate alguem querer o caminho de volta.

**As recusas de `delete`.** Apagar pasta e a unica coisa irreversivel que a
CLI faz, entao as tres recusas sao medidas e nao assumidas: o embutido, um
id que nao existe, e uma pasta de plugin que e LINK para fora. A terceira
tem um arquivo de verdade do outro lado do link, e o teste confere que ele
sobreviveu - quem desenvolve um plugin costuma linka-lo para dentro da
pasta, e seguir o link apagaria o trabalho dele.

## 0.515 — o namespace de um plugin

`tests/cli/plugin-commands.sh`, 19 medidas. A que importa e esta: duas
chamadas de `vtnc shapes beat call` ACUMULAM enquanto um widget do plugin
esta na tela. Se o comando falasse com uma COPIA do service - que e o
defeito que a fronteira de plugin produz com facilidade, e que a 0.512 ja
pegou uma vez - cada chamada ergueria a propria instancia e a contagem
nunca passaria de 1.

O mesmo teste mede o outro lado: sem widget nenhum, o service e erguido
para a chamada e desmontado depois, entao a contagem volta a zero. Os dois
comportamentos sao corretos hoje, e o segundo e o que o temporizador de
inatividade (`oq-service-churn`) vai mudar - medido para que a mudanca
apareca como falha e nao como surpresa.

O caminho de volta - o widget enxergar o que o comando mudou - nao cabe
naquele script: `island get` devolve a configuracao da island, nao as
propriedades vivas do widget. Quem o prova e
`tests/visual/plugin-command-render.sh`, abaixo.

### O elo que so a camada 4 fecha

`tests/visual/plugin-command-render.sh` e a unica prova de que uma MUDANCA
feita por um comando propaga ate os pixels - isto e, de que o vinculo esta
vivo e nao foi lido uma vez na criacao do widget.

Duas coisas o distinguem dos outros renders. A shell e a DE VERDADE
(`qs -p` no repositorio), e nao um harness: um harness nao tem IpcHandler,
entao nao haveria CLI para chamar. E sao DUAS capturas, antes e depois dos
comandos: uma so nao distinguiria "o vinculo esta vivo" de "o valor ja
nasceu assim". A captura e por `grim`, porque uma island e superficie
layer-shell e nao tem `grabToImage`.

Esperado: `beats = 0` antes, `beats = 2` depois. Se as duas disserem a
mesma coisa o vinculo morreu, e nada no log diria isso.

### Uma coisa medida que nao estava escrita em lugar nenhum

A IPC do Quickshell recusa uma chamada com quatro argumentos, contando um
a mais do que a assinatura declara: `4 required but 5 were provided`. Por
isso o verbo e os argumentos de um comando viajam num argumento so, em
JSON. Nada no `qs ipc show` avisa disso - a assinatura listada esta certa,
e a recusa so aparece na chamada.

## 0.516 — a tela propria de uma face

`tests/cli/options-screen.sh` (12 medidas, offscreen) e o click-path: a
tela de um plugin de verdade, carregada pela Settings, tem o botao
clicado e a escrita conferida no `config.json`. Como os outros
click-paths desta serie, o botao nao esta escrito no teste - ele existe
dentro do QML do plugin, e se o Loader nao carregar a tela nao ha o que
clicar e o teste reprova por nao achar.

Tres cliques, tres medidas diferentes: um botao legitimo escreve; o botao
"cheat", que pede uma chave fora do schema, e RECUSADO; e o chip gerado
do plugin vizinho - cuja tela nao compila de proposito - prova que a queda
aconteceu.

`tests/visual/options-screen-render.sh` e a outra metade, que nenhum
teste automatico pega: a tela do plugin aparece no lugar certo, com o
tamanho que declarou, SEM controles gerados por baixo, e o vizinho
quebrado mostra o aviso mais os controles gerados em vez de um buraco.

### O defeito que este passo encontrou

Toda mutacao do editor de Pages le a lista de widgets, muda um item e
reescreve a lista INTEIRA pela CLI. A volta pelo arquivo nao e
instantanea, entao duas mutacoes dentro desse intervalo liam o mesmo
retrato velho e a segunda apagava a primeira.

Clicando a mao quase nunca aparece: ninguem clica mais rapido que a ida e
volta. Uma tela propria, sim - um botao dela pode mexer em duas opcoes de
uma vez, e e normal que mexa. O conserto e uma lista pendente no
`PagesEditor`, com rede de seguranca por tempo caso a escrita falhe. A
medida esta no click-path: "duas escritas rapidas em widgets diferentes
nao se apagam".

## 0.517 — o banco

`tests/cli/bank.sh` (22 medidas) monta um banco git LOCAL e aponta a CLI
para ele: mesmo codigo, mesmo `git clone --sparse`, zero internet. Um
teste que dependesse da rede falharia por motivos que nao sao o vtnc, e
deixaria de ser teste.

O que ele mede e que seria facil assumir:

**O checkout esparso faz o seu trabalho.** Depois de `refresh`, o preview
esta no disco e a pasta do plugin NAO esta. Sem isso, a pagina Plugins
custaria a colecao inteira para desenhar uma lista.

**`install` sem `--yes` nao instala.** Imprime o que o plugin declara e
para, e o teste confere que a pasta nao apareceu.

**O banco nao e caminho paralelo.** Depois de instalar, o teste roda a
varredura normal e confere que ela acha o plugin - o banco entrega uma
pasta, e dali em diante e tudo igual.

`tests/visual/plugins-page-render.sh` e a pagina, com um banco local de
tres plugins e um instalado. O que se olha e se a lista CABE: foi esse
tipo de lista que vazou para fora do painel na 0.507 e na 0.508, e o
calculo de altura em Settings.qml e chute ate alguem olhar.

### Duas coisas medidas que nao estavam escritas

`git pull --ff-only` recusa num clone raso assim que o remoto ganha um
commit: "Not possible to fast-forward". Atualizar passou a ser `fetch`
mais `reset --hard`.

A expressao `^\d{4}-\d{2}-\d{2}$` aceita "2026-13-01". Como as datas sao
o que o Theo pos no lugar de fixar versao, elas sao a unica coisa que o
usuario tem para saber o que esta baixando, e uma data impossivel ali nao
serve nem para ordenar. A validacao passou a conferir se a data existe.

## 0.521 — criar e apagar island

`tests/cli/island-create.sh` (17 medidas) roda contra shell viva no
aninhado, e nao contra o config.json, porque a pergunta desta etapa nao e
"a CLI escreveu" - e "a island passou a existir PARA A SHELL". Uma island
escrita no arquivo e ignorada ate o proximo arranque seria o mesmo
defeito, com o teste passando.

Ele mede tambem o que NAO acontece: apagar uma island nao leva junto a
page que ela vestia.

`tests/cli/island-create-click-path.sh` fecha o ultimo centimetro: emite o
clicked do MouseArea de verdade dentro das faces de verdade. E mede a
confirmacao - o primeiro clique em "remove" so troca o rotulo, e e o
segundo que apaga. Um botao de apagar que apaga de primeira e o tipo de
defeito que so aparece depois de ja ter custado alguma coisa.

`tests/visual/islands-page-render.sh` desenha a pagina nos dois estados.
O vazio e o ponto da etapa: antes dela, "islands": [] deixava ali so o
botao de autohide.

### A tomada completa e intermitente sob carga

Rodando os 23 scripts de camada 3 em seguida, uma ou outra medida
sensivel a tempo falha - as do autohide reagindo a janelas, e a da corrida
de escrita do editor de Pages. Rodados sozinhos, todos passam (conferido
tres vezes cada). Sao esperas curtas demais para uma maquina ocupada, nao
defeito do codigo medido, mas tambem nao e ruido que se deva ignorar: um
teste que falha a toa treina a gente a ignorar teste. Vale alargar as
esperas desses scripts num passo proprio.

## 0.522 — o bloco 14

`tests/cli/island-block14.sh` (22 medidas) roda contra shell viva porque a
medida que importa e o que a 14.4 diz em letras: a desativada "nao aparece
NEM RESPONDE A CLI". Uma desativada que ainda responde seria um script
mandando chamar uma page, nada acontecendo na tela, e nenhum erro - o pior
tipo de silencio.

Mede tambem que renomear NAO reescreve os comandos dos keybinds, e que o
aviso nao confunde "barraca" com "barra".

O click-path ganhou dois passos: "duplicate" prova a cadeia inteira de uma
vez, porque escreve uma island nova que e visivel de fora.

### Um defeito que so o render pegou

Com a linha de renomear aberta, o painel da island CORTAVA as linhas
"page" e "autohide": 12 linhas por island bastavam ate essa linha existir,
e ela acrescenta o campo, o aviso dos keybinds (que quebra em duas) e o
nome da proxima copia. Como abrir ou nao e estado interno do widget e nao
da config, de Settings.qml nao da para saber - entao reserva-se sempre o
pior caso, 16 linhas. Sobra espaco quando fechado, que e o lado certo de
errar: esconder controle nao e.

Foi medido forcando `editing: true` na face, renderizando e olhando, nao
por aritmetica.

## 0.523 — os monitores

`tests/cli/monitors.sh` (17 medidas) roda contra shell viva por dois
motivos. `monitor list` e o unico `list` do projeto que conta algo que
NAO esta no config.json - quais telas estao ligadas agora - entao so a
shell pode responde-lo. E a politica da 1c.4 so vale alguma coisa se a
island sumir mesmo daquela tela; o aninhado tem tres monitores, o que
torna isso mensuravel.

Ele pega o nome da primeira tela do proprio `monitor list` em vez de
escrever "HEADLESS-1" a mao: o nome e do compositor, nao nosso.

`tests/cli/monitors-click-path.sh` roda no aninhado, e nao offscreen,
porque a pagina se monta a partir de Quickshell.screens - sem compositor
nao ha tela nenhuma para desenhar, e nao haveria o que clicar. Ele clica
"only chosen" e DEPOIS a island: a segunda so existe na tela depois da
primeira, entao os dois cliques juntos provam tambem que a tela reage ao
que a CLI escreveu.

### Dois defeitos que so o render pegou

A linha de uma tela desligada ficava ILEGIVEL. `opacity` no painel o
mistura com o fundo claro da Settings e clareia o texto ate ele quase
sumir. Apagar o CONTEUDO em vez do painel resolve: ele desbota contra o
painel escuro, que e o que se queria. O mesmo defeito estava na pagina
Islands desde a 0.522, na island desativada, e foi corrigido junto.

A ultima linha do painel saia cortada. A altura vinha de
`body.implicitHeight`, e com um Flow dentro a implicita e calculada antes
de ele quebrar as linhas. Passou a vir da altura real.

## 0.524 — o tema

`tests/cli/theme.sh` (29 medidas) roda OFFSCREEN, e nao contra shell
viva, e isso e a afirmacao do passo: o tema inteiro sai de dois arquivos
em disco, entao a CLI o responde com a shell fechada. Se ele precisasse
da shell no ar, nao serviria num script de arranque.

Ele chama o **matugen de verdade**. A imagem e gerada ali, com
imagemagick: um PNG versionado so para teste e peso morto, e uma imagem
do Theo tornaria o resultado dependente da maquina dele. Sem matugen ou
sem imagemagick, o script PULA em vez de falhar.

`tests/cli/theme-singleton.sh` (12 medidas) prova o outro lado: a CLI
escreve, a SHELL le. Sem ele o passo provaria so metade — o matugen.json
podia estar perfeito e o singleton Theme nunca abri-lo.

### Uma armadilha que custou caro

Um singleton do QML **so nasce no primeiro acesso**, e o FileView dele
carrega depois disso, de forma assincrona. Lendo `Theme.color()` direto
no disparo do Timer, o singleton nascia naquele instante e a cor saia da
reserva mesmo com o arquivo em disco perfeito — sempre, de forma
reprodutivel, e sem erro nenhum.

Parece defeito da shell e nao e: la o Config e lido no arranque pelo
IslandManager, muito antes de alguem perguntar uma cor. Um harness que
toca singletons tem de toca-los no `Component.onCompleted` e so ler
depois.

### O que o render pegou

Com 38 tokens, o Flow de fichas do controle `role` na pagina Pages passou
de duas linhas para DEZ, e a ultima fileira saia para fora do painel. O
orcamento de altura foi corrigido (`ROLE_ROWS`). Trinta e oito fichas em
fila continua sendo um controle ruim — isso e problema declarado da
0.525, que tem o mesmo em maior escala.

## 0.525 — a janela e as colunas

`tests/cli/settings-window.sh` (6 medidas) mede o tamanho da janela pelo
**compositor**, e nao pelo QML. A diferenca nao e detalhe: a Settings e
janela comum de Hyprland e nao camada (1d.6), entao ate aqui o compositor
a azulejava e o `width: 720` dela era simplesmente ignorado — 1878x1038
numa tela de 1920x1080. Um teste que perguntasse o tamanho ao QML teria
lido 720 e passado, com a janela ocupando a tela inteira.

Ele usa `NESTED_HYPR_CONFIG`, porque o config compartilhado do aninhado
de proposito nao puxa os arquivos que o vtnc gera — a mesma necessidade
que a 0.507 teve. As regras saem da CLI num `XDG_CONFIG_HOME`
descartavel, nunca no do Theo.

`tests/unit/settings-layout.test.mjs` cobre o empacotamento em colunas. A
medida que mais importa e que a altura devolvida e a coluna MAIS ALTA e
nao a soma: errar isso faria a pagina reservar o dobro da altura e rolar
sem precisar, que e o oposto do que as colunas vieram fazer.

## 0.526 — a shell puxa do tema

Duas medidas, e elas se cobrem porque sozinha nenhuma das duas bastaria.

`tests/qml/no-hardcoded-colours.sh` e grep, de proposito: a regra que o
Theo deu e sobre o TEXTO dos arquivos — "todos puxarem dos token e nao
declararem nada sozinhos" — e qualquer coisa mais esperta deixaria passar
o caso que importa, que e alguem escrever uma cor nova amanha por pressa.
Ele pegou 27 `color: "white"` que eu tinha deixado para tras depois de
trocar os hexadecimais, e e por isso que ele existe.

Mas contar texto nao prova que a cor LIGOU em coisa nenhuma.
`tests/visual/themed-render.sh` renderiza a mesma tela tres vezes — na
reserva, com um tema gerado de uma imagem, e no modo claro — e REPROVA
se duas sairem iguais. Se a troca nao tivesse ligado nada, o grep
passaria e este falharia.

### O que o render pegou, e o grep nao pegaria

A ficha SELECIONADA ficou com texto quase branco sobre o azul do
`primary`. Onde o fundo depende de `active`, o texto tem de depender
tambem: `overPrimary` quando aceso, `overSurface` quando nao. Sao quatro
fichas, e nenhuma delas e gosto — e contraste.

O botao "new island" perdeu o hover: ele tinha dois azuis escritos a mao
e o meu mapa colapsou os dois no mesmo token. Voltou como
`Qt.lighter(primary, 1.15)`, que acompanha o tema em vez de descolar
dele.

E tres paineis usavam a cor da JANELA onde queriam a cor de PAINEL:
sumiam contra o fundo no escuro e brilhavam demais no claro.
