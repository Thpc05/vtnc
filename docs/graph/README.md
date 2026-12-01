# A fonte do grafo

O desenho da 0.5 vive num grafo [Omnigraph](https://github.com/ModernRelay/omnigraph). Esta pasta é
a **fonte** dele, versionada: a ontologia e as cargas que o reconstroem do zero. O banco em si fica
em `~/.local/share/omnigraph/vtnc-data/` e **não** vai para o git.

| | |
|---|---|
| `cluster.yaml` | declara o grafo `vtnc` e aponta para a ontologia |
| `schema.pg` | a ontologia: `Concept`, `Decision`, `OpenQuestion`, `Risk`, `Step` e as ligações entre eles |
| `seeds/*.jsonl` | o conteúdo |
| `seeds/ORDER` | **em que ordem** as cargas entram — não é a alfabética |
| `seeds/DELETIONS.gq` | o que foi removido à mão, para a reconstrução remover também |
| `rebuild.sh` | reconstrói do zero e confere contra o banco vivo |

## Reconstruir do zero

```sh
docs/graph/rebuild.sh                 # reconstrói numa pasta temporária e a descarta
docs/graph/rebuild.sh --compare       # e confere contra o banco vivo
docs/graph/rebuild.sh --into ~/novo   # reconstrói numa pasta sua, para ficar
```

Por padrão ele constrói num banco **descartável** e não encosta no seu — uma prova que exige
arriscar o original não serve de prova. Para repor o banco depois de perdê-lo: reconstrua com
`--into` numa pasta nova, confira, e só então renomeie para `vtnc-data`. O script se recusa a
apontar para o banco vivo.

`--compare` é o que dá valor ao resto: ele compara o reconstruído com o vivo — contagem por tipo
**e o status de cada passo** — e reprova na diferença. Diferença quer dizer que algo entrou no
banco sem passar por um seed, e esse algo existe num lugar só.

### A receita manual, e por que ela estava errada

A versão anterior deste arquivo mandava carregar `seeds/*.jsonl`. Três coisas quebram nisso, e as
três custaram descoberta:

1. **A ordem alfabética não é a ordem de carga.** `seed-step-0505-done.jsonl` vem antes de
   `seed-step-0505.jsonl` (o `-` vem antes do `.`), então o passo voltaria a ficar em aberto depois
   de concluído. Por isso existe o `seeds/ORDER`, e o `rebuild.sh` recusa rodar se ele e a pasta
   discordarem.
2. **Cada escritor direto segura o lock de admissão e o mantém.** Sem soltar entre uma carga e
   outra, a segunda falha e as 40 seguintes junto.
3. **`--mode merge` só acrescenta.** Uma remoção não cabe num seed, então o que foi apagado à mão
   fica em `seeds/DELETIONS.gq` — sem ele, reconstruir ressuscita o que já foi aposentado.

As cargas usam `--mode merge` e as chaves são estáveis, então rodar duas vezes não duplica nada.

## Quando o servidor não sobe

Ele segura o lock de admissão enquanto serve, e **não o solta ao morrer**. Depois de uma queda —
ou de um reboot — `omnigraph-serve` falha em silêncio e o motivo só aparece no log:

```sh
tail /run/user/1000/omnigraph-server.log      # [state_lock_held] ... lock id 01M8...
cat ~/.local/share/omnigraph/vtnc-data/__cluster/lock.json   # tem o pid que o tomou
```

Confira que o `pid` do `lock.json` **não existe mais** (`ps -p <pid>`) e só então solte:

```sh
omnigraph cluster force-unlock <lock-id> --target ~/.local/share/omnigraph/vtnc-data
omnigraph-serve
```

Se o pid ainda existe, há um servidor no ar e o problema é outro.

## Mudar a ontologia

O servidor recusa rotas de deploy sem autenticação, então **pare o servidor antes**:

```sh
kill $(pgrep -f 'bin/omnigraph-server')
omnigraph cluster plan  --target "$DATA" --config .
omnigraph cluster apply --target "$DATA" --config . --as thpc
# ... force-unlock como acima ...
omnigraph-serve
```

Acrescentar propriedade anulável aplica no lugar e é barato. Mudar ou remover uma constraint
existente é reconstrução — pense antes de prometer uma restrição.

## Escrever no grafo

Preferir `omnigraph load` com um `.jsonl` novo nesta pasta a escrever direto com `mutate`: assim o
que está no banco continua sendo exatamente o que está versionado aqui. **Um seed novo entra também
no `seeds/ORDER`** — o `rebuild.sh` reprova se não entrar.

Escrever com `mutate` e não registrar não dá erro nenhum, e foi o que aconteceu: a decisão
`convencao-de-arquivamento` passou duas semanas existindo só dentro do banco. Rode
`rebuild.sh --compare` depois de mexer no grafo; é ele que percebe.

**`--mode merge` faz upsert do documento inteiro, não patch de campo.** Para mudar só o `status` de
uma `OpenQuestion`, o seed tem de trazer `question` e `createdAt` junto — senão a carga é recusada
por campo não anulável nulo. Ela é recusada de verdade: nada entra pela metade.
