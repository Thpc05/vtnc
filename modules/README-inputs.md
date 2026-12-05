# O que um widget faz quando alguém o toca

Um module declara, no `meta.json`, **quais entradas aceita** e, se
quiser, **o que elas fazem por padrão**:

```json
"inputs": {
    "click":  { "action": "mute" },
    "scroll": { "reserved": true, "why": "the volume lives on the scroll" },
    "hover":  {}
},
"actions": [
    { "name": "mute", "title": "Mute", "command": ["service", "vtnc.audio", "call", "mute"] }
]
```

- **declarar é obrigatório.** Um widget só responde ao que o module
  disse que aceita — senão o usuário configuraria um clique que a face
  engole, e não haveria como descobrir por quê.
- **`reserved`** é a 3b.3: o module fica com a entrada para si, e a
  Settings a mostra travada **com o motivo**. Travada sem motivo parece
  defeito.
- **sem `action`** é o caso comum: a entrada é aceita e não faz nada até
  o usuário configurar (3b.5, o hover).

O usuário sobrescreve por widget, na config da page:

```json
{ "module": "vtnc.clock", "inputs": { "click": { "command": "page launcher call bar" } } }
```

`{"action": "<nome>"}` escolhe uma das ações do module (o dropdown da
3b.2); `{"command": "<linha>"}` é o campo livre. Os dois juntos é erro.

**Toda ação é um comando da CLI, passado como argumentos** — nunca uma
linha de shell. Não há `sh -c` em lugar nenhum, então não há aspas para
escapar, nem `$(...)`, nem `;` que emende um segundo comando. O pior que
um campo mal escrito faz é a CLI recusar o verbo.

Quem ouve o toque é a **Page**, não a face. Uma face importa só QtQuick
(3.5b) e não alcança o `CliRunner` — e uma face de terceiro que
alcançasse estaria rodando comando da CLI por conta própria. A casca
fica **atrás** da face, então um botão dentro dela continua recebendo o
clique dele e a ação do widget pega o que sobrar.

## O que ainda falta

Uma ação é um comando **fixo**. As ações mais úteis precisam de
contexto: *"chame a page launcher nesta island"* não dá para escrever no
`meta.json`, porque o module não sabe em que island está. Hoje isso se
resolve escrevendo o nome da island no comando do usuário.

## Contexto num comando

Uma ação é um comando **fixo**, mas as úteis precisam saber onde estão.
Dois marcadores são trocados na hora do disparo:

| marcador | vira |
|---|---|
| `{island}` | a island em que a page está vestida **agora** |
| `{page}` | o nome da page |

```json
{ "inputs": { "click": { "command": "page launcher call {island}" } } }
```

Sem isso, escrever o nome da island no comando amarraria o widget àquela
island — e a 1b.0 diz que uma page é reutilizável **justamente por não
saber de island**, então vesti-la em outra quebraria o clique em
silêncio.

A outra saída seria a CLI ganhar um alvo implícito. Daria no mesmo com
mais peças: a CLI é outro processo e não sabe onde o widget está, então
a shell teria de injetar o contexto de qualquer forma. Com marcador, o
contexto fica **visível** no campo que o usuário edita.

Um marcador que não tem o que substituir **não dispara**. Na Settings
não há island, então um `{island}` ali se recusa, com motivo — mandar a
string crua `{island}` para a CLI faria ela reclamar de uma island
inexistente, que é a pista errada.
