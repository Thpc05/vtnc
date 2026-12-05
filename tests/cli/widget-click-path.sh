#!/usr/bin/env bash
# Camada 3 da 0.533: o clique no widget chega ao config.json.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cfg=$(mktemp -d); state=$(mktemp -d); work=$(mktemp -d)
harness="$here/.widget-click-path-test.qml"
fail=0
trap 'rm -f "$harness"; rm -rf "$cfg" "$state" "$work"' EXIT

case "$cfg:$state:$work" in /tmp/*:/tmp/*:/tmp/*) ;; *) echo "RECUSANDO" >&2; exit 1 ;; esac

check() {
    local desc="$1" got="$2" expected="$3"
    if [[ "$got" == "$expected" ]]; then echo "OK: $desc"
    else echo "FAIL: $desc — esperado [$expected], obtido [$got]"; fail=1; fi
}

sed 's#\.\./\.\./#./#g' "$here/tests/cli/widget-click-path.qml" >"$harness"

echo '{"cell":{"base":8},"monitors":{},"islands":[],"pages":{},"plugins":{},
       "autohide":{"enabled":false,"mode":"always","distance":2},
       "hyprland":{"enabled":false,"keybinds":[]},
       "theme":{"mode":"dark","scheme":"scheme-tonal-spot","colors":{"light":{},"dark":{}}}}' \
    >"$cfg/config.json"

VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" QT_QPA_PLATFORM=offscreen \
    timeout 90 qs -p "$harness" -n >"$work/out.log" 2>&1

log() { sed 's/\x1b\[[0-9;]*m//g' "$work/out.log" | sed -n "s/.*WIDGETCLICK: $1 //p" | head -1 | tr -d '\r'; }
islands() { python3 -I -c 'import json,sys;print(",".join(sorted(i["name"] for i in json.load(open(sys.argv[1]))["islands"])))' "$cfg/config.json"; }

check "os três widgets foram montados com casca" "$(log achou-os-tres)" "true/true/true"

check "o widget configurado resolve para um comando livre" \
    "$(log A-resolve)" 'user-command ["island","nascida-do-clique","create"]'

# Um widget que não configurou nada tem de ter a casca DESLIGADA: ligada
# à toa ela engoliria cliques que a face poderia querer.
check "quem não configurou nada não tem entrada disponível" \
    "$(log B-resolve)" "unset disponivel=true"

check "e a casca dele está desligada" "$(log B-casca-ligada)" "false"
check "enquanto a do configurado está ligada" "$(log A-casca-ligada)" "true"

# O que importa: o clique chegou ao disco.
check "clicar no widget criou a island, pela CLI de verdade" \
    "$(islands | grep -c 'nascida-do-clique')" "1"

check "clicar no widget sem ação não criou nada" \
    "$(islands | tr ',' '\n' | grep -c 'B\|sem-acao')" "0"

check "o botão esquerdo não dispara o que está no direito" \
    "$(islands | tr ',' '\n' | grep -c 'do-botao-direito')" "1"

# 0.534: o marcador de contexto.
check "o comando guarda o marcador como escrito, para a tela mostrá-lo" \
    "$(log D-resolve)" '["island","{island}","create"]'

check "e o disparo o troca pelo nome da island" \
    "$(islands | tr ',' '\n' | grep -c '^a-island-de-teste$')" "1"

# Mandar "{monitor}" cru para a CLI faria ela reclamar de uma island
# inexistente, que é a pista errada.
check "um marcador que não existe não dispara nada" \
    "$(islands | tr ',' '\n' | grep -c '{')" "0"

check "e o conjunto final é exatamente o esperado" \
    "$(islands)" "a-island-de-teste,do-botao-direito,nascida-do-clique"

[[ $fail -ne 0 ]] && { echo "--- log ---"; sed 's/\x1b\[[0-9;]*m//g' "$work/out.log" | grep -i 'widgetclick\|warn\|error' | head -20; }
exit $fail
