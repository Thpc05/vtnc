#!/usr/bin/env bash
# Reconstroi o grafo do zero a partir do que esta versionado nesta pasta.
#
# Por que ele existe: o banco em ~/.local/share nao vai para o git, entao a
# unica copia da documentacao da 0.5 - mais de 130 decisoes - e o que estes
# seeds conseguirem reconstruir. Ate este script existir, ninguem sabia se
# conseguiam: a receita do README carregava `seeds/*.jsonl`, em ordem
# alfabetica, que poe um `-done` ANTES do passo que ele conclui.
#
# Por padrao ele constroi num banco DESCARTAVEL e nao encosta no seu. Uma
# prova que exige arriscar o original nao serve de prova.
#
#   docs/graph/rebuild.sh                 reconstroi numa pasta temporaria
#   docs/graph/rebuild.sh --compare       e compara com o banco vivo
#   docs/graph/rebuild.sh --into <pasta>  reconstroi numa pasta sua
#
# Para repor o banco de verdade depois de perde-lo: reconstrua com --into
# numa pasta nova, confira, e so entao renomeie-a para vtnc-data. O script
# nunca sobrescreve o banco vivo sozinho.

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
live="${VTNC_GRAPH_DATA:-$HOME/.local/share/omnigraph/vtnc-data}"
compare=0
into=""
own_tmp=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --compare) compare=1; shift ;;
        --into) into="${2:-}"; shift 2 ;;
        *) echo "uso: rebuild.sh [--compare] [--into <pasta>]" >&2; exit 2 ;;
    esac
done

if [[ -z "$into" ]]; then
    own_tmp=$(mktemp -d -t vtnc-graph-XXXXXX)
    into="$own_tmp/vtnc-data"
fi

cleanup() { [[ -n "$own_tmp" ]] && rm -rf "$own_tmp"; }
trap cleanup EXIT

# Recusa explicita, no molde da 0.507: este script nao tem motivo nenhum
# para escrever no banco vivo, entao ele se recusa a apontar para la.
if [[ "$(readlink -m "$into")" == "$(readlink -m "$live")" ]]; then
    echo "rebuild.sh: RECUSANDO — --into aponta para o banco vivo ($live)." >&2
    echo "            reconstrua numa pasta nova e troque a mao depois." >&2
    exit 1
fi

# ------------------------------------------------- a lista e o disco batem
order="$here/seeds/ORDER"
mapfile -t seeds < <(grep -v '^[[:space:]]*#' "$order" | grep -v '^[[:space:]]*$')
missing=0
for seed in "${seeds[@]}"; do
    [[ -f "$here/seeds/$seed" ]] || { echo "FAIL: ORDER lista $seed, que nao existe"; missing=1; }
done
for path in "$here"/seeds/*.jsonl; do
    name="$(basename "$path")"
    printf '%s\n' "${seeds[@]}" | grep -qxF "$name" \
        || { echo "FAIL: $name esta no disco e nao esta no ORDER"; missing=1; }
done
[[ $missing -eq 0 ]] || exit 1
echo "OK: ORDER e a pasta de seeds concordam (${#seeds[@]} cargas)"

# ------------------------------------------------------------ a ontologia
mkdir -p "$into"
if ! omnigraph cluster apply --target "$into" --config "$here" --as thpc >/dev/null 2>&1; then
    echo "FAIL: cluster apply nao aplicou a ontologia em $into"
    omnigraph cluster apply --target "$into" --config "$here" --as thpc 2>&1 | tail -5
    exit 1
fi
# Cada escritor direto toma o lock de admissao e o MANTEM depois de sair -
# e contrato do omnigraph, nao acidente. Sem soltar entre uma carga e
# outra, a segunda bate na primeira e todas as 40 seguintes falham.
unlock_root() {
    local lock
    lock=$(omnigraph cluster status --target "$into" --json 2>/dev/null \
        | python3 -c 'import sys,json; print(json.load(sys.stdin).get("lock_id") or "")')
    [[ -n "$lock" ]] && omnigraph cluster force-unlock "$lock" --target "$into" >/dev/null 2>&1
    return 0
}

unlock_root
echo "OK: ontologia aplicada"

# ---------------------------------------------------------- e as cargas
# Direto no banco, sem servidor: o servidor so faz falta para consultar de
# fora, e um deles ja segurando o banco vivo nao pode atrapalhar isto.
fail=0
for seed in "${seeds[@]}"; do
    if ! out=$(omnigraph load --data "$here/seeds/$seed" --mode merge \
                   --target "$into" --graph vtnc 2>&1); then
        echo "FAIL: $seed"
        echo "$out" | tail -3
        fail=1
    fi
    unlock_root
done
[[ $fail -eq 0 ]] || exit 1
echo "OK: as ${#seeds[@]} cargas entraram"

# Uma remocao nao cabe num seed: `load --mode merge` so acrescenta. O que
# foi apagado a mao esta registrado em seeds/DELETIONS.gq, e sem ele a
# reconstrucao ressuscita vocabulario aposentado.
if [[ -f "$here/seeds/DELETIONS.gq" ]]; then
    while read -r name; do
        if ! out=$(omnigraph mutate "$name" --query "$here/seeds/DELETIONS.gq" \
                       --target "$into" --graph vtnc 2>&1); then
            echo "FAIL: DELETIONS.gq / $name"
            echo "$out" | tail -3
            fail=1
        fi
        unlock_root
    done < <(grep -oP '^query \K\w+' "$here/seeds/DELETIONS.gq")
    [[ $fail -eq 0 ]] || exit 1
    echo "OK: as remocoes registradas foram aplicadas"
fi

# -------------------------------------------------------------- o censo
# Contagem nao basta: o que o ORDER existe para impedir e um `-done`
# entrar antes do passo e o STATUS voltar atras, e isso nao muda contagem
# nenhuma. Entao o censo leva o status de cada passo junto.
census() {
    {
        for t in Concept Decision OpenQuestion Risk; do
            omnigraph query --format json "$@" -e \
                "query c() { match { \$n: $t } return { \$n.slug } limit 1000 }" 2>/dev/null \
                | python3 -c "import sys,json; d=json.load(sys.stdin); r=d['rows'] if isinstance(d,dict) and 'rows' in d else d; print('$t', len(r))"
        done
        omnigraph query --format json "$@" -e \
            'query c() { match { $n: Step } return { $n.slug, $n.status } order { $n.slug } limit 200 }' 2>/dev/null \
            | python3 -c "
import sys, json
d = json.load(sys.stdin); r = d['rows'] if isinstance(d, dict) and 'rows' in d else d
print('Step', len(r))
for row in r: print('  ', row['n.slug'], row['n.status'])
"
    } 2>/dev/null
}

rebuilt=$(census --target "$into" --graph vtnc)
echo "--- o que foi reconstruido ---"
echo "$rebuilt"

if [[ $compare -eq 1 ]]; then
    original=$(census --target vtnc)
    if [[ -z "$original" ]]; then
        echo
        echo "(o banco vivo nao respondeu; suba com omnigraph-serve para comparar)"
    elif [[ "$rebuilt" == "$original" ]]; then
        echo
        echo "OK: o banco reconstruido e o vivo dizem a mesma coisa."
        echo "    Os seeds sao a fonte inteira — nada foi escrito por fora."
    else
        echo
        echo "FAIL: o reconstruido e o vivo DIFEREM:"
        diff <(echo "$rebuilt") <(echo "$original") | head -40
        echo
        echo "Uma diferenca quer dizer que algo entrou no banco sem passar por"
        echo "um seed — e esse algo nao existe em lugar nenhum fora dele."
        [[ -n "$own_tmp" ]] && rm -rf "$own_tmp" && own_tmp=""
        exit 1
    fi
fi

[[ -n "$own_tmp" ]] && echo "(o banco reconstruido era descartavel e ja foi apagado)"
exit 0
