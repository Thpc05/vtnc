# modules

Cada pasta aqui é um *module*: a função do widget, nomeando os services que
usa (decisão 15.2b). Um module nunca importa outro widget.

Desde a 0.512 esta pasta **não é especial**: ela é a camada visual de um
plugin como qualquer outro — o plugin `vtnc`, descrito pelo `plugin.json`
na raiz do repositório. Um plugin de terceiro instalado em
`~/.local/share/vtnc/plugins/<id>/` tem exatamente esta forma e é carregado
pelo mesmo código.

```
<raiz do plugin>/
    plugin.json              o manifesto: id, version, pluginApi, author,
                             e o índice das pastas que ele traz
    modules/<module>/
        meta.json            descreve o module (decisão 19.1)
        <Module>.qml         a implementação do module
        faces/<face>/
            meta.json        descreve a face — pertence a um único module (3.5)
            <Face>.qml
    services/<service>/      a camada serviço, se o plugin trouxer uma
        meta.json            { service, title, component }
        <Service>.qml        ver ../services/README.md
```

## Os metas valem de verdade desde a 0.509, e são JSON desde a 0.512

Até a 0.508 eles eram decoração: nada no código os abria. Na 0.509
passaram a ser importados; na 0.512 viraram **JSON**, porque a shell agora
os lê em tempo de execução — um `meta.js` só serve para quem importa
estaticamente, e importar estaticamente é exatamente o que impedia um
plugin de fora de existir. Quem lê é `core/PluginRegistry.qml` na shell e
`cli/lib/plugins.js` no node, e os dois montam o catálogo com o mesmo
`core/plugin-catalog.mjs`.

O texto que antes morava no cabeçalho de cada `meta.js` está aqui, porque
JSON não tem comentário.

O **meta do module** declara:

| campo | |
|---|---|
| `module` | o nome **local**, sem prefixo; o id completo é `<plugin>.<module>` (3.1) |
| `title` | como ele aparece no catálogo |
| `component` | o arquivo QML do module, relativo à pasta dele |
| `services` | os services que ele consome, pelo nome **completo** `<plugin>.<service>` (5.2b/5.5), nem que seja `[]` |
| `defaultFace` | a face que a instância veste quando não escolheu nenhuma |
| `placeable` + `defaultCell` | se o editor de Pages pode oferecê-lo, e de que tamanho ele nasce |
| `provides` | **a interface que ele entrega às faces** (3.5b) |

O **meta da face** declara `face`, o `module` a que pertence — com o nome
**completo**, porque uma face pode vestir o module de **outro** plugin
(3.5) —, `title` e `component`.

## A fronteira que o carregamento impõe sozinho

Medido na 0.512, e é a coisa mais importante a saber antes de escrever um
plugin: **um QML carregado por URL absoluta cai num contexto de tipos
próprio.** Todo `pragma Singleton` que ele importar vira uma *segunda
instância*. Um module de terceiro que faça `import "file:.../services"` e
chame `ServiceRegistry.acquire()` liga um service num registro que não é o
da shell — a chamada funciona, o objeto existe, e nada do lado de cá
acontece.

Ou seja: importar as entranhas da shell não dá acesso à shell, dá uma
cópia paralela dela. O canal que atravessa a fronteira de verdade é o das
**propriedades injetadas** — é assim que `widgetConfig` chega, e desde a
0.513 é assim que a camada serviço chega.

### A camada serviço passa por esse canal (0.513)

Um module **não liga service por conta própria.** Ele declara o que usa:

```json
{ "module": "hexclock", "services": ["shapes.pulse"], ... }
```

e declara a propriedade que recebe as instâncias:

```qml
property var services: ({})        // a Page injeta aqui

readonly property string label: {
    const pulse = root.services["shapes.pulse"];
    return pulse ? pulse.beat : "";   // pode chegar vazio por um quadro
}
```

A `page/Page.qml` é quem chama `acquire`/`release`, contando por widget na
tela (5.2b), e quem injeta o mapa. O service em si é instanciado pelo
registro **da shell**, então ele aparece no `vtnc service list` e a
contagem é a de verdade.

Declarar `services` no meta e esquecer o `property var services` no QML
**não dá erro**: a propriedade simplesmente não existe, a injeção não
acontece, e o widget desenha para sempre sem o service. Há um teste de
camada 1 que cobra os dois juntos nos modules do vtnc; num plugin de
terceiro, o sintoma é esse.

Consequência prática para quem escreve plugin hoje: o catálogo do registro
que você enxerga é montado de forma assíncrona, então **pergunte por
ligação, não uma vez só**:

```qml
readonly property string faceUrl: Registry.catalog
    ? Registry.resolvedFaceUrl("shapes.hexclock", faceName) : ""
onFaceUrlChanged: loadFace()
```

Perguntar em `Component.onCompleted` devolve `""` e o widget nunca
desenha.

A mesma armadilha, numa variante que custou um render na 0.513: **ler um
binding dentro de um `onXChanged` de outra propriedade não força a
reavaliação dele** — vem o valor da última vez. Quem precisa do valor
*agora*, dentro de um handler, chama a função que o calcula, em vez de ler
a propriedade. O sintoma foi um widget que desenhou perfeitamente e sem
nenhum aviso, dizendo que não tinha service.

A lista de faces de um module **não existe escrita em lugar nenhum**: ela é
derivada do `module` que cada face declara. Antes da 0.509 ela vivia em dois
lugares — no meta do module e num `switch` dentro do QML dele — com nada
obrigando os dois a concordarem. Hoje o module pede ao registro o caminho do
QML da face e carrega por `Loader.setSource`; acrescentar uma face a um
module é acrescentar uma pasta com um meta, e o QML do module não muda.

Por causa do `setSource`, tudo que o module entrega à face viaja como
`Qt.binding(() => ...)`. Um valor cru congelaria a face no primeiro quadro
— foi por isso que o relógio precisou disso primeiro.

### `provides`, e por que ele não é comentário

A decisão 3.5b existe porque **terceiros escrevem faces para modules do
vtnc**: quem for fazer uma face novo precisa saber o que vai receber sem
abrir o QML do module. Cada entrada é `{ name, kind, doc }`.

Um teste unitário lê o QML de cada face, pega as `required property` da
raiz e reprova se alguma não estiver publicada no meta do module. Sem ele,
`provides` envelheceria em silêncio: bastaria alguém acrescentar uma
propriedade exigida e passar a entregá-la na mão.

`options` é a única exceção, listada em `FRAMEWORK_PROPERTIES`: é o canal
que o vtnc dá a toda face, não algo que este ou aquele module inventou.

## As opções de uma face (0.510)

Uma face declara as suas opções no próprio meta, em `options`. A tela de
configuração é montada **a partir dessa declaração** — a Settings não
conhece face nenhum pelo nome (decisão 3.4).

A régua é a decisão 3.4d: **a face descreve, a shell decide.**

- O que a face entrega é **dado, nunca código**. Nenhuma função dele é
  chamada pela Settings, nenhum QML dele é executado por ela.
- Os controles são cinco e só cinco (3.4b): `toggle`, `number` (com
  `min`/`max`/`step` e unidade `plain`/`cell`/`px`), `choice` (lista
  fechada de `{ value, title }`), `text` e `role`.
- **Quem valida o valor é a shell**, em `core/face-schema.mjs`: o número
  fora da faixa, a escolha fora da lista, o papel de cor que não existe e o
  texto acima do teto são recusados antes de chegar ao `config.json`.
- Uma **declaração** inválida é descartada com aviso, e o resto da face
  continua carregando. Um meta mal escrito custa aquela opção, não a shell.
- `role` é cor **por papel**, nunca hexadecimal (3.4b/3.4c). A face nomeia
  `accent`; quem traduz papel em cor é `core/palette.mjs`, e a face recebe
  a cor já pronta. É isso que deixa o bloco de Appearance trocar a shell
  inteira sem tocar em face nenhum.

O valor chega à face pelo canal `options`, já resolvido: o guardado
quando serve, o default declarado quando não. **A face nunca vê uma chave
que não declarou**, e nunca precisa se defender de um valor torto.

Na instância, as opções ficam guardadas **por nome de face**:

```json
{ "module": "vtnc.clock", "face": "digital",
  "options": { "digital": { "fontSize": 32 }, "compact": { "showSeconds": true } } }
```

É isso, e só isso, que faz a decisão 4.4 funcionar: trocar de face e
voltar não perde nada, porque as opções da face antigo continuam ali
debaixo do nome dele. Nenhum código precisa "lembrar" de nada.

## Os modules que existem

- `square` (0.501) — um quadrado burro com texto, para provar o tripé
  module/face/page com o mínimo de código possível (decisão 16.4). Sem
  services — não precisa de nenhum.
- `clock` (0.502) — consome o service `clock` (`../services/clock/`) e
  tem dois faces, `digital` e `compact`, escolhidos só pela configuração
  (decisão 3.1/3.5). `acquire`/`release` do service acontecem em
  `Component.onCompleted`/`onDestruction` — o `Loader` da `Page` já destrói
  o widget sozinho quando a page troca, então o desligar do service é de
  graça, não precisa de código extra para isso.
- `island-editor` (0.503, gap em 0.504, autohide em 0.505) — o controle da
  página Islands da Settings (decisão 8.3): lê uma island direto de
  `core/Config.qml` e só escreve através de `core/CliRunner.qml`, nunca em
  `Config` (decisão 6.3). Uma face só, `panel`, porque Appearance (estilo
  visual da própria Settings) está fora de escopo aqui. Desde a 0.504
  também expõe o gap exclusivo da island, pelo mesmo caminho (`set gap`);
  desde a 0.505, o `autohide`/`autohideMode` da island (resolvidos com o
  global via `ConfigShape.resolveAutohide`) — ver `island/README.md` para a
  conta por trás dos dois.
- `autohide-settings` (0.505) — o único controle global do autohide na
  página Islands: a distância de gatilho (decisão 12.4), mostrada uma vez
  só, acima de cada `island-editor`. Mesma fronteira de escrita que
  `island-editor` — lê `core/Config.qml`, escreve só via `CliRunner`
  (`autohide set distance`).
- `keybinds-editor` (0.507) — a página Keybinds da Settings inteira: o
  consentimento (decisão 10.3b) e a lista de keybinds (decisão 7.5). Mesma
  fronteira de escrita que `island-editor`/`autohide-settings` — lê
  `core/Config.qml`, escreve só via `CliRunner` (`hyprland set enabled` /
  `hyprland set keybinds`). Nunca toca `~/.config/hypr` — isso só acontece
  quando o consentimento está ligado e a shell em execução reage à mudança
  (`core/HyprlandSync.qml`, ver `cli/README.md`). Primeiro widget da
  Settings com texto livre — introduz `TextInput`, só confirmado em
  `onEditingFinished`, nunca por tecla.
- `not-built` (0.503) — o que aparece nas nove páginas da Settings que
  ainda não existem (decisão 8.1). Mesmo o placeholder é um widget de
  verdade, para a Settings inteira ficar dentro do mecanismo de pages e
  widgets, sem caso especial por fora.

- `pages-editor` (0.508) — a pagina Pages da Settings. Lista, cria e apaga
  pages; dentro da page aberta acrescenta e remove widget e mexe na celula
  de cada um. Le `core/Config.qml` e escreve so via `CliRunner`
  (`page <nome> create` / `delete` / `set grid` / `set widgets`). O que ele
  oferece para acrescentar vem do catalogo varrido (cada module diz de si
  mesmo se e `placeable`), nao de uma lista escrita aqui dentro. A page aberta e uma **ligacao**, nao estado
  montado na inicializacao: o `Config` pode ainda nao ter lido o arquivo
  quando o widget nasce.


## A tela própria de uma face (0.516)

O escape da decisão 3.4: quando os cinco controles da 3.4b não bastam, uma
face traz a própria tela de configuração.

```json
{ "face": "own", "module": "shapes.badge", "title": "Own", "component": "Own.qml",
  "optionsScreen": { "component": "Options.qml", "rows": 5 },
  "options": [ { "key": "glow", "kind": "toggle", "title": "Glow", "default": true } ] }
```

```qml
// Options.qml — nada é importado da shell. Só o que foi injetado.
Item {
    property var values: ({})      // os valores já resolvidos, papel de cor já virou cor
    property var setOption: null   // setOption(chave, valor) → true se gravou
}
```

A 3.4d chama este ponto de **"exatamente onde a regra se perde"** e manda
que ele tenha limites explícitos. São quatro, e cada um tem teste:

1. **A tela não substitui o schema.** Uma face com `optionsScreen` continua
   obrigada a declarar `options`, porque é contra o schema que a shell
   valida toda escrita. Sem ele, `setOption` não teria com o que conferir.
2. **A altura é declarada e limitada** (`rows`, de 1 a 12). Sem teto, uma
   face de terceiro empurraria o resto da Settings para fora da tela só por
   declarar um número grande.
3. **A shell valida toda escrita**, venha de um controle gerado ou da tela
   própria. Uma chave fora do schema, um valor fora da faixa ou da lista
   fechada, um tipo errado: recusados, e a recusa aparece na tela em vez de
   sumir. É o limite central — a tela escolhe a **aparência** do controle,
   nunca o que cabe na configuração.
4. **Se ela não carregar, os controles gerados voltam**, com um aviso.
   Página em branco seria pior do que simples.

E vale o de sempre (4.14): carregada por URL absoluta, a tela veria uma
**cópia** de qualquer singleton da shell que importasse, não acesso. O
canal é a injeção, e é por isso que ela recebe `setOption` em vez de
alcançar a `Config`.
