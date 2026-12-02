#!/usr/bin/env bash
# Camada 3 da 0.521, a parte que o island-create.sh não alcança: não "a CLI
# cria", mas "clicar no botão chama a CLI". Emite o clicked do MouseArea de
# verdade dentro das faces de verdade, então a cadeia inteira roda:
# MouseArea -> create()/remove() -> CliRunner -> cli/vtnc -> config.json.
#
# Mede também a confirmação: o primeiro clique em "remove" só troca o
# rótulo, e é o segundo que apaga. Um botão de apagar que apaga de primeira
# seria o tipo de defeito que só aparece quando já custou alguma coisa.
#
# Mesma restrição de sempre: Quickshell.shellDir é a pasta do arquivo que
# `qs -p` recebe, e o CliRunner monta o caminho de cli/vtnc a partir dela,
# então o harness roda de uma cópia na raiz com os imports reescritos.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cfg=$(mktemp -d)
harness="$here/.island-create-click-path-test.qml"
fail=0

cleanup() { rm -f "$harness"; rm -rf "$cfg"; }
trap cleanup EXIT

sed -e 's#\.\./\.\./modules/island-creator#./modules/island-creator#' \
    -e 's#\.\./\.\./modules/island-editor#./modules/island-editor#' \
    "$here/tests/cli/island-create-click-path.qml" >"$harness"

cat >"$cfg/config.json" <<'EOF'
{
  "cell": { "base": 8 },
  "monitors": {},
  "islands": [
    { "name": "bar", "anchor": { "top": true }, "offset": { "x": 0, "y": 0 },
      "size": { "w": 10, "h": 2 }, "layer": "top", "page": "x" },
    { "name": "fica", "anchor": { "bottom": true }, "offset": { "x": 0, "y": 0 },
      "size": { "w": 10, "h": 2 }, "layer": "top", "page": "x" }
  ],
  "pages": { "x": { "grid": { "cols": 1, "rows": 1 }, "widgets": [] } },
  "plugins": {}
}
EOF

check() {
    local desc="$1" got="$2" expected="$3"
    if [[ "$got" == "$expected" ]]; then echo "OK: $desc"
    else echo "FAIL: $desc — esperado [$expected], obtido [$got]"; fail=1; fi
}

log=$(VTNC_CONFIG_DIR="$cfg" QT_QPA_PLATFORM=offscreen \
    timeout 20 qs -p "$harness" -n 2>&1 || true)

names=$(python3 -c "import json; print(' '.join(i['name'] for i in json.load(open('$cfg/config.json'))['islands']))")

check "o botão new island existe na face construída" \
    "$(echo "$log" | grep -c 'CLICKPATH: clicking new island')" "1"
check "o remove do editor existe" \
    "$(echo "$log" | grep -c 'CLICKPATH: arming remove')" "1"
check "e depois de armado ele troca de rótulo, que é o aviso" \
    "$(echo "$log" | grep -c 'CLICKPATH: confirming remove')" "1"

# A island "bar" foi apagada pelos dois cliques; a "island1" foi criada
# pelo primeiro. Se o remove tivesse apagado de primeira, o segundo clique
# não teria achado "really remove?" e o teste acima já teria falhado.
check "o duplicate do editor foi clicado" \
    "$(echo "$log" | grep -c 'CLICKPATH: clicking duplicate')" "1"
check "e o interruptor on/off também" \
    "$(echo "$log" | grep -c 'CLICKPATH: clicking the on/off toggle')" "1"

# "bar" foi apagada pelos dois cliques; "island1" nasceu do new island;
# "fica-copia" veio do duplicate. Se o remove tivesse apagado de primeira,
# o segundo clique não teria achado "really remove?" e o teste acima já
# teria falhado.
check "clicar criou, apagou e duplicou, tudo pela CLI real" "$names" "fica island1 fica-copia"
check "e o interruptor desligou a island pela CLI" \
    "$(python3 -c "
import json
i = [x for x in json.load(open('$cfg/config.json'))['islands'] if x['name'] == 'fica'][0]
print(i.get('enabled'))")" "False"

[[ $fail -ne 0 ]] && echo "--- log:" && echo "$log"
exit $fail
