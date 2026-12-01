#!/usr/bin/env bash
# Camada 4 da 0.515: o caminho de volta — um comando dado na CLI chega aos
# pixels do widget na tela.
#
# É o elo que nenhuma outra camada fecha. O `plugin-commands.sh` prova que
# o comando acha a instância que o widget segura; o `plugin-render-check.sh`
# prova que um valor do service vira pixels. Falta provar que uma MUDANÇA
# feita pelo comando propaga — isto é, que o vínculo está vivo e não foi
# lido uma vez na criação do widget.
#
# Por isso aqui a shell é a de verdade (`qs -p`), e não um harness: um
# harness não tem IpcHandler, então não haveria CLI para chamar. E por isso
# são DUAS capturas, antes e depois: uma só não distingue "o vínculo está
# vivo" de "o valor já nasceu assim".
#
# Rodando no aninhado (padrão) ele captura o output headless. Com
# NESTED_PID já no ambiente, usa a sessão que estiver lá — é assim que ele
# roda na tela real do Theo.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
outdir="${1:-$here/tests/visual}"
cfg=$(mktemp -d); plugins=$(mktemp -d); state=$(mktemp -d)
own_nest=""

cleanup() {
    [[ -n "${QS_PID:-}" ]] && kill "$QS_PID" 2>/dev/null
    if [[ -n "$own_nest" ]]; then
        "$here/tools/headless/nested.sh" stop "$own_nest" || true
        rm -f "$own_nest"
    fi
    rm -rf "$cfg" "$plugins" "$state"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

case "$cfg:$plugins:$state" in
    /tmp/*:/tmp/*:/tmp/*) ;;
    *) echo "plugin-command-render.sh: RECUSANDO — pastas não descartáveis" >&2; exit 1 ;;
esac

# ---------------------------------------------------- o plugin descartável
mkdir -p "$plugins/shapes/modules/counter/faces/plain" "$plugins/shapes/services/pulse"
cat >"$plugins/shapes/plugin.json" <<'JSON'
{ "id": "shapes", "version": "1.0.0", "pluginApi": 1, "author": "ninguem",
  "modules": ["modules/counter"], "faces": ["modules/counter/faces/plain"],
  "services": ["services/pulse"] }
JSON
cat >"$plugins/shapes/services/pulse/meta.json" <<'JSON'
{ "service": "pulse", "title": "Pulse", "component": "Pulse.qml",
  "commands": [ { "name": "beat", "verbs": ["call", "get"], "summary": "Bate uma vez" } ] }
JSON
cat >"$plugins/shapes/services/pulse/Pulse.qml" <<'QML'
import QtQml
QtObject {
    id: service
    property int beats: 0
    readonly property string label: "beats = " + beats
    function cli(name, verb, args) {
        if (name === "beat")
            return verb === "call" ? { beats: ++service.beats } : { beats: service.beats };
        return { error: "nao conheco " + name };
    }
}
QML
cat >"$plugins/shapes/modules/counter/meta.json" <<'JSON'
{ "module": "counter", "title": "Counter", "component": "Counter.qml",
  "services": ["shapes.pulse"], "defaultFace": "plain", "placeable": true,
  "defaultCell": { "w": 8, "h": 2 } }
JSON
cat >"$plugins/shapes/modules/counter/Counter.qml" <<QML
import QtQuick
import "file:$here/core" as VtncCore
Item {
    id: root
    property var widgetConfig: ({})
    property var services: ({})
    readonly property string label: {
        const pulse = root.services["shapes.pulse"];
        return pulse ? pulse.label : "SEM SERVICE";
    }
    readonly property string faceUrl: VtncCore.PluginRegistry.catalog
        ? VtncCore.PluginRegistry.resolvedFaceUrl("shapes.counter", "plain") : ""
    onFaceUrlChanged: root.loadFace()
    function loadFace() {
        if (root.faceUrl === "") return;
        faceLoader.setSource(root.faceUrl, { label: Qt.binding(() => root.label) });
    }
    Loader { id: faceLoader; anchors.fill: parent; Component.onCompleted: root.loadFace() }
}
QML
cat >"$plugins/shapes/modules/counter/faces/plain/meta.json" <<'JSON'
{ "face": "plain", "module": "shapes.counter", "title": "Plain", "component": "Plain.qml" }
JSON
cat >"$plugins/shapes/modules/counter/faces/plain/Plain.qml" <<'QML'
import QtQuick
Item {
    id: face
    required property string label
    property var options: ({})
    Rectangle {
        anchors.fill: parent
        radius: 4
        color: "#7a1f5a"
        border.color: "#ff5fc8"
        border.width: 1
        Text {
            anchors.centerIn: parent
            text: face.label
            color: "#ffd6f1"
            font.pixelSize: 16
        }
    }
}
QML

cat >"$cfg/config.json" <<'JSON'
{ "cell": { "base": 10 }, "monitors": {},
  "islands": [
    { "name": "bar", "anchor": { "top": true, "left": true },
      "offset": {"x":2,"y":2}, "size": {"w":16,"h":3}, "gap": 0,
      "layer": "overlay", "page": "demo" }
  ],
  "pages": { "demo": { "grid": {"cols":16,"rows":3}, "widgets": [
      { "module": "shapes.counter", "cell": {"x":0,"y":0,"w":16,"h":3} } ] } },
  "plugins": {} }
JSON

export VTNC_CONFIG_DIR="$cfg" VTNC_PLUGIN_DIR="$plugins" VTNC_STATE_DIR="$state"

if [[ -z "${NESTED_PID:-}" ]]; then
    own_nest=$(mktemp)
    if ! "$here/tools/headless/nested.sh" start "$own_nest"; then
        echo "FAIL: o compositor aninhado não subiu."
        exit 1
    fi
    # shellcheck disable=SC1090
    source "$own_nest"
fi

QT_QPA_PLATFORM=wayland qs -p "$here" -n >"$cfg/qs.log" 2>&1 &
QS_PID=$!
for _ in $(seq 1 80); do "$here/cli/vtnc" island list >/dev/null 2>&1 && break; sleep 0.2; done
sleep 2

monitor=$(hyprctl monitors -j | python3 -c 'import json,sys; print(json.load(sys.stdin)[0]["name"])')
shot() { grim -o "$monitor" -l 0 "$1" 2>/dev/null || grim -l 0 "$1"; }

shot "$outdir/plugin-command-before.png"
"$here/cli/vtnc" shapes beat call >/dev/null
"$here/cli/vtnc" shapes beat call >/dev/null
sleep 1
shot "$outdir/plugin-command-after.png"

echo "OK: duas capturas em $outdir — olhe o retângulo rosa no canto superior esquerdo:"
echo "    plugin-command-before.png  deve dizer  \"beats = 0\""
echo "    plugin-command-after.png   deve dizer  \"beats = 2\""
echo
echo "    Se as duas disserem a mesma coisa, o vínculo não está vivo: o widget"
echo "    leu o service uma vez e nunca mais — e nada no log diria isso."
echo "    Se disserem \"SEM SERVICE\", o canal de injeção não chegou ao widget."
