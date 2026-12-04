#!/usr/bin/env bash
# Camada 3 da 0.521: criar e apagar island.
#
# Contra shell viva no aninhado, e não contra o config.json, porque a
# pergunta desta etapa não é "a CLI escreveu" — é "a island passou a
# existir para a shell". `island list` é IPC: ele mostra o que a shell
# enxerga. Uma island escrita no arquivo e ignorada pela shell até o
# próximo arranque seria o mesmo defeito, com o teste passando.
#
# Mede também o que NÃO acontece: apagar uma island não pode levar junto a
# page que ela vestia.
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
    *) echo "island-create.sh: RECUSANDO — as pastas não são descartáveis" >&2; exit 1 ;;
esac

export VTNC_CONFIG_DIR="$cfg" VTNC_PLUGIN_DIR="$plugins" VTNC_STATE_DIR="$state"
v() { "$here/cli/vtnc" "$@"; }

# Começa VAZIA, de propósito: é o estado em que a config do Theo estava
# quando esta etapa nasceu, e o estado em que toda instalação nova começa.
cat >"$cfg/config.json" <<'JSON'
{ "cell": { "base": 8 }, "monitors": {}, "islands": [],
  "pages": { "bar": { "grid": {"cols":10,"rows":4}, "widgets": [
      { "module": "vtnc.clock", "cell": {"x":0,"y":0,"w":6,"h":2} } ] } },
  "plugins": {} }
JSON

"$here/tools/headless/nested.sh" start "$env_f" || exit 1
# shellcheck disable=SC1090
source "$env_f"
if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" || "$HYPRLAND_INSTANCE_SIGNATURE" == "$real_sig" ]]; then
    echo "island-create.sh: RECUSANDO — instância aninhada não comprovada" >&2
    exit 1
fi

QT_QPA_PLATFORM=wayland qs -p "$here" -n >"$cfg/qs.log" 2>&1 &
QS_PID=$!
for _ in $(seq 1 80); do v island list >/dev/null 2>&1 && break; sleep 0.2; done
sleep 1

names() { v island list | python3 -c "
import json,sys
print(' '.join(i['name'] for i in json.load(sys.stdin)))"; }
cfg_keys() { python3 -c "import json,sys; print($1)" <"$cfg/config.json"; }

# --------------------------------------------- a shell parte de zero island
check "a shell começa sem island nenhuma" "$(names)" ""

# --------------------------------------------------------- criar
check "criar sem nome devolve o nome automático (14.1)" \
    "$(v island create | python3 -c 'import json,sys; print(json.load(sys.stdin)["name"])')" \
    "island1"
sleep 0.5
check "e a SHELL passa a enxergá-la, sem reiniciar" "$(names)" "island1"

check "a island nova nasce sem page, para desenhar o estado empty (14.3)" \
    "$(v island island1 get | python3 -c 'import json,sys; print(repr(json.load(sys.stdin)["page"]))')" \
    "''"
check "e nasce ancorada, senão o usuário não acha o que acabou de criar" \
    "$(v island island1 get | python3 -c 'import json,sys; print(json.load(sys.stdin)["anchor"].get("top"))')" \
    "True"

v island create >/dev/null; sleep 0.3
check "o segundo nome automático não repete o primeiro" "$(names)" "island1 island2"

check "um nome escolhido pelo usuário também serve" \
    "$(v island barra create | python3 -c 'import json,sys; print(json.load(sys.stdin)["name"])')" \
    "barra"

# ------------------------------------------------------- as recusas
check "criar duas vezes o mesmo nome é recusado" \
    "$(v island barra create 2>&1 >/dev/null | grep -c 'already exists')" "1"
check "um nome que a linha de comando não saberia citar é recusado" \
    "$(v island 'Minha Island' create 2>&1 >/dev/null | grep -c 'minusculo')" "1"
check "e a recusa não deixou lixo na config" \
    "$(cfg_keys "' '.join(i['name'] for i in json.load(sys.stdin)['islands'])")" \
    "island1 island2 barra"
check "apagar uma island que não existe é recusado" \
    "$(v island fantasma delete 2>&1 >/dev/null | grep -c 'no such island')" "1"

# ------------------------------------------------------------ apagar
v island barra set page bar >/dev/null; sleep 0.3
check "a island vestida diz qual page vestia ao ser apagada" \
    "$(v island barra delete | python3 -c 'import json,sys; print(json.load(sys.stdin)["wasWearing"])')" \
    "bar"
sleep 0.5
check "e some da shell" "$(names)" "island1 island2"
check "mas a page continua existindo: ela é reutilizável (1b.3)" \
    "$(cfg_keys "' '.join(json.load(sys.stdin)['pages'].keys())")" "bar"

v island island1 delete >/dev/null; sleep 0.3
check "apagar do meio libera o nome de volta" \
    "$(v island create | python3 -c 'import json,sys; print(json.load(sys.stdin)["name"])')" \
    "island1"

# -------------------------------------------- os verbos fora do lugar
check "create não existe para autohide" \
    "$(v autohide create 2>&1 >/dev/null | grep -c 'only for the page and island')" "1"
check "delete não existe para hyprland" \
    "$(v hyprland delete 2>&1 >/dev/null | grep -c 'only for the page, plugin, island and preset')" "1"

exit $fail
