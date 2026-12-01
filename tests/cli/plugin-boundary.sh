#!/usr/bin/env bash
# Camada 3 da 0.514: a fronteira de um plugin, e a remoção que não deixa
# nada para trás.
#
# Tudo o que um plugin tem vive em três lugares — a subárvore em
# config.json, a pasta de estado, e as instâncias de widget nas pages — e
# este script mede os três, antes e depois. Remover é a única coisa
# irreversível que a CLI faz, então as recusas (o embutido, uma pasta fora
# da pasta de plugins) são medidas junto, e não assumidas.
#
# Roda contra shell viva no aninhado porque `plugin list` é IPC: ele mostra
# o que a SHELL enxerga, e não o que a CLI recalcularia. É o que dá valor às
# medidas de desabilitar — a varredura tem de refazer-se sozinha quando o
# config.json muda, senão desligar um plugin só faria efeito no próximo
# arranque.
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

case "$plugins:$state" in
    /tmp/*:/tmp/*) ;;
    *) echo "plugin-boundary.sh: RECUSANDO — as pastas não são descartáveis" >&2; exit 1 ;;
esac

export VTNC_CONFIG_DIR="$cfg" VTNC_PLUGIN_DIR="$plugins" VTNC_STATE_DIR="$state"
v() { "$here/cli/vtnc" "$@"; }

# ------------------------------------------------------ o plugin de teste
mkdir -p "$plugins/shapes/modules/hexclock/faces/neon" "$plugins/shapes/services/pulse"
cat >"$plugins/shapes/plugin.json" <<'JSON'
{ "id": "shapes", "version": "1.0.0", "pluginApi": 1, "author": "ninguem",
  "modules": ["modules/hexclock"], "faces": ["modules/hexclock/faces/neon"],
  "services": ["services/pulse"] }
JSON
cat >"$plugins/shapes/modules/hexclock/meta.json" <<'JSON'
{ "module": "hexclock", "title": "Hex clock", "component": "HexClock.qml",
  "services": ["shapes.pulse"], "defaultFace": "neon", "placeable": true,
  "defaultCell": { "w": 4, "h": 2 } }
JSON
cat >"$plugins/shapes/modules/hexclock/faces/neon/meta.json" <<'JSON'
{ "face": "neon", "module": "shapes.hexclock", "title": "Neon", "component": "Neon.qml" }
JSON
cat >"$plugins/shapes/services/pulse/meta.json" <<'JSON'
{ "service": "pulse", "title": "Pulse", "component": "Pulse.qml" }
JSON
for f in modules/hexclock/HexClock.qml modules/hexclock/faces/neon/Neon.qml services/pulse/Pulse.qml; do
    printf 'import QtQuick\nItem {}\n' >"$plugins/shapes/$f"
done

cat >"$cfg/config.json" <<'JSON'
{ "cell": { "base": 8 }, "monitors": {}, "islands": [],
  "pages": { "bar": { "grid": {"cols":10,"rows":4}, "widgets": [
      { "module": "vtnc.clock", "cell": {"x":0,"y":0,"w":6,"h":2} },
      { "module": "shapes.hexclock", "cell": {"x":6,"y":0,"w":4,"h":2} } ] } },
  "plugins": {} }
JSON

"$here/tools/headless/nested.sh" start "$env_f" || exit 1
# shellcheck disable=SC1090
source "$env_f"
if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" || "$HYPRLAND_INSTANCE_SIGNATURE" == "$real_sig" ]]; then
    echo "plugin-boundary.sh: RECUSANDO — instância aninhada não comprovada" >&2
    exit 1
fi

QT_QPA_PLATFORM=wayland qs -p "$here" -n >"$cfg/qs.log" 2>&1 &
QS_PID=$!
for _ in $(seq 1 80); do v island list >/dev/null 2>&1 && break; sleep 0.2; done
sleep 1

jq_cfg() { python3 -c "import json,sys; print($1)" <"$cfg/config.json"; }
listed() { v plugin list | python3 -c "
import json, sys
for p in json.load(sys.stdin):
    if p['id'] == '$1': print(json.dumps(p.get('$2', 'AUSENTE'))); break
else: print('AUSENTE')"; }

# ------------------------------------------- `set` escreve dentro, e só
v plugin shapes set glow true >/dev/null
v plugin shapes set raio 4 >/dev/null
v plugin shapes set rotulo 'hex bonito' >/dev/null
check "set guarda a opção na subárvore do plugin, e com o tipo certo" \
    "$(jq_cfg "json.dumps(json.load(sys.stdin)['plugins']['shapes']['settings'], sort_keys=True)")" \
    '{"glow": true, "raio": 4, "rotulo": "hex bonito"}'
check "e não criou chave nenhuma fora de plugins[<id>]" \
    "$(jq_cfg "' '.join(sorted(json.load(sys.stdin).keys()))")" \
    "cell islands monitors pages plugins"
check "a subárvore de outro plugin não existe por tabela" \
    "$(jq_cfg "' '.join(sorted(json.load(sys.stdin)['plugins'].keys()))")" "shapes"

# ------------------------------------- instalado ≠ habilitado (decisão 4.3)
check "antes de desabilitar, o module do plugin está no catálogo" \
    "$(listed shapes modules)" '["shapes.hexclock"]'
v plugin shapes set enabled false >/dev/null
sleep 0.8
check "desabilitado, ele continua LISTADO com a versão que declarou" \
    "$(listed shapes version)" '"1.0.0"'
check "mas marcado como desabilitado" "$(listed shapes enabled)" "false"
check "e não entrega module nenhum" "$(listed shapes modules)" "[]"
check "nem face" "$(listed shapes faces)" "[]"
check "desabilitar não é problema — foi o usuário que pediu" \
    "$(listed shapes problems)" "[]"
check "e as opções que ele já tinha continuam lá, intactas" \
    "$(jq_cfg "json.dumps(json.load(sys.stdin)['plugins']['shapes']['settings']['glow'])")" "true"
check "o widget dele continua na page: desabilitar não apaga nada" \
    "$(jq_cfg "str(len(json.load(sys.stdin)['pages']['bar']['widgets']))")" "2"
v plugin shapes set enabled true >/dev/null
sleep 0.8
check "religar o traz de volta inteiro" "$(listed shapes modules)" '["shapes.hexclock"]'

# ------------------------------------------------- as recusas de `delete`
check "o embutido não pode ser removido" \
    "$(v plugin vtnc delete 2>&1 >/dev/null | grep -c 'cannot be removed')" "1"
check "nem um plugin que não existe" \
    "$(v plugin naoexiste delete 2>&1 >/dev/null | grep -c 'no such plugin')" "1"
check "e o vtnc continua inteiro depois das duas recusas" \
    "$(listed vtnc builtin)" "true"
check "o embutido também não aceita set" \
    "$(v plugin vtnc set enabled false 2>&1 >/dev/null | grep -c 'IS the shell')" "1"

# ---------------------------------------- a remoção: os três lugares e o disco
mkdir -p "$state/plugins/shapes" && echo "dados do plugin" >"$state/plugins/shapes/cache"
removed=$(v plugin shapes delete)
sleep 0.8
check "a remoção diz que apagou a pasta do disco" \
    "$(echo "$removed" | python3 -c 'import json,sys; print(json.load(sys.stdin)["folder"])')" "True"
check "e de que page ela tirou widget" \
    "$(echo "$removed" | python3 -c 'import json,sys; print(json.load(sys.stdin)["widgets"])')" "['bar']"

check "1/4: a subárvore de config sumiu" \
    "$(jq_cfg "' '.join(sorted(json.load(sys.stdin)['plugins'].keys())) or 'vazio'")" "vazio"
check "2/4: a pasta de estado sumiu" \
    "$([[ -e "$state/plugins/shapes" ]] && echo existe || echo sumiu)" "sumiu"
check "3/4: a pasta do plugin sumiu do disco" \
    "$([[ -e "$plugins/shapes" ]] && echo existe || echo sumiu)" "sumiu"
check "4/4: as instâncias de widget dele sumiram das pages" \
    "$(jq_cfg "' '.join(w['module'] for w in json.load(sys.stdin)['pages']['bar']['widgets'])")" \
    "vtnc.clock"
check "e o widget do vtnc na mesma page não foi tocado" \
    "$(jq_cfg "str(len(json.load(sys.stdin)['pages']['bar']['widgets'])) ")" "1"
check "o plugin não aparece mais na varredura" "$(listed shapes version)" "AUSENTE"
check "e o vtnc continua carregando normalmente" "$(listed vtnc problems)" "[]"

# ------------------------- a recusa que protege o que está fora da pasta
# Quem desenvolve um plugin costuma linká-lo para dentro da pasta de
# plugins em vez de copiá-lo. Se a CLI seguisse o link, `delete` apagaria o
# repositório de trabalho dele — e apagar pasta é a única coisa
# irreversível que esta ferramenta faz.
fora=$(mktemp -d)
mkdir -p "$fora/dev-plugin"
cat >"$fora/dev-plugin/plugin.json" <<'JSON'
{ "id": "linkado", "version": "1.0.0", "pluginApi": 1, "author": "ninguem" }
JSON
echo "o trabalho de alguém" >"$fora/dev-plugin/importante.txt"
ln -s "$fora/dev-plugin" "$plugins/linkado"
sleep 0.5
check "a shell enxerga o plugin linkado normalmente" "$(listed linkado version)" '"1.0.0"'
check "mas removê-lo é recusado, porque o alvo está fora da pasta" \
    "$(v plugin linkado delete 2>&1 >/dev/null | grep -c 'refusing to delete')" "1"
check "o aviso diz que é link, em vez de deixar o usuário adivinhar" \
    "$(v plugin linkado delete 2>&1 >/dev/null | grep -c 'symlink')" "1"
check "e o trabalho dele continua intacto" \
    "$([[ -f "$fora/dev-plugin/importante.txt" ]] && echo intacto || echo APAGADO)" "intacto"
rm -rf "$fora"

exit $fail
