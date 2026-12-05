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

### Crescer não remexe a colocação (0.528)

O primeiro corte disto trouxe um salto que só o render mostrou: como as
colunas são empacotadas pela altura — cada bloco vai para a coluna mais
curta no momento —, um painel que crescia mudava qual coluna era a mais
curta, e com isso **outro painel, que ninguém tocou, pulava de coluna**.

Por isso o `packColumns` separa duas alturas. `rows` é a altura de
**colocação**, sempre a fechada, e é só ela que decide a coluna; `grow` é
o quanto aquele painel está maior **agora**. Como `rows` não muda quando
o usuário abre uma linha, a coluna de cada painel fica parada, e o `grow`
entra depois empurrando para baixo apenas o que vem **abaixo dele na
mesma coluna**. A outra coluna não sente nada.

Quem for acrescentar outro controle que abre e fecha segue o mesmo par:
a altura fechada em `rows`, a diferença em `grow`. Somar tudo em `rows`
volta a trazer o salto.

## O Revert, e por que ele não é um desfazer (0.529)

A 6.3 pede Revert em toda página que não é a de Presets. Ele **não**
descarta edições não salvas, porque não existem: a Settings não tem
lógica própria e a CLI escreve direto no `config.json` (4b.4), então
todo clique já é permanente no instante em que acontece.

Revert volta ao **último preset aplicado**, e só a **fatia daquela
página**. Quando aquele preset não continha a fatia — o que a 6.2
garante que vai acontecer, porque salvar é parcial —, o botão fica
apagado **dizendo isso**, nomeando o preset. Sem preset aplicado nenhum,
todo Revert nasce apagado, e a página de Presets é a única que funciona
desde o primeiro minuto.

Ele entra num lugar só, em `withRevert()`, e não repetido em cada ramo
do `pageConfigFor`: o botão vai no **topo** e empurra o resto para baixo,
porque voltar atrás é sobre a página inteira, e não sobre o controle que
estiver mais perto dele.

## Services e About (0.532)

Com estas duas, as **dez páginas da 8.1 existem**.

A **Services** é a única tela da Settings que **não passa pela CLI**, e
isso é deliberado. A 6.3 manda a Settings não ter lógica própria e
chamar a CLI, e isso vale para **escrever config**. Aqui não há config
nenhuma: o que está ligado é estado vivo da shell, e a própria shell é a
fonte. O `vtnc service list` existe para um **terminal** perguntar, e por
baixo ele pergunta à shell por IPC — então esta tela, que roda dentro da
shell, pedir à CLI seria a shell perguntando a si mesma pela rua. O
primeiro render deste passo mostrou exatamente isso: *"Could not reach
the service registry."*

Ler direto tem um ganho que a volta não dava: a lista é um **binding**,
então acompanha sozinha. Trocar a page de uma island desliga services, e
a tela mostra isso acontecendo — não há botão de atualizar porque não há
retrato.

Isto só vale porque o module é do vtnc e carrega por caminho relativo.
Um module de terceiro veria uma **cópia** do registro, com a própria
contagem (4.14), e para ele a CLI seria mesmo o único caminho.

A **About** mostra versão, nível de API de plugin e, sobretudo, **os três
caminhos**: config, estado e plugins. A 6.5 separa o que o usuário pode
abrir à mão do que a shell opera, e sem esta página a única forma de
saber qual pasta é qual era ler o código. A versão vem do manifesto da
própria shell — duas fontes para o mesmo número divergem na primeira vez
que alguém esquece de atualizar uma delas.

O `vtnc.not-built` continua existindo como último caso, e hoje nenhum
nome chega nele.

## A ação de um widget, na página Pages (0.535)

A configuração do bloco 3b mora **dentro da página Pages**, na mesma
linha onde a face e as opções de um widget já são editadas, e não numa
tela própria: é o **mesmo objeto** sendo editado, e separá-lo faria o
usuário procurar o mesmo widget em dois lugares.

Por entrada que o module declara, duas coisas (3b.2):

- os **chips das ações** que o module oferece — vazio é normal, porque
  nenhum module do vtnc declara ação hoje: uma ação útil precisa de um
  alvo que só o usuário sabe;
- o **campo de comando livre**, confirmado com Enter. Escrever a cada
  tecla mandaria um comando pela metade para a CLI a cada letra.

Uma entrada **reservada** (3b.3) aparece **travada, com o motivo**.
Escondê-la faria o usuário procurar para sempre por uma configuração que
nunca vai existir.

Os **marcadores** disponíveis são mostrados uma vez por widget: o
usuário não tem como adivinhar que existem, e sem eles um comando teria
de citar a island pelo nome, amarrando a page a ela (20.16).

O chip grava a **ação pelo nome**, não o comando dela — se o module
mudar o que a ação faz, o widget acompanha.

A tela **recusa antes de escrever**, com a mesma função que a CLI usa na
escrita (`validateWidgetInputs`). Duas validações divergem, e divergir
aqui quer dizer a tela aceitar o que a CLI vai rejeitar.
