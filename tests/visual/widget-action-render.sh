#!/usr/bin/env bash
# Camada 4 da 0.535: a configuração da ação, dentro da página Pages.
#
# O que se olha: as três entradas que o clock aceita, cada uma com o
# campo de comando; a dica dos marcadores; e, no widget de teste que
# reserva o scroll, a linha travada COM o motivo. Uma travada sem motivo
# parece defeito.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
cfg=$(mktemp -d); state=$(mktemp -d); plug=$(mktemp -d)
harness="$root/.widget-action-render-test.qml"
own_nest=""

cleanup() {
    if [[ -n "$own_nest" ]]; then
        "$root/tools/headless/nested.sh" stop "$own_nest" || true
        rm -f "$own_nest"
    fi
    rm -f "$harness"
    rm -rf "$cfg" "$state" "$plug"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

case "$cfg:$state:$plug" in /tmp/*:/tmp/*:/tmp/*) ;; *) echo "RECUSANDO" >&2; exit 1 ;; esac

sed 's#\.\./\.\./#./#g' "$here/settings-render.qml" >"$harness"

if [[ -z "${NESTED_PID:-}" ]]; then
    own_nest=$(mktemp)
    "$root/tools/headless/nested.sh" start "$own_nest" || { echo "FAIL: compositor aninhado"; exit 1; }
    # shellcheck disable=SC1090
    source "$own_nest"
fi

# Um plugin de teste com uma AÇÃO declarada e uma entrada RESERVADA. Os
# modules do vtnc não têm ação nenhuma hoje — uma ação útil precisa de um
# alvo que só o usuário sabe —, então sem isto o dropdown nunca apareceria
# num render.
mkdir -p "$plug/exemplo/modules/volume/faces/bar"
cat >"$plug/exemplo/plugin.json" <<'JSON'
{
  "id": "exemplo", "version": "1.0.0", "pluginApi": 1, "author": "teste",
  "description": "Um widget com ação declarada e scroll reservado.",
  "modules": ["modules/volume"], "faces": ["modules/volume/faces/bar"], "services": []
}
JSON
cat >"$plug/exemplo/modules/volume/meta.json" <<'JSON'
{
  "module": "volume", "title": "Volume", "component": "Volume.qml",
  "services": [], "defaultFace": "bar", "placeable": true,
  "defaultCell": { "w": 4, "h": 2 },
  "provides": [],
  "inputs": {
    "click": { "action": "mute" },
    "scroll": { "reserved": true, "why": "the volume lives on the scroll" }
  },
  "actions": [
    { "name": "mute", "title": "Mute", "command": ["island", "{island}", "end"] }
  ]
}
JSON
cat >"$plug/exemplo/modules/volume/Volume.qml" <<'QML'
import QtQuick
Item { property var widgetConfig: ({}) }
QML
cat >"$plug/exemplo/modules/volume/faces/bar/meta.json" <<'JSON'
{ "face": "bar", "module": "exemplo.volume", "title": "Bar", "component": "Bar.qml" }
JSON
cat >"$plug/exemplo/modules/volume/faces/bar/Bar.qml" <<'QML'
import QtQuick
Rectangle { color: "#444" }
QML

python3 - "$cfg/config.json" <<'PY'
import json, sys
json.dump({
    "cell": {"base": 8}, "monitors": {}, "islands": [], "plugins": {},
    "pages": {"demo": {"grid": {"cols": 20, "rows": 6}, "widgets": [
        {"module": "vtnc.clock", "cell": {"x": 0, "y": 0, "w": 6, "h": 2},
         "inputs": {"click": {"command": "page outra call {island}"}}},
        {"module": "exemplo.volume", "cell": {"x": 8, "y": 0, "w": 4, "h": 2}},
    ]}},
    "autohide": {"enabled": False, "mode": "always", "distance": 2},
    "hyprland": {"enabled": False, "keybinds": []},
    "theme": {"mode": "dark", "scheme": "scheme-tonal-spot", "colors": {"light": {}, "dark": {}}},
}, open(sys.argv[1], "w"))
PY

rm -f "$here/widget-action.png"
VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" VTNC_PLUGIN_DIR="$plug" \
    VTNC_RENDER_OUT="$here/widget-action.png" VTNC_RENDER_PAGE="Pages" \
    timeout 40 env QT_QPA_PLATFORM=wayland qs -p "$harness" -n >/dev/null 2>&1
[[ -s "$here/widget-action.png" ]] || { echo "FAIL: nada foi renderizado"; exit 1; }

echo "OK: widget-action.png"
echo
echo "  No relógio: Click, Right click e Hover, cada um com o campo de"
echo "  comando. O Click já traz 'page outra call {island}' escrito, e"
echo "  abaixo a dica de que {island} e {page} existem."
echo
echo "  No volume: o chip 'Mute' no Click (a ação que o module oferece) e"
echo "  o Scroll TRAVADO, dizendo que o module o guarda para si e por quê."
echo "  Travado sem motivo pareceria defeito."
