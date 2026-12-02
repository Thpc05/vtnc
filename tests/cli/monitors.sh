#!/usr/bin/env bash
# Camada 3 da 0.523: a página Monitors.
#
# Contra shell viva no aninhado por dois motivos. `monitor list` é o único
# `list` do projeto que conta algo que NÃO está no config.json — quais
# telas estão ligadas agora — então só a shell pode respondê-lo. E a
# política da 1c.4 só vale alguma coisa se a island realmente sumir
# daquela tela: o aninhado tem três monitores, o que torna isso
# mensurável.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cfg=$(mktemp -d); plugins=$(mktemp -d); state=$(mktemp -d); env_f=$(mktemp)
real_sig="${HYPRLAND_INSTANCE_SIGNATURE:-}"
fail=0

cleanup() {
    [[ -n "${QS_PID:-}" ]] && kill "$QS_PID" 2>/dev/null
    "$here/tools/headless/nested.sh" stop "$env_f"
    rm -rf "$cfg" "$plugins" "$state" "$env_f"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

check() {
    local desc="$1" got="$2" expected="$3"
    if [[ "$got" == "$expected" ]]; then echo "OK: $desc"
    else echo "FAIL: $desc — esperado [$expected], obtido [$got]"; fail=1; fi
}

case "$cfg:$plugins:$state" in
    /tmp/*:/tmp/*:/tmp/*) ;;
    *) echo "monitors.sh: RECUSANDO — pastas não descartáveis" >&2; exit 1 ;;
esac

export VTNC_CONFIG_DIR="$cfg" VTNC_PLUGIN_DIR="$plugins" VTNC_STATE_DIR="$state"
v() { "$here/cli/vtnc" "$@"; }

cat >"$cfg/config.json" <<'JSON'
{ "cell": { "base": 8 }, "monitors": {},
  "islands": [
    { "name": "barra", "anchor": { "top": true }, "offset": {"x":0,"y":0},
      "size": {"w":8,"h":3}, "gap": 0, "layer": "top", "page": "dash" },
    { "name": "dock", "anchor": { "bottom": true }, "offset": {"x":0,"y":0},
      "size": {"w":8,"h":3}, "gap": 0, "layer": "top", "page": "dash" }
  ],
  "pages": { "dash": { "grid": {"cols":10,"rows":4}, "widgets": [
      { "module": "vtnc.clock", "cell": {"x":0,"y":0,"w":6,"h":2} } ] } },
  "plugins": {} }
JSON

"$here/tools/headless/nested.sh" start "$env_f" || exit 1
# shellcheck disable=SC1090
source "$env_f"
if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" || "$HYPRLAND_INSTANCE_SIGNATURE" == "$real_sig" ]]; then
    echo "monitors.sh: RECUSANDO — instância aninhada não comprovada" >&2
    exit 1
fi

QT_QPA_PLATFORM=wayland qs -p "$here" -n >"$cfg/qs.log" 2>&1 &
QS_PID=$!
for _ in $(seq 1 80); do v island list >/dev/null 2>&1 && break; sleep 0.2; done
sleep 1

# O aninhado traz três monitores (tools/README.md); pegar o primeiro pelo
# nome real em vez de escrever "HEADLESS-1" à mão, porque o nome é do
# compositor e não nosso.
first=$(v monitor list | python3 -c "
import json,sys
print(next(m['name'] for m in json.load(sys.stdin) if m['connected']))")
live=$(v monitor list | python3 -c "
import json,sys
print(sum(1 for m in json.load(sys.stdin) if m['connected']))")

mon() { v monitor "$1" get | python3 -c "
import json,sys
d = json.load(sys.stdin)
print($2)"; }

# -------------------------------------------- o que a lista conta
check "o list mostra as telas que estão ligadas agora, que a config não sabe" \
    "$([[ "$live" -ge 1 ]] && echo "tem" || echo "nenhuma")" "tem"
# O JSON nao guarda a diferenca entre 1 e 1.0, entao a comparacao e
# numerica: exigir a grafia seria medir o json.dumps, nao o fator.
check "uma tela sem configuração nenhuma já aparece, com o padrão" \
    "$(mon "$first" "float(d['factor']), d['policy'], d['listed']")" "1.0 all []"
check "e por padrão ela recebe todas as islands (1c.4)" \
    "$(mon "$first" "' '.join(d['islands'])")" "barra dock"

# ------------------------------------------------- o fator (2c.1)
check "o fator multiplica a célula base, e o list conta o pixel resultante" \
    "$(v monitor "$first" set factor 1.5 >/dev/null; sleep 0.4; mon "$first" "d['cellPx']")" \
    "12"
check "e a tela vizinha não é afetada" \
    "$(v monitor DP-99 set factor 2 >/dev/null; sleep 0.4; mon "$first" "d['cellPx']")" "12"
v monitor "$first" set factor 1 >/dev/null; sleep 0.3

check "um fator que faria a shell sumir é recusado" \
    "$(v monitor "$first" set factor 0 2>&1 >/dev/null | grep -c 'greater than zero')" "1"
check "e um absurdo para cima também" \
    "$(v monitor "$first" set factor 9 2>&1 >/dev/null | grep -c 'beyond 4.0')" "1"

# ------------------------------------------- a política (1c.4)
v monitor "$first" set policy block >/dev/null
v monitor "$first" set islands '["dock"]' >/dev/null; sleep 0.5
check "block tira a escolhida daquela tela" "$(mon "$first" "' '.join(d['islands'])")" "barra"
check "e a lista escrita continua visível, separada do resultado" \
    "$(mon "$first" "' '.join(d['listed'])")" "dock"

v monitor "$first" set policy only >/dev/null; sleep 0.5
check "only, com a mesma lista, dá exatamente o complemento" \
    "$(mon "$first" "' '.join(d['islands'])")" "dock"

check "nomear uma island que não existe é recusado" \
    "$(v monitor "$first" set islands '["fantasma"]' 2>&1 >/dev/null | grep -c 'no such island')" "1"
check "e a lista boa continua lá depois da recusa" \
    "$(mon "$first" "' '.join(d['listed'])")" "dock"

# --------------------------- a política não ressuscita uma desativada
v island dock set enabled false >/dev/null; sleep 0.5
check "'only dock' numa tela não religa uma dock desativada (14.4)" \
    "$(mon "$first" "' '.join(d['islands']) or 'nada'")" "nada"
v island dock set enabled true >/dev/null
v monitor "$first" set policy all >/dev/null; sleep 0.5

# -------------------------- uma tela desligada continua configurável
check "configurar uma tela que não está ligada funciona" \
    "$(v monitor DP-99 set policy only >/dev/null; sleep 0.3; mon DP-99 "d['policy']")" "only"
check "e ela aparece no list marcada como desligada, em vez de sumir" \
    "$(v monitor list | python3 -c "
import json,sys
m = [x for x in json.load(sys.stdin) if x['name'] == 'DP-99'][0]
print(m['connected'])")" "False"

# ----------------------------------------------- as recusas de chave
check "uma chave que não existe é recusada com a lista do que existe" \
    "$(v monitor "$first" set escala 2 2>&1 >/dev/null | grep -c 'factor, policy, islands')" "1"
# A gramática é alvo-primeiro (4b.2), então "set" cai na posição do nome
# e o que falta é o nome, não a chave.
check "set sem nome de monitor é recusado dizendo o que falta" \
    "$(v monitor set factor 2 2>&1 >/dev/null | grep -c 'needs a monitor name')" "1"

exit $fail
