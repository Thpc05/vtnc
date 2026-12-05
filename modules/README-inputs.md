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
