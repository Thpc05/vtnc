#!/usr/bin/env bash
# Camada 3 da 0.522: renomear, duplicar e desativar.
#
# Contra shell viva no aninhado, porque a medida que importa não é "a CLI
# escreveu" — é o que a decisão 14.4 diz em letras: a island desativada
# "não aparece NEM RESPONDE À CLI". Uma island desativada que ainda
# responde seria um script mandando chamar uma page, nada acontecendo na
# tela, e nenhum erro: o pior tipo de silêncio.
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
    *) echo "island-block14.sh: RECUSANDO — pastas não descartáveis" >&2; exit 1 ;;
esac

export VTNC_CONFIG_DIR="$cfg" VTNC_PLUGIN_DIR="$plugins" VTNC_STATE_DIR="$state"
v() { "$here/cli/vtnc" "$@"; }

cat >"$cfg/config.json" <<'JSON'
{ "cell": { "base": 8 }, "monitors": {},
  "islands": [
    { "name": "barra", "anchor": { "top": true }, "offset": {"x":0,"y":0},
      "size": {"w":8,"h":3}, "gap": 0, "layer": "top", "page": "dash" }
  ],
  "pages": { "dash": { "grid": {"cols":10,"rows":4}, "widgets": [
      { "module": "vtnc.clock", "cell": {"x":0,"y":0,"w":6,"h":2} } ] } },
  "plugins": {},
  "hyprland": { "enabled": false, "keybinds": [
      { "key": "SUPER + B", "commands": ["vtnc island barra call dash"], "enabled": true },
      { "key": "SUPER + C", "commands": ["vtnc island barraca end"], "enabled": true } ] } }
JSON

"$here/tools/headless/nested.sh" start "$env_f" || exit 1
# shellcheck disable=SC1090
source "$env_f"
if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" || "$HYPRLAND_INSTANCE_SIGNATURE" == "$real_sig" ]]; then
    echo "island-block14.sh: RECUSANDO — instância aninhada não comprovada" >&2
    exit 1
fi

QT_QPA_PLATFORM=wayland qs -p "$here" -n >"$cfg/qs.log" 2>&1 &
QS_PID=$!
for _ in $(seq 1 80); do v island list >/dev/null 2>&1 && break; sleep 0.2; done
sleep 1

names() { v island list | python3 -c "
import json,sys
print(' '.join(i['name'] for i in json.load(sys.stdin)))"; }
cfg_names() { python3 -c "
import json,sys
print(' '.join(i['name'] for i in json.load(open('$cfg/config.json'))['islands']))"; }

# ----------------------------------------------------------- duplicar
check "duplicar devolve o nome com sufixo chamável pela CLI, sem sublinhado" \
    "$(v island barra duplicate | python3 -c 'import json,sys; print(json.load(sys.stdin)["name"])')" \
    "barra-copia"
sleep 0.5
check "e a cópia aparece na shell" "$(names)" "barra barra-copia"
check "a cópia veste a MESMA page: ela é reutilizável (1b.3)" \
    "$(v island barra-copia get | python3 -c 'import json,sys; print(json.load(sys.stdin)["page"])')" \
    "dash"
check "e cai num lugar livre, não em cima da original (1c.6)" \
    "$(v island barra-copia get | python3 -c 'import json,sys; o=json.load(sys.stdin)["offset"]; print(o["x"], o["y"])')" \
    "0 3"

v island barra duplicate >/dev/null; sleep 0.3
check "a segunda cópia não repete nome nem lugar" \
    "$(v island barra-copia2 get | python3 -c 'import json,sys; o=json.load(sys.stdin)["offset"]; print(o["y"])')" \
    "6"

# ----------------------------------------------------------- desativar
v island barra-copia set enabled false >/dev/null; sleep 0.5
check "desativada, ela SOME da lista da CLI (14.4)" "$(names)" "barra barra-copia2"
check "mas continua inteira no config.json: desativar guarda tudo" \
    "$(cfg_names)" "barra barra-copia barra-copia2"
check "o get diz que ela está desativada, e não que não existe" \
    "$(v island barra-copia get | python3 -c 'import json,sys; print(json.load(sys.stdin)["error"])')" \
    "island is disabled: barra-copia"
# `page call` devolve a string vazia que a IPC imprime; o que se mede é
# que o comando sai limpo (não é erro chamar uma island desativada, é
# no-op) e que a chamada não a trouxe de volta — a linha seguinte.
check "chamar uma page nela não derruba nada, e não faz nada" \
    "$(v page dash call barra-copia >/dev/null 2>&1; echo "exit=$?")" "exit=0"
sleep 0.3
check "e ela continua fora da lista depois da chamada" "$(names)" "barra barra-copia2"

v island barra-copia set enabled true >/dev/null; sleep 0.5
check "religar traz tudo de volta como estava" \
    "$(v island barra-copia get | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["page"], d["offset"]["y"])')" \
    "dash 3"

# ------------------------------------------------------------ renomear
out=$(v island barra rename topo)
check "renomear avisa quais keybinds citam o nome antigo (14.1)" \
    "$(echo "$out" | python3 -c 'import json,sys; print(",".join(json.load(sys.stdin)["keybindsToFix"]))')" \
    "SUPER + B"
check "e NÃO confunde 'barraca' com 'barra'" \
    "$(echo "$out" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)["keybindsToFix"]))')" \
    "1"
check "o comando do keybind NÃO foi reescrito: a shell avisa, não adivinha" \
    "$(python3 -c "
import json
print(json.load(open('$cfg/config.json'))['hyprland']['keybinds'][0]['commands'][0])")" \
    "vtnc island barra call dash"
sleep 0.5
check "a shell passa a conhecer o nome novo" \
    "$(v island topo get | python3 -c 'import json,sys; print(json.load(sys.stdin)["name"])')" "topo"
check "e o nome antigo deixa de existir, que é exatamente o aviso" \
    "$(v island barra get | python3 -c 'import json,sys; print(json.load(sys.stdin)["error"])')" \
    "no such island: barra"

check "renomear para um nome já usado é recusado" \
    "$(v island topo rename barra-copia 2>&1 >/dev/null | grep -c 'already exists')" "1"
check "renomear para um nome que a linha de comando não cita é recusado" \
    "$(v island topo rename 'Topo Novo' 2>&1 >/dev/null | grep -c 'minusculo')" "1"

# ------------------------------------------------------------- desvestir
v island topo set page "" >/dev/null; sleep 0.5
check "desvestir devolve a island ao estado empty, sem apagá-la" \
    "$(v island topo get | python3 -c 'import json,sys; d=json.load(sys.stdin); print(repr(d["page"]), d["empty"])')" \
    "'' True"
check "e a page continua existindo para as outras" \
    "$(python3 -c "
import json
print(' '.join(json.load(open('$cfg/config.json'))['pages'].keys()))")" "dash"

# ------------------------------------------------- os verbos fora do lugar
check "rename não existe para page" \
    "$(v page dash rename outra 2>&1 >/dev/null | grep -c 'only for the island')" "1"
check "duplicate não existe para plugin" \
    "$(v plugin vtnc duplicate 2>&1 >/dev/null | grep -c 'only for the island')" "1"

exit $fail
