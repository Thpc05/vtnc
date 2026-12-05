#!/usr/bin/env bash
# Camada 3 da 0.532. `qs -p`, não `qml6`: toca o singleton ServiceRegistry.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
work=$(mktemp -d)
harness="$here/.service-holders-test.qml"
fail=0
trap 'rm -f "$harness"; rm -rf "$work"' EXIT

check() {
    local desc="$1" got="$2" expected="$3"
    if [[ "$got" == "$expected" ]]; then echo "OK: $desc"
    else echo "FAIL: $desc — esperado [$expected], obtido [$got]"; fail=1; fi
}

sed 's#\.\./\.\./services#./services#' "$here/tests/cli/service-holders.qml" >"$harness"

QT_QPA_PLATFORM=offscreen timeout 60 qs -p "$harness" -n >"$work/out.log" 2>&1

line() {
    sed 's/\x1b\[[0-9;]*m//g' "$work/out.log" \
        | sed -n "s/.*PROBE $1 //p" | head -1 | tr -d '\r'
}

check "nada pedido, ninguém segura" \
    "$(line vazio)" 'n=0 quem=[]'

check "quem pediu aparece pelo nome, e não só como contagem" \
    "$(line um)" 'n=1 quem=["Clock · vtnc.clock"]'

check "dois donos, os dois nomeados" \
    "$(line dois)" 'n=2 quem=["Clock · vtnc.clock","Media · vtnc.player"]'

check "largar um tira o CERTO e deixa o outro" \
    "$(line sobra-o-outro)" 'n=1 quem=["Media · vtnc.player"]'

check "dois pedidos iguais são dois pedidos" \
    "$(line duplicado)" 'n=2 quem=["Media · vtnc.player","Media · vtnc.player"]'

check "e largar um deles deixa o outro de pé" \
    "$(line duplicado-um-largou)" 'n=1 quem=["Media · vtnc.player"]'

check "largado o último, o service sai da lista" \
    "$(line tudo-largado)" 'n=0 quem=[]'

# O vazamento é o modo de falhar grave: um service ligado para sempre,
# que ninguém vê. Entre perder a etiqueta e vazar, perde-se a etiqueta.
check "um release com etiqueta errada ainda desfaz o acquire" \
    "$(line etiqueta-errada)" 'n=0 quem=[]'

check "perguntar por quem nunca foi pedido responde zero" \
    "$(line nunca-pedido)" 'n=0 quem=[]'

check "um acquire sem etiqueta continua contando" \
    "$(line sem-etiqueta)" 'n=1 quem=["?"]'

[[ $fail -ne 0 ]] && sed -n '1,25p' "$work/out.log"
exit $fail
