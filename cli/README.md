# cli

`vtnc <namespace> <nome> <verbo> [args...]` — a gramática da decisão 4b.2.
Para verbos sem alvo (`list`), a forma é `vtnc <namespace> <verbo> [args...]`.

- `set` escreve direto em `config.json` (decisão 4b.4), sem precisar da shell
  rodando — `core/Config.qml` capta a mudança ao vivo via `FileView`.
- `call`, `get` e `list` falam com a shell em execução pela IPC nativa do
  Quickshell (`qs ipc call`), registrada em `shell.qml` via `IpcHandler`.
  Por isso precisam da shell de pé.

`vtnc` sem argumentos inicia a shell (`qs -p <esta pasta>`). A pasta-mãe do
`cli/` dobra como a raiz da config do Quickshell, então a CLI nunca precisa
ser avisada se está falando com `vtnc-dev` ou `vtnc`.

Os sete namespaces de topo da decisão 4b.3 todos aparecem em `vtnc help`;
hoje só `island`, `page` e `service` têm verbo — os outros (`widget`,
`monitor`, `preset`, `theme`) existem só para a lista não ficar incompleta
depois.

`set` em island valida antes de escrever: chave desconhecida ou valor que
aponta para algo que não existe (uma page inexistente, uma camada que não é
`background`/`bottom`/`top`/`overlay`) é recusado com erro e `config.json`
fica como estava — nunca escreve um config que a própria shell não
conseguiria ler de volta (o princípio por trás da decisão 5.4, aplicada
aqui ao `set`, não só ao Settings).

As chaves aceitas por `set` em island são uma lista fechada (decisão
0.502i): `page`, `layer`, e — desde a 0.503, para a página Islands da
Settings — `anchor`, `offset` e `size`. As três últimas são objetos, não
escalares, então chegam como um único argumento JSON
(`set anchor '{"top":true,"left":true}'`); `core/config-shape.mjs` faz o
parse e valida o formato antes de qualquer coisa chegar perto do arquivo.

Desde a 0.504, `gap` entrou na mesma lista: um número inteiro só, nunca
quatro lados (decisão 2d.3) — `vtnc island bar set gap 2`. É o gap exclusivo
que soma ao retângulo da island na hora de pedir a reserva de espaço ao
Hyprland; ver `island/README.md` para a conta.

Desde a 0.505, `autohide` (booleano) e `autohideMode` (`always`/`window`/
`fullscreen`) também entraram na lista — `vtnc island bar set autohide true`,
`vtnc island bar set autohideMode window`. Os dois são sobrescritas
opcionais: ausentes, a island usa o valor global.

Desde a 0.506, o gatilho mora na page, não na island (decisão 1b.5):
`vtnc island <nome> call` não existe mais — a CLI recusa com uma mensagem
dizendo para onde foi, em vez de falhar na IPC sem explicação. A forma
certa é `vtnc page <nome> call <island>`, que empilha `<nome>` por cima da
idle do `<island>` (até 5 de fundo, decisão 1e.2). Desempilhar é por
island, não por page — `vtnc island <nome> end` tira um nível (volta à
anterior, ou à idle quando a pilha esvazia); é o mesmo verbo que Esc,
clique-fora, o × do popup e o tempo do popup chamam por baixo
(`core/IslandState.end`, ver `island/README.md`).

O namespace `autohide` (0.505) é global, sem nome de alvo — a mesma gramática
de `page list`/`service list`: `vtnc autohide set <chave> <valor>` aceita
`enabled`, `mode` e `distance` (decisão 12.4: a distância de gatilho é
global, nunca por island — é ela que decide qual das duas animações do
autohide uma island recebe, ver `island/README.md`); `vtnc autohide list`
devolve o objeto global inteiro. `fade`, `slideSpeed` e `shrinkSize` também
moram em `config.autohide`, mas não ganharam verbo aqui nem controle na
Settings nesta etapa — só o que o passo pediu explicitamente
(`autohide`/`autohideMode`/distância) entrou na CLI; os três ficam editáveis
só à mão no `config.json` por enquanto.

## O namespace `hyprland` (0.507)

Global, sem nome de alvo, igual ao `autohide`. `vtnc hyprland set <chave>
<valor>` aceita duas chaves:

- `enabled` — **o consentimento** (decisão 10.3b). Falso por omissão.
  Enquanto for falso, **nada** é escrito sob `~/.config/hypr/vtnc`, não
  importa o que `keybinds` tenha: a Settings continua editando a lista à
  vontade e o `config.json` recebe tudo; só a geração é que está trancada.
- `keybinds` — a lista inteira de uma vez, num só argumento JSON (do mesmo
  jeito que `anchor`/`offset`/`size` viajam para o `island set`). Cada
  entrada é `{ key, commands, enabled, description }` (decisão 7.5), onde
  `commands` é uma **lista** e o `enabled` de dentro é o liga/desliga
  daquele atalho — não tem relação com o consentimento global acima.

`vtnc hyprland list` devolve o objeto global. `vtnc hyprland generate`
escreve `~/.config/hypr/vtnc/keybinds.lua` e roda `hyprctl reload`; é o
único verbo da CLI que faz isso, e é ele que `core/HyprlandSync.qml` dispara
da shell em execução a cada mudança. Chamar à mão é inócuo e sempre
permitido — sem consentimento ele não faz nada e diz por quê.

### A linha que o usuário tem de colar

O vtnc é dono apenas da própria pasta (decisões 7.2/10.3b), então ele
**nunca** edita o `hyprland.lua` de ninguém. Quem liga o arquivo gerado à
config do Hyprland é o usuário, uma vez só:

```lua
pcall(require, "vtnc")
```

Ela nomeia o **`init.lua`** do vtnc, não um arquivo específico: é o vtnc que
decide, lá dentro, quais partes puxar. Quando um passo futuro gerar regras de
janela ou de layer, elas entram atrás desse init e o usuário **não reedita o
`hyprland.lua` de novo**. O `require` do Hyprland resolve a partir da pasta
da config (`require("vtnc")` acha `<config>/hypr/vtnc/init.lua`) e **não**
fica em cache entre `hyprctl reload`s — mudar um keybind surte efeito na
hora. A página Keybinds mostra essa linha, porque sem ela tudo parece ter
funcionado e nenhum atalho vincula.

**A linha vai no fim do `hyprland.lua`, depois da configuração do próprio
usuário.** O Hyprland aplica a config em série, e um erro de Lua aborta dali
para baixo preservando tudo o que já foi aplicado: com a linha no fim, uma
falha do vtnc nunca custa um atalho do usuário. O modo de emergência — aquele
em que sobram só `SUPER+Q`, `SUPER+R` e `SUPER+M` — só aparece quando o erro
acontece **antes de qualquer bind ter sido registrado**, que é precisamente o
que a posição no fim impede. Os dois casos estão medidos; ver
`tests/README.md`. O `pcall`, então, não é proteção contra catástrofe: é só
para o Hyprland não reclamar de um arquivo ausente enquanto o consentimento
estiver desligado.

### O unbind

O arquivo gerado desvincula, antes de vincular, **somente** as teclas que
aparecem na lista do vtnc (decisão 7.4) — a tecla que o usuário vinculou por
conta própria, em qualquer lugar fora da pasta do vtnc, nunca é nomeada ali,
logo nunca é tocada. O unbind vem primeiro por dois motivos: desligar um
atalho de fato o tira do compositor em vez de deixar um bind velho do
`reload` anterior, e uma tecla reaproveitada não termina vinculada duas
vezes. Desvincular uma tecla que não estava vinculada é inócuo.

## O namespace `page` ganha verbos (0.508)

Ate a 0.507 o `page` so tinha `call`, `get` e `list`. Agora tem tambem:

- `vtnc page <nome> create` — uma page vazia, com a grade padrao. Recusa se
  ja existir, em vez de apagar a que estava la.
- `vtnc page <nome> delete` — apaga a page. Devolve `{"deleted": ...,
  "nowEmpty": [...]}` dizendo **quais islands ficaram sem ela**.
- `vtnc page <nome> set grid '{"cols":12,"rows":6}'`
- `vtnc page <nome> set widgets '[{"module":"vtnc.clock","cell":{"x":0,"y":0,"w":6,"h":2}}]'`

As duas chaves viajam como um argumento JSON so, do mesmo jeito que
`anchor`/`offset`/`size` do island e `keybinds` do hyprland. `widgets`
substitui a lista inteira: a page e **dona** das instancias (decisao 6.1),
entao trocar a lista e a operacao natural, e mexer numa page muda **todas**
as islands que a usam, ao vivo. Isso e intencional, nao efeito colateral.

Uma celula precisa dos quatro numeros inteiros (`x`/`y` a partir de 0,
`w`/`h` a partir de 1) e o validador recusa o resto antes de encostar no
`config.json`: sem `w`/`h` o widget nasceria invisivel e sem `x`/`y`
empilharia no canto — os dois parecem "o botao nao fez nada" para quem esta
usando.

`create` e `delete` so existem neste namespace, do mesmo jeito que
`generate` so existe no `hyprland`; nos outros a CLI recusa dizendo isso, em
vez de deixar a chamada morrer dentro da IPC.

### Apagar uma page em uso

`delete` **nao mexe nas islands** de proposito. Elas continuam apontando
para um nome que nao existe mais, e quem desenha o estado empty nesse caso e
a shell (decisao 14.3): a island vira uma bolinha de 2x2 celulas. Mexer nas
islands aqui faria a CLI reescrever configuracao que o usuario nao pediu
para mudar, e ainda perderia o nome que ele tinha escolhido. A bolinha serve
tambem para a island recem-criada que ainda nao veste nada.

A reserva de espaco encolhe junto com a bolinha, porque as duas saem do
mesmo retangulo (`Grid.emptyStateIsland`): uma island vazia que seguisse
reservando quarenta celulas empurraria as janelas do usuario por nada, e ele
nao teria como ver o porque.


## Trocar a face de um widget (0.509)

Nao ha verbo novo. A face de uma instancia e um campo dela, entao trocar o
face e reescrever a lista da page, do mesmo jeito que mover um widget:

```sh
vtnc page dash set widgets '[{"module":"vtnc.clock","face":"compact","cell":{"x":0,"y":0,"w":6,"h":2}}]'
```

`face` continua **opcional**: sem ele a instancia veste o `defaultFace`
declarado no meta do module (ver `../modules/README.md`). Um nome que nao
existe naquele module tambem nao quebra nada — a shell cai no padrao em vez de
deixar o widget sumir, porque o `config.json` e um arquivo que o usuario
edita a mao.

O `vtnc island <nome> get` passou a devolver `widgets`, com o `module` e o
`face` de cada instancia **como a shell os resolveu** — nao como o
`config.json` os escreveu. E o que torna a troca observavel de fora sem
olhar um pixel, pelo mesmo motivo que `mirrors` (0.506) e `widgetCount`
(0.508) existem.

## As opcoes de face (0.510)

Tambem nao ha verbo novo: as opcoes sao campo da instancia, entao viajam
dentro do `page <nome> set widgets`, guardadas **por nome de face**
(decisao 4.4):

```sh
vtnc page dash set widgets '[{"module":"vtnc.clock","face":"digital",
  "cell":{"x":0,"y":0,"w":6,"h":2},
  "options":{"digital":{"fontSize":32},"compact":{"showSeconds":true}}}]'
```

O validador recusa, com o motivo, o que a face nao pediu — numero fora do
`min`/`max`, escolha fora da lista, papel de cor que nao existe, texto
acima do teto (decisao 3.4d: quem decide e a shell, nao a face):

```
invalid widgets: option "fontSize" of face "digital" on vtnc.clock: precisa estar entre 8 e 72
```

Duas coisas ele **nao** recusa, de proposito: opcoes guardadas debaixo de
uma face que nao existe mais, e uma chave que a face deixou de declarar.
As duas sao a memoria da 4.4 — recusa-las faria "trocar de face e voltar"
perder tudo. O que elas nao fazem e chegar à face, que so recebe o que
declarou.

O `vtnc island <nome> get` devolve, em cada widget, as `options` **como a
shell as resolveu**: o guardado quando serve, o default declarado quando
nao. Os papeis de cor saem pelo nome, nao ja virados cor — a tabela de
cores e provisoria (3.4c) e nenhum teste deve depender dela.

## A CLI de um plugin (0.514)

A fronteira de um plugin cabe em dois verbos, dentro da gramática de
sempre — nenhum verbo novo foi inventado:

| | |
|---|---|
| `vtnc plugin <id> set enabled false` | para de carregar, **guardando** o que ele já tinha configurado |
| `vtnc plugin <id> set <chave> <valor>` | escreve em `plugins["<id>"].settings`, e em lugar nenhum mais |
| `vtnc plugin <id> delete` | remove tudo: subárvore, pasta de estado, instâncias nas pages, e a pasta do disco |

O valor de `set` entra como JSON quando for JSON válido e como texto
quando não for — um plugin guarda número, lista e objeto, e exigir aspas
em tudo tornaria a CLI insuportável de digitar.

`delete` é a única coisa irreversível desta ferramenta, então ela recusa
três casos antes de apagar: o plugin embutido (ele **é** a shell), um id
que não existe, e uma pasta cujo caminho real cai fora da pasta de
plugins. O terceiro existe porque quem desenvolve um plugin costuma
**linká-lo** para dentro da pasta em vez de copiá-lo; seguir o link
apagaria o repositório de trabalho dele. A conferência resolve o link
antes de comparar.

Desabilitar e remover são coisas diferentes de propósito (decisão 4.3):
desabilitar não apaga nada, nem as instâncias nas pages, e religar traz
tudo de volta como estava.

## O namespace que um plugin declara para si (0.515)

O id de um plugin **é** um namespace da CLI, na mesma gramática de sempre:

| | |
|---|---|
| `vtnc shapes list` | os comandos que o plugin declara, com o resumo de cada um |
| `vtnc shapes beat call` | roda um |
| `vtnc shapes beat get` | lê o estado de um |

Um plugin só pode declarar **`call` e `get`**. `set` fica em
`vtnc plugin <id> set`, que grava no arquivo sem a shell no ar (4b.4) —
deixar o plugin declarar o próprio `set` daria duas grafias para a mesma
escrita, e a segunda passaria pela shell. E `list` é sempre da shell: ela
lista o que o manifesto declara, e um plugin não poderia redefini-la sem
esconder os próprios comandos.

**Os comandos moram no `meta.json` do service**, porque é o service que os
atende:

```json
{ "service": "pulse", "title": "Pulse", "component": "Pulse.qml",
  "commands": [
    { "name": "beat", "verbs": ["call", "get"], "summary": "Bate uma vez" }
  ] }
```

e o service ganha uma porta só para eles:

```qml
function cli(name, verb, args) { ... }
```

A shell confere o nome e o verbo contra o manifesto **antes** de chegar
nessa função, então o plugin não precisa validar — só atender. O que ele
devolver volta pela CLI como JSON, dentro de `{"ok": ...}`; se a função
lançar, volta `{"error": ...}` e a shell não cai junto.

Os nomes de comando são únicos **dentro do plugin**, não dentro do
service: na CLI eles aparecem como `vtnc shapes beat`, sem dizer de que
service vieram.

### O que acontece se ninguém estiver segurando o service

Um service só vive enquanto um widget visível precisa dele (5.2). Se o
comando chegar e ninguém o estiver segurando, a chamada **ergue o service
pela mesma contagem de sempre** e o solta no fim — nada de caminho
paralelo. Na prática:

- **com um widget na tela:** o comando acha a instância que o widget já
  segura, e o que ele mudar fica;
- **sem widget nenhum:** o service é construído para a chamada e desmontado
  depois, então estado não sobrevive de um comando para o outro.

O segundo é o que o temporizador de inatividade do `oq-service-churn` vai
mudar quando chegar. Está medido em `tests/cli/plugin-commands.sh` dos dois
lados, para que a mudança apareça como uma falha de teste e não como
surpresa.

### Um id que a CLI já usa é recusado

O id de um plugin é o namespace dele, então um plugin chamado `island`,
`page`, `service`, `plugin`, `help` — qualquer um dos namespaces da 4b.3 —
**não carrega**, e o motivo fica escrito em `vtnc plugin <id> get`. Deixar o
embutido ganhar em silêncio seria pior: os comandos do plugin ficariam
inalcançáveis e nada diria por quê.

## O banco de extensões (0.517)

| | |
|---|---|
| `vtnc bank refresh` | traz o índice e os previews do banco para o disco |
| `vtnc bank list` | o que o banco oferece, lido da cópia local |
| `vtnc bank shapes get` | uma entrada, com o que aquele plugin declara |
| `vtnc bank shapes install` | mostra o que ele declara e **não** instala |
| `vtnc bank shapes install --yes` | instala |

**Estes são os únicos comandos do projeto inteiro que tocam a rede**, e a
invariante que os acompanha é mais forte do que parece: **a shell nunca
abre socket.** A página Plugins desenha a partir do que estes comandos já
deixaram em disco. Nada é buscado no arranque — a atualização só acontece
quando alguém pede (decisão do Theo em 2026-12-01).

### Por que o banco contém o código

O Theo aprova cada plugin e decidiu **não fixar versão**. As duas coisas
só convivem se o banco contiver o código: aprovar é o próprio merge, e o
que ele mesclou é literalmente o que o usuário baixa. Se o banco apenas
apontasse para o repositório de cada autor, sem fixar commit, a aprovação
seria de um alvo móvel — revisado hoje, trocado amanhã, e o usuário
baixando o que ninguém viu. É por isso que `created` e `updated` no índice
dizem a verdade: eles falam do que está **no banco**.

### O que `refresh` traz, e o que não traz

Um clone **raso e esparso**, trazendo só `index.json` e `previews/` — mais
as pastas dos plugins que já estão instalados. A página Plugins desenha o
banco inteiro sem baixar plugin nenhum; a pasta de um plugin só vem quando
ele é instalado. O banco cresce com o tempo e ninguém precisa da coleção
inteira para instalar um widget.

Atualizar é `fetch` mais `reset --hard`, e **não** `pull`. Dois motivos, os
dois medidos: num clone raso o `pull --ff-only` recusa com *"Not possible
to fast-forward"* assim que o banco ganha um commit novo; e a cópia local
é cache, nunca editada, então não há nada para preservar numa fusão.

### `--yes` e a decisão 4.5

A 4.5 manda a instalação mostrar as capacidades **antes de confirmar**.
Sem `--yes`, `install` imprime o que o plugin declara e para. A página
Plugins mostra isso no cartão, com o botão **abaixo** da declaração, e só
então chama com `--yes`. A tela decide quando perguntar; a CLI garante que
alguém perguntou.

O que o plugin declara é **declaração do autor**, não medida da shell. A
4.6 é explícita: a confiança vem da revisão, não de jaula.

### O banco é instalação, não carregamento

O plugin baixado é **copiado** para `~/.local/share/vtnc/plugins/<id>/` —
cópia, não link, porque o usuário tem de poder mexer no que baixou e
porque a remoção da 0.514 recusa seguir link para fora dali. Dali em
diante ele é um plugin como qualquer outro, achado pela varredura de
sempre. O banco não é um caminho paralelo de carga.

## Criar e apagar island (0.521)

```
vtnc island create              uma island nova, com nome automático
vtnc island barra create        uma island nova chamada "barra"
vtnc island barra delete        apaga; a page que ela vestia fica
```

Até a 0.521 uma island só existia se alguém a escrevesse no `config.json`
à mão. A Settings sabia editar islands e não sabia fazer uma, então uma
instalação nova — com `"islands": []` — mostrava a página Islands com
apenas o botão global de autohide, e a shell inteira parecia não
funcionar.

### Como uma island nova nasce

Ancorada no topo, na camada `top`, e **sem page**. Sem page ela desenha o
estado empty da decisão 14.3: a bolinha de 2×2, visível e clicável. É de
propósito — escolher a page é o gesto seguinte do usuário, e adivinhar uma
page existente faria a island nova aparecer vestida de outra coisa
qualquer. O que não podia acontecer é ela nascer invisível: o usuário
clica em "new island", nada muda na tela, e conclui que o botão quebrou.

### O nome

Sem argumento, o nome é automático (decisão 14.1) e a CLI o imprime — é
por ele que todo o resto se chama depois. Ele segue a mesma regra de
segmento que um id de plugin: minúsculo, começando por letra, só letras,
números e hífen. Um nome com espaço funcionaria dentro do JSON e
quebraria na linha de comando, que é o pior dos dois mundos.

O nome automático procura o primeiro livre, e não conta quantas existem:
apagar a `island2` e criar outra devolveria um nome já usado.

### Apagar

Ao contrário de `plugin delete` (0.514), aqui não há nada mais para
apagar: uma island é uma entrada da lista e só isso. A **page continua
existindo** — ela é reutilizável (1b.3) e pode estar vestida por outras
islands; apagar a page junto destruiria trabalho que ninguém mandou
destruir. A saída diz qual page a island vestia, para quem quiser limpar
depois.

Desativar, que guarda tudo e só tira da tela (decisão 14.4), é outro
verbo e outro passo. Aqui apaga mesmo. Na tela, o botão pede confirmação
trocando o próprio rótulo para "really remove?", e desarma sozinho em
quatro segundos.

### Um limite conhecido

`vtnc island <nome> set page ""` é recusado, porque nenhuma page se chama
`""`. Então, depois de vestir uma island, não há caminho de volta para o
estado empty a não ser apagar e criar de novo. Não é defeito desta
mudança — `set page` sempre foi assim — mas só agora passou a ser
alcançável, porque só agora islands nascem sem page. Fica medido em
`tests/unit/island-create.test.mjs` para a 0.522 resolver.

## Renomear, duplicar e desativar (0.522)

Fecha o bloco 14.

```
vtnc island barra rename topo          renomeia, e diz quais keybinds quebram
vtnc island barra duplicate            uma cópia ao lado, vestindo a mesma page
vtnc island barra set enabled false    fora de cena, tudo guardado
vtnc island barra set page ""          de volta ao estado empty
```

### Renomear avisa; ele não adivinha

A 14.1 manda renomear *"com cuidado para atualizar a CLI corretamente e
**avisar** o usuário de que a CLI procura esse nome"*. A saída traz
`keybindsToFix`: as teclas dos keybinds cujos comandos citam o nome
antigo. A tela mostra isso **ao abrir** o campo de renomear, e não depois
— avisar quando já não dá para desistir não é aviso, é notícia.

O que a CLI **não** faz é reescrever esses comandos. Um keybind guarda
texto livre (7.5): sair trocando pedaço de string dentro dele acertaria
`vtnc island barra call dash` e estragaria um comando dentro de aspas, um
`sh -c`, ou um script que recebe o nome como argumento. A detecção casa
`island <nome>` como palavras inteiras, então renomear `barra` não acusa
quem cita `barraca`.

### Duplicar muda só o nome e a posição

Exatamente o que a 14.5 pede. A cópia veste a **mesma** page — ela é
reutilizável (1b.3), e duplicar a page junto criaria dois lugares para
editar o que o usuário pensa como uma coisa só.

O nome ganha `-copia`, e não `_copia` como a 14.5 escreve: sublinhado não
passa na regra de segmento da 14.7, e entre seguir a letra e manter o nome
chamável pela CLI, o nome chamável ganha. Uma cópia da cópia vira
`-copia2`.

A posição procura um lugar livre perto da original, porque islands não se
sobrepõem (1c.6) e mesma âncora com mesmo deslocamento é exatamente
sobreposição. Desce no eixo que a âncora deixa livre, uma altura por vez,
para a cópia encostar na original; ancorada em baixo, ela sobe, porque
somar iria para fora da tela.

### Desativar guarda tudo

A 14.4 em letras: *"só não aparece nem responde à CLI"*. Então uma island
desativada some do `island list`, não é criada na tela (nem reserva zona
exclusiva, nem segura service — uma island invisível que ainda empurra as
janelas do usuário seria pior do que nenhuma), e `page call` nela não faz
nada.

Mas `island get` **diz que ela está desativada**, em vez de fingir que não
existe: `no such island` mandaria o usuário procurar um erro de digitação
que não há, e ele tem como religá-la. Uma island sem o campo conta como
ligada, pelo mesmo motivo que um plugin sem entrada conta como habilitado
(4.3).

### Desvestir

`set page ""` passou a ser aceito. Era o limite medido na 0.521: vestir
uma island não tinha volta a não ser apagando e criando de novo. Uma page
que não existe continua recusada — vazio é um estado, erro de digitação
não é.

## Os monitores (0.523)

```
vtnc monitor list                     telas ligadas + telas configuradas
vtnc monitor DP-1 get                 uma só
vtnc monitor DP-1 set factor 1.25     a célula fica mais fina nessa tela
vtnc monitor DP-1 set policy only     all · block · only
vtnc monitor DP-1 set islands '["barra"]'
```

Dois assuntos que estavam decididos desde o começo e que **ninguém podia
escrever**: o fator de célula por tela (2c.1), lido por `core/grid.mjs`
desde a 0.501 e escrito por nada no projeto, e a política de islands por
tela (1c.4).

### O fator

A célula base global vezes este número, por tela — *"ajuste fino em cima
da escala do Hyprland"* (2c.1). Islands e widgets continuam medidos em
células, então o layout é o mesmo em qualquer tela; muda só quanto vale
uma célula.

É recusado fora de `0 < fator ≤ 4`. Zero some com a shell e negativo
inverte a geometria — os dois irrecuperáveis sem editar o JSON à mão, que
é o que esta etapa veio evitar. Acima de 4× uma island de 40 células não
cabe em tela nenhuma que exista hoje.

O botão da página anda de 0,05 e mostra o pixel resultante ao lado: o
fator sozinho não quer dizer nada.

### A política

As três da 1c.4, palavra por palavra: *"mostrar todas as islands,
bloquear as de sua escolha ou permitir apenas as de sua escolha"*. Três
modos e **uma** lista, não duas — uma lista de bloqueio e outra de
permissão ao mesmo tempo criariam um caso em que as duas discordam, e
aquela tela não teria resposta.

**Um monitor sem configuração aceita tudo.** É por isso que `monitors: {}`
é o padrão: plugar uma tela nova não pode fazer a shell sumir dela até
alguém configurar. Mesmo princípio da 4.3 para plugins — existir já é
querer.

A política e o `enabled` da island são **duas peneiras em sequência**, não
uma escolha: `only dock` numa tela não religa uma dock que você desativou.

Nomear uma island que não existe é recusado. Uma lista com um nome errado
não avisa nada sozinha — ela simplesmente não faz o que você queria, e
você procura o defeito em outro lugar.

### O nome do monitor não é conferido

De propósito. Configurar uma tela que não está ligada agora tem de
funcionar, senão não dá para preparar o laptop para a mesa de casa sem
estar nela. O `list` junta as duas coisas e marca `connected: false` em
quem está configurado e desplugado, em vez de escondê-lo — uma
configuração que some da tela parece perdida.

`monitor list` é o único `list` do projeto que conta algo que **não** está
no `config.json`, e por isso é IPC: só a shell tem `Quickshell.screens`.

Ele devolve `listed` (a lista que você escreveu) e `islands` (quem de fato
aparece ali, depois da política e do `enabled`) com nomes diferentes de
propósito: com um só, a tela não teria como mostrar "você bloqueou estas"
ao lado de "estas estão aqui".

## O tema (0.524)

```
vtnc theme generate ~/wall.png        roda o matugen e guarda a saida
vtnc theme list                       os 38 tokens, nos dois modos
vtnc theme primary get                um so
vtnc theme primary set dark "#ff0000" cor fixa
vtnc theme primary set dark tone:primary:90
vtnc theme primary set dark light:primary
vtnc theme background set dark oled
vtnc theme primary set dark           volta ao automatico
vtnc theme set mode light             o modo da shell
vtnc theme set scheme scheme-vibrant  como o matugen le a imagem
```

A decisao 3.4c dizia, em letras, que os sete papeis de cor dela valiam
*"ate o bloco de Appearance existir"*. Esse bloco nunca tinha sido
desenhado — nao ha bloco 20 nos 19. O Theo fechou o desenho em
2026-12-01: **o padrao de fabrica e o preset dele, que usa matugen, e o
usuario personaliza cada token como quiser.**

### Nada disto passa pela IPC

E a afirmacao do passo, nao uma economia. O tema inteiro sai de dois
arquivos em disco — o `config.json` e a saida do matugen — entao a CLI o
responde **com a shell fechada**. Uma pergunta sobre cor que so o
processo da shell soubesse responder seria a 6.3 ao contrario, e
quebraria `vtnc theme list` num script de arranque, que e justamente onde
ele serve.

A shell nao precisa ser avisada: o `Config` e o `Theme` vigiam os dois
arquivos e repintam sozinhos.

### Quem roda o matugen

A CLI, e so quando alguem pede. A shell nunca abre processo externo — a
mesma divisao do banco da 0.517, e a 4.17 levada adiante: um processo
aberto pela shell roda antes de a tela aparecer e falha onde ninguem ve.

Duas coisas **medidas** contra o matugen 4.2.0, nao supostas:

1. Os sinalizadores sao **globais** e vem antes do subcomando. Depois de
   `image` eles sao recusados.
2. Sem `--prefer`, numa imagem com mais de uma cor candidata, o matugen
   quer escolha do usuario e **recusa se nao detectar terminal**. Como
   quem chama isto quase sempre e um botao da tela, sem terminal nenhum,
   a preferencia e obrigatoria — sem ela o caso comum falharia e so o
   caso de teste passaria. Escolhemos `saturation`: de um papel de
   parede, a cor que vira acento deve ser a mais viva.

A saida vai inteira para a pasta de **estado** (criterio 6.5: ninguem
abre este arquivo a mao), e e trocada, nao mesclada — ela e a saida de
UMA imagem, e misturar duas daria um tema que nenhuma delas produz.

### Como um token vira cor

Tres degraus, nesta ordem: o **spec** que o usuario escolheu, o **papel
M3 padrao** do token, a **cor de reserva**.

| spec | o que faz |
|---|---|
| `light:<papel>` / `dark:<papel>` | um papel do matugen, de qualquer um dos dois esquemas |
| `tone:<paleta>:<tom>` | um tom de paleta |
| `#rrggbb` | cor fixa |
| `oled` | preto puro no escuro, branco puro no claro |
| vazio | automatico |

A reserva existe porque uma shell que nasce invisivel ate alguem gerar um
tema nao e uma shell. E e por isso tambem que um spec que nao resolve —
um papel que aquela imagem nao produziu — **cai no padrao** em vez de
virar vazio.

`follows` faz um token herdar outro enquanto nao tem spec: a moldura da
tela segue o fundo, para quem nunca abrir a pagina nao ficar com uma
borda de cor errada.

### O que se recusa, e o que nao

Recusa-se a **forma** errada de um spec, que nunca vai resolver. Nao se
recusa um papel que a imagem de **hoje** nao tem: ele pode vir na proxima
imagem, e recusar impediria configurar o tema antes de gerar.

Limpar um token **apaga a chave** em vez de guardar `""`. A subarvore
guarda as excecoes; uma chave vazia seria uma excecao que nao e excecao,
e se acumularia em 38 por modo com o usuario experimentando.

## As regras de janela (0.525)

O vtnc passou a gerar um segundo arquivo ao lado dos keybinds:
`~/.config/hypr/vtnc/windows.lua`. Ele nao tem comando proprio — sai
junto do `vtnc hyprland generate`, pelo mesmo portao de consentimento
(10.3b): nada e escrito sem `hyprland.enabled`.

E a prova de que a 7.6 funciona: o `init.lua` passou a puxa-lo sozinho, e
quem colou `pcall(require, "vtnc")` no hyprland.lua nao reeditou nada.

Hoje ha uma regra so, e ela e **necessaria**, nao gosto. A Settings e
janela comum e nao camada (1d.6), entao o Hyprland a azuleja: o tamanho
que ela pede e ignorado e ela ocupa a tela inteira — medido em 1878x1038
numa tela de 1920x1080. Sem flutuar, nenhum tamanho que a shell escolha
significa coisa alguma.

Ela leva `center = true` junto do `float`, porque **flutuar nao
posiciona**.

Vale contar como isso foi medido, porque quase virou uma conclusao
errada. No compositor aninhado a janela nascia em 1275,-42 — fora da
tela — e eu tomei isso por defeito. O Theo desconfiou e mandou medir na
tela dele: la ela sai em 640,270, centro exato de 2560x1440, e sai assim
**ate sem a regra**. O 1275,-42 era artefato do aninhado.

A regra fica mesmo assim, e o motivo e o outro lado da mesma medida: "ate
sem a regra" vale para a maquina do Theo, nao para uma instalacao limpa.
No aninhado, que roda um Hyprland de configuracao padrao, a mesma janela
e AZULEJADA em tela cheia. A regra e o que torna o comportamento igual
para todo mundo.

Dois avisos para quem for mexer nisto:

- `center` **nao aparece** numa varredura de strings do binario do 0.57 e
  funciona. Nesta versao a lista de chaves de regra nao se levanta do
  binario, que e para onde o AGENTS.md manda enquanto o wiki devolve 404.
- `hyprctl dispatch` **nao aplica** uma regra: ele so aceita dispatcher
  ou funcao Lua, e devolve "expected a dispatcher". Para experimentar uma
  regra, ela tem de entrar num arquivo de config e passar por um reload.

A regra casa **classe E titulo**. Medido: toda janela do Quickshell se
apresenta como `org.quickshell` — a do vtnc, a de qualquer outra
configuracao que a pessoa rode, a da 0.4. Uma regra so pela classe
flutuaria janelas que nao sao nossas, que e exatamente o dano que a 10.3
proibe. O titulo "vtnc Settings" virou, por isso, parte do contrato:
muda-lo solta a regra sem aviso nenhum.

## Aviso e sucesso: dois tokens que o M3 nao tem (0.526)

A tela precisa de um ambar para aviso e um verde para "ligado", e **nem o
M3 nem o matugen entregam nenhum dos dois**. Medido, nao suposto:

- dos 50 papeis que o matugen 4.2 devolve, `error` e o unico semantico;
- o `base16` dele, que por convencao teria laranja em `base09` e verde em
  `base0b`, **nao preserva matiz**: na imagem de teste o "vermelho" saiu
  roxo e o "laranja" saiu azul. O unico outro backend e o `wal`.
- a documentacao do M3 confirma `error` como unico papel de estado, e
  **prescreve** criar papeis proprios para os demais.

Entao `warning`, `overWarning`, `success` e `overSuccess` entraram como
tokens, e a lista foi de 38 para **42**. Mesmo caminho de `frame` e
`tintedBackground`.

O limite, dito em voz alta: diferente dos outros 38, estes **nao
acompanham o papel de parede** sozinhos. Derivar um ambar e um verde da
imagem exigiria gerar paleta tonal propria em HCT. Eles nascem na reserva
e o usuario aponta para onde quiser, como qualquer outro token. Por isso
eles tem `noRole`: sem isso o spec padrao deles seria `error`, e todo
aviso sairia vermelho-de-erro — exatamente o sinal que a cor existe para
NAO dar.

## `vtnc preset` — o bloco 6

```
vtnc preset list                          tudo: os de fábrica, os do usuário,
                                          as partes possíveis e o que está aplicado
vtnc preset get                           só o aplicado, com o motivo de cada Revert
vtnc preset <nome> get                    um preset
vtnc preset <nome> save ['["islands"]']   salva a config atual; sem argumento, TUDO
vtnc preset <nome> apply
vtnc preset <nome> delete
vtnc preset revert <parte|Página>         devolve aquela fatia ao último aplicado
```

Tudo isto funciona **com a shell fechada**, e isso não é economia de
teste: é a afirmação do passo. Um preset é um arquivo, e se `apply`
exigisse a shell no ar ele não serviria no arranque — que é exatamente
onde a 14.2 vai precisar dele.

**As partes** são `appearance`, `islands`, `pages`, `monitors`,
`keybinds` e `plugins`, e cada uma junta as chaves de config que uma
página da Settings edita. O `revert` aceita tanto a parte (`islands`)
quanto o nome da página (`Islands`), para um comando digitado à mão não
exigir saber a tradução.

**Uma parte salva vazia é diferente de uma parte não salva**, e é nisso
que a 6.2 inteira se apoia: um preset que salvou `islands` sem nenhuma
island, ao ser aplicado, **apaga** as islands; um que não salvou
`islands` deixa as que houver. Por isso a lista de partes é guardada
explicitamente ao lado dos dados, em vez de deduzida das chaves
presentes.

**A pasta de fábrica** fica dentro da pasta da shell, read-only (6.4):
"assim é impossível de corromper, que é o ponto dele". A CLI nunca
escreve lá — nem com `save`, nem com `delete`. Hoje ela nasce **vazia**,
e a maquinaria funciona vazia: o Theo vai criar os presets de fábrica com
o próprio vtnc depois que a shell estiver estilizada, e um deles será o
padrão e o fallback (20.9). Um preset do usuário com o mesmo nome de um
de fábrica **ganha**, e o de fábrica continua intocado no disco — é o que
deixa alguém partir de um de fábrica e salvar por cima sem perder o
original.

## `vtnc dependency` — o bloco 5, sem o portão

```
vtnc dependency list [distro]     o que os plugins ligados precisam, e se existe
vtnc dependency <nome> get [distro]
```

**Isto nunca recusa nada.** A 5.4 original mandava não aplicar a config
quando faltasse algo, e a 5b.4 existia só para dar para onde voltar
depois dessa recusa. O Theo substituiu as duas em 2026-12-04: nas
palavras dele, se alguém quiser rodar o vtnc sem Hyprland, *"mesmo q
pareça ridículo, a nossa cli não vai fazer nada contra"*. A saída diz
isso em campo próprio (`"blocking": false`) **e** em palavras no resumo,
porque quem ler um `found: false` num script precisa saber que não é
motivo para parar.

**Dois tipos**: `command` (um binário no PATH) e `font` (uma família que
o fontconfig ache). **Pacote não é um tipo** — verificar um pacote
exigiria saber a distro e o gerenciador dela, e erraria em metade das
máquinas. O nome do pacote entra como **dica de instalação**, que é
texto, e texto não mente sobre o que está instalado.

Um plugin declara no manifesto:

```json
"dependencies": [
    { "need": "command", "name": "matugen",
      "what": "Builds a Material colour scheme out of an image.",
      "breaks": "`vtnc theme generate` fails. Colours set by hand keep working.",
      "install": { "arch": "paru -S matugen-bin", "any": "cargo install matugen" } }
]
```

`breaks` é **obrigatório** e substitui um campo de severidade: ele diz ao
usuário se ele se importa, enquanto `optional: true` não diria nada — e,
como nada bloqueia, severidade não teria consequência alguma.

**Onde a checagem roda**: aqui, chamada pela página Dependencies e pelo
arranque. **Não** no caminho de escrita da config. Enquanto a ideia era
um portão, checar a cada `set` fazia sentido; para um lembrete é gasto
puro, e ninguém leria o aviso ali.

Um plugin **desligado** não pede nada, e dois plugins que pedem a mesma
coisa viram um item só — com os dois motivos, porque desinstalar um
deles muda o que se perde.

`font` pode responder "não sei": se o `fc-list` não existir, não dá para
afirmar nem que a fonte está lá nem que não está, e acusar falta que
pode não existir é pior do que admitir que não se sabe.
