# services

Código único e compartilhado que fala com o sistema (ou, na 0.502, com
nada: o relógio não depende de nada real) — ligado só enquanto algum widget
visível precisa, desligado quando o último sai de cena (decisão 5.2).

Esta pasta **não é especial**. Ela é a camada serviço do plugin `vtnc`,
indexada no `plugin.json` da raiz como qualquer outra, e um plugin de
terceiro traz a sua do mesmo jeito. Se o mecanismo não servisse para o
próprio vtnc, não serviria para ninguém.

```
services/
    ServiceRegistry.qml     o registro (da shell, não do plugin)
    clock/
        meta.json           { service, title, component }
        Clock.qml
```

- `ServiceRegistry.qml` — singleton. `acquire(nome)`/`release(nome)` contam
  quem está usando; a contagem é da shell, não do widget (decisão 5.2b). A
  instância só existe enquanto a contagem é maior que zero — é isso que
  liga e desliga. **Quem chama é a `page/Page.qml`**, nunca o widget: ver
  abaixo.
- `clock/` — o service real desta etapa: um timer só na shell inteira
  (decisão 15.2), para não ter vinte widgets com vinte timers desalinhados.

## O nome de um service é `plugin.service`

`vtnc.clock`, `shapes.pulse`. O prefixo identifica o pacote (decisão 4.2),
pelo mesmo motivo que vale para module: dois plugins podem trazer um
service de nome igual, e o endereço tem de ser único. O `meta.json` declara
só o nome **local** (`"service": "clock"`) — o prefixo é do manifesto.

Quem pede, pede pelo nome completo. É isso que faz a decisão 5.5 ser
verdade: um pacote só visual pode declarar que usa o service do vtnc, e um
module pode usar o service de um terceiro qualquer.

## Como um module consome um service (mudou na 0.513)

**O module não liga mais o service.** Ele declara no `meta.json` o que usa,
e recebe as instâncias prontas:

```json
{ "module": "clock", "services": ["vtnc.clock"], ... }
```

```qml
// no QML do module
property var services: ({})            // a Page injeta aqui

readonly property string time: {
    const clock = root.services["vtnc.clock"];
    return clock ? clock.time : "";    // pode chegar vazio por um quadro
}
```

A `page/Page.qml` lê esse `services` do meta, chama `acquire` ao montar o
widget e `release` ao desmontá-lo, e injeta o mapa pelo `Loader.setSource`.

Por que não deixar o module chamar `acquire` ele mesmo, como fazia até a
0.512: **porque só funcionava para o vtnc.** Um module de terceiro é
carregado por URL absoluta e cai num contexto de tipos próprio, onde
`ServiceRegistry` é uma *segunda instância* — ele ligaria o service numa
cópia, com a contagem dela, e o `vtnc service get` da shell continuaria
dizendo que está desligado (decisão 4.14, medida na 0.512). O canal de
propriedades injetadas é o único que atravessa a fronteira, então é por
ele que a camada serviço passa.

Há um teste de camada 1 que reprova qualquer module do vtnc que volte a
chamar `ServiceRegistry.acquire` direto — não por purismo, mas porque ter
os dois caminhos vivos é como o erro volta: alguém copia o module do vtnc
como exemplo.

## O que um service recebe (0.514)

Um service também não alcança os singletons QML da shell — `Config`,
`Paths`, `CliRunner` — pelo mesmo motivo de sempre. O que ele recebe, se
declarar, é exatamente duas coisas (decisão 5.7):

```qml
import QtQml
QtObject {
    property var config: ({})     // a subárvore DELE em config.json, só leitura
    property string dataDir: ""   // ~/.local/state/vtnc/plugins/<id>/
}
```

Declarar é opcional: o `clock` do vtnc não declara nenhuma das duas. O
registro pergunta antes de atribuir, então um service que não precisa não
carrega propriedade que não usa.

**Ele lê a config, não escreve.** Quem persiste é a shell, pelo caminho da
4b.4 — `config` é um binding sobre o que está no arquivo, e atribuir nele
não chega a lugar nenhum. Para guardar estado próprio existe o `dataDir`,
que é só dele e sobrevive à atualização do plugin.

O que **não** entra nesse canal, de propósito: nada que deixe o service
chamar a CLI. Com isso ele escreveria fora da própria subárvore, que é
justamente o que a fronteira existe para impedir.

## Os comandos de CLI (0.515)

Um service pode declarar comandos no `meta.json` dele, e eles viram o
namespace de CLI do plugin — `vtnc <plugin> <comando> <verbo>`. A forma
está em [`cli/README.md`](../cli/README.md); o que interessa aqui é o lado
do service:

```qml
function cli(name, verb, args) {
    if (name === "beat") return { beats: ++service.beats };
    return { error: "nao conheco " + name };
}
```

Uma porta só, e não uma função por comando: a shell já conferiu o nome e o
verbo contra o manifesto antes de chamar, então o `switch` aqui é sobre
comandos que existem, e um comando sem `cli` do outro lado vira erro com o
nome do service dentro.

**A chamada segura o service pela contagem normal.** Se ninguém o estiver
segurando, ele é construído para o comando e desmontado depois — o que
significa que estado não sobrevive de uma chamada para a outra enquanto
nenhum widget estiver na tela. É consequência direta da 5.2, e é o que o
temporizador de inatividade (`oq-service-churn`) muda quando chegar.

## Quem segura cada service (0.532)

O registro guardava um contador. Agora guarda a **lista de quem pediu**,
e a contagem é o comprimento dela — uma fonte só, que não pode divergir
de si mesma.

Era preciso porque a página Services existe para depurar, e `2` não
ajuda ninguém a achar a page que não largou o service que devia ter
saído de cena. A etiqueta vem da `Page`: `"<nome da page> · <module>"`,
ou `"cli: <comando>"` quando é um comando de plugin segurando o service
pela duração da chamada.

Duas coisas que o teste fixa, porque são onde isto erraria:

- **duplicatas são legítimas** — dois widgets do mesmo module na mesma
  page têm a mesma etiqueta, e largar um não pode desligar o service do
  outro;
- **um `release` com etiqueta errada ainda desfaz um `acquire`**. Entre
  perder a etiqueta e **vazar** o service para sempre, perde-se a
  etiqueta. A contagem nunca depende de a etiqueta estar certa.

`acquire(name)` sem etiqueta continua valendo, e aparece como `?`.
