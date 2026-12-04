#!/usr/bin/env bash
# Camada 3 da 0.527. Roda com `qs -p`, nao `qml6`: o arquivo toca
# singletons de core/ e so o Quickshell os resolve.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
work=$(mktemp -d)
harness="$here/.island-panel-height-test.qml"
fail=0
trap 'rm -f "$harness"; rm -rf "$work"' EXIT

check() {
    local desc="$1" got="$2" expected="$3"
    if [[ "$got" == "$expected" ]]; then echo "OK: $desc"
    else echo "FAIL: $desc — esperado [$expected], obtido [$got]"; fail=1; fi
}

# O harness vive na pasta dele: `qs -p` num arquivo solto carregaria a
# pasta inteira de testes.
# O harness mora na raiz do repositorio, com "../../core" reescrito —
# mesmo arranjo do theme-singleton.sh, e pelo mesmo motivo: fora da raiz
# da config, o Quickshell blackholeia o import e o .mjs nao carrega.
sed 's#\.\./\.\./core#./core#' "$here/tests/cli/island-panel-height.qml" >"$harness"

QT_QPA_PLATFORM=offscreen timeout 60 qs -p "$harness" -n >"$work/out.log" 2>&1

# O `qs` prefixa cada console.log com "DEBUG qml:" e com cor ANSI, entao
# a linha nunca comeca em PROBE — tira-se a cor primeiro e corta-se ate o
# marcador, em vez de ancorar no inicio.
line() {
    sed 's/\x1b\[[0-9;]*m//g' "$work/out.log" \
        | sed -n "s/.*PROBE $1 //p" | head -1 | tr -d '\r'
}

check "fechados, os dois painéis reservam 12 linhas" \
    "$(line fechados)" 'renaming="" rows=19 alpha=11 beta=11 colunas=0/30'

check "a linha de renomear abre e a página RECALCULA (a reatividade)" \
    "$(line alpha-aberta)" 'renaming="alpha" rows=23 alpha=15 beta=11 colunas=0/30'

check "e só a island aberta cresce — a outra fica nas 12" \
    "$(line alpha-aberta | grep -o 'beta=[0-9]*')" "beta=11"

check "abrir outra fecha a primeira sozinha: uma por vez" \
    "$(line beta-aberta)" 'renaming="beta" rows=23 alpha=11 beta=15 colunas=0/30'

check "fechar uma que não está aberta não mexe na que está" \
    "$(line alpha-fechada-sem-efeito)" 'renaming="beta" rows=23 alpha=11 beta=15 colunas=0/30'

check "e tudo fechado volta ao tamanho de antes" \
    "$(line tudo-fechado)" 'renaming="" rows=19 alpha=11 beta=11 colunas=0/30'

# O ganho, dito em número: era 16 para TODO painel, agora 12, e a página
# cresce 4 uma vez só em vez de 4 por island.
# 0.528: a coluna de cada painel é a mesma nos quatro estados acima —
# está no próprio texto comparado, "colunas=0/30" em todos. Era isto que
# falhava: abrir um painel mandava o outro para a coluna errada.
check "nenhum painel troca de coluna quando outro abre" \
    "$(for t in fechados alpha-aberta beta-aberta tudo-fechado; do line $t | grep -o 'colunas=[0-9/]*'; done | sort -u | wc -l)" \
    "1"

check "a página fechada ficou MENOR do que o pior caso que ela reservava" \
    "$([[ "$(line fechados | grep -o 'rows=[0-9]*' | cut -d= -f2)" -lt 23 ]] && echo "menor")" \
    "menor"

[[ $fail -ne 0 ]] && sed -n '1,25p' "$work/out.log"
exit $fail
