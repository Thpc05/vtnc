#!/usr/bin/env bash
# 0.535: configurar a ação de um widget pela página Pages chega ao
# config.json pelo cli/vtnc real.
#
# Dois controles, dois caminhos (3b.2): o campo de comando livre e o chip
# de uma ação que o module oferece. Um funcionar não diz nada sobre o
# outro, então os dois são exercidos.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cfg=$(mktemp -d); plug=$(mktemp -d)
harness="$here/.widget-action-click-path-test.qml"
fail=0
trap 'rm -f "$harness"; rm -rf "$cfg" "$plug"' EXIT

case "$cfg:$plug" in /tmp/*:/tmp/*) ;; *) echo "RECUSANDO" >&2; exit 1 ;; esac

check() {
    local desc="$1" got="$2" expected="$3"
    if [[ "$got" == "$expected" ]]; then echo "OK: $desc"
    else echo "FAIL: $desc — esperado [$expected], obtido [$got]"; fail=1; fi
}

sed 's#\.\./\.\./#./#g' "$here/tests/cli/widget-action-click-path.qml" >"$harness"

# Um module de terceiro com uma AÇÃO declarada: nenhum module do vtnc tem
# uma hoje, porque uma ação útil precisa de um alvo que só o usuário sabe.
mkdir -p "$plug/exemplo/modules/volume/faces/bar"
cat >"$plug/exemplo/plugin.json" <<'JSON'
{ "id": "exemplo", "version": "1.0.0", "pluginApi": 1, "author": "teste",
  "description": "Ação declarada e scroll reservado.",
  "modules": ["modules/volume"], "faces": ["modules/volume/faces/bar"], "services": [] }
JSON
cat >"$plug/exemplo/modules/volume/meta.json" <<'JSON'
{ "module": "volume", "title": "Volume", "component": "Volume.qml",
  "services": [], "defaultFace": "bar", "placeable": true,
  "defaultCell": { "w": 4, "h": 2 }, "provides": [],
  "inputs": { "click": {}, "scroll": { "reserved": true, "why": "the volume lives on the scroll" } },
  "actions": [ { "name": "mute", "title": "Mute", "command": ["island", "{island}", "end"] } ] }
JSON
printf 'import QtQuick\nItem { property var widgetConfig: ({}) }\n' \
    >"$plug/exemplo/modules/volume/Volume.qml"
cat >"$plug/exemplo/modules/volume/faces/bar/meta.json" <<'JSON'
{ "face": "bar", "module": "exemplo.volume", "title": "Bar", "component": "Bar.qml" }
JSON
printf 'import QtQuick\nRectangle { color: "#444" }\n' \
    >"$plug/exemplo/modules/volume/faces/bar/Bar.qml"

python3 - "$cfg/config.json" <<'PY'
import json, sys
json.dump({
    "cell": {"base": 8}, "monitors": {}, "islands": [], "plugins": {},
    "pages": {"dash": {"grid": {"cols": 20, "rows": 6}, "widgets": [
        {"module": "vtnc.clock", "cell": {"x": 0, "y": 0, "w": 6, "h": 2},
         "inputs": {"click": {"command": "page outra call {island}"}}},
        {"module": "exemplo.volume", "cell": {"x": 8, "y": 0, "w": 4, "h": 2}},
    ]}},
}, open(sys.argv[1], "w"))
PY

log=$(VTNC_CONFIG_DIR="$cfg" VTNC_PLUGIN_DIR="$plug" QT_QPA_PLATFORM=offscreen \
    timeout 40 qs -p "$harness" -n 2>&1 || true)

widget() { # $1 = índice do widget, imprime os inputs dele
    python3 -I -c '
import json, sys
w = json.load(open(sys.argv[1]))["pages"]["dash"]["widgets"][int(sys.argv[2])]
print(json.dumps(w.get("inputs"), sort_keys=True))' "$cfg/config.json" "$1"
}

check "o campo de comando foi achado, já com o que estava na config" \
    "$(echo "$log" | grep -c 'ACTIONCLICKPATH: campo achado com \[page outra call {island}\]')" "1"

# O caminho inteiro: TextInput -> setInput -> writeWidgets -> CliRunner ->
# cli/vtnc -> config.json.
check "digitar um comando e confirmar chega ao disco" \
    "$(widget 0)" '{"click": {"command": "island vinda-do-campo create"}}'

check "o chip da ação do module foi achado" \
    "$(echo "$log" | grep -c 'ACTIONCLICKPATH: clicando o chip Mute')" "1"

# O chip grava a AÇÃO pelo nome, e não o comando dela: a ação é do
# module, e se ele mudar o comando dela o widget acompanha.
check "clicar o chip liga a ação pelo nome, não pelo comando" \
    "$(widget 1)" '{"click": {"action": "mute"}}'

check "e não inventou entrada nenhuma além da que foi tocada" \
    "$(widget 1 | python3 -I -c 'import json,sys; print(len(json.load(sys.stdin)))')" "1"

[[ $fail -ne 0 ]] && { echo "--- log ---"; echo "$log" | grep -i 'actionclickpath\|warn\|error' | head -15; }
exit $fail
