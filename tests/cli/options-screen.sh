#!/usr/bin/env bash
# Camada 3 da 0.516: a tela própria de uma face — o escape da 3.4.
#
# A 3.4d chama este ponto de "exatamente onde a regra se perde" e manda que
# ele tenha limites explícitos. Aqui os limites são medidos CLICANDO, com
# uma tela de terceiro de verdade carregada pela Settings.
#
# Três coisas que só este teste prova:
#
#   1. a tela de um plugin, carregada por URL absoluta, escreve no
#      config.json — pelo `setOption` que recebeu, e não por alcançar a
#      Config (que ela não alcança: por URL absoluta veria uma cópia, 4.14);
#   2. a MESMA tela não escreve fora do schema. É o limite central: sem ele
#      a tela decidiria o que cabe na configuração em vez de só desenhar o
#      que o schema declarou;
#   3. uma tela que não compila não deixa a página em branco — os controles
#      gerados voltam, e há um chip para clicar.
#
# Offscreen, como os outros click-paths: não precisa de compositor.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cfg=$(mktemp -d); plugins=$(mktemp -d)
harness="$here/.options-screen-test.qml"
fail=0

cleanup() { rm -f "$harness"; rm -rf "$cfg" "$plugins"; }
trap cleanup EXIT
trap 'exit 130' INT TERM

check() {
    local desc="$1" got="$2" expected="$3"
    if [[ "$got" == "$expected" ]]; then echo "OK: $desc"
    else echo "FAIL: $desc — esperado [$expected], obtido [$got]"; fail=1; fi
}

case "$cfg:$plugins" in
    /tmp/*:/tmp/*) ;;
    *) echo "options-screen.sh: RECUSANDO — pastas não descartáveis" >&2; exit 1 ;;
esac

sed 's#\.\./\.\./modules/pages-editor#./modules/pages-editor#' \
    "$here/tests/cli/options-screen.qml" >"$harness"

# --------------------------------------------------- o plugin descartável
mk_plugin() { # $1 = id, $2 = corpo do Options.qml
    local root="$plugins/$1"
    mkdir -p "$root/modules/badge/faces/own"
    cat >"$root/plugin.json" <<JSON
{ "id": "$1", "version": "1.0.0", "pluginApi": 1, "author": "ninguem",
  "modules": ["modules/badge"], "faces": ["modules/badge/faces/own"] }
JSON
    cat >"$root/modules/badge/meta.json" <<'JSON'
{ "module": "badge", "title": "Badge", "component": "Badge.qml",
  "defaultFace": "own", "placeable": true, "defaultCell": { "w": 4, "h": 2 },
  "provides": [ { "name": "label", "kind": "string", "doc": "O texto que este module entrega as faces dele." } ] }
JSON
    cat >"$root/modules/badge/Badge.qml" <<'QML'
import QtQuick
Item { property var widgetConfig: ({}); readonly property string label: "badge" }
QML
    cat >"$root/modules/badge/faces/own/meta.json" <<JSON
{ "face": "own", "module": "$1.badge", "title": "Own", "component": "Own.qml",
  "optionsScreen": { "component": "Options.qml", "rows": 4 },
  "options": [
    { "key": "glow", "kind": "toggle", "title": "Glow", "default": true } ] }
JSON
    cat >"$root/modules/badge/faces/own/Own.qml" <<'QML'
import QtQuick
Item { required property string label; property var options: ({}) }
QML
    printf '%s\n' "$2" >"$root/modules/badge/faces/own/Options.qml"
}

# A tela própria, como um terceiro a escreveria: ela NÃO importa nada da
# shell. Só usa o que lhe foi injetado — `values` e `setOption`.
read -r -d '' GOOD_SCREEN <<'QML' || true
import QtQuick

Item {
    id: screen
    property var values: ({})
    property var setOption: null

    Row {
        spacing: 8

        Rectangle {
            width: 60; height: 20; color: "#3a6ea5"
            Text { text: "flip"; color: "white"; anchors.centerIn: parent }
            MouseArea {
                anchors.fill: parent
                onClicked: screen.setOption("glow", !screen.values.glow)
            }
        }

        // O que um plugin mal-intencionado (ou só desatento) tentaria: uma
        // chave que o schema dele não declara.
        Rectangle {
            width: 60; height: 20; color: "#8a3a3a"
            Text { text: "cheat"; color: "white"; anchors.centerIn: parent }
            MouseArea {
                anchors.fill: parent
                onClicked: screen.setOption("backdoor", "qualquer coisa")
            }
        }
    }
}
QML

mk_plugin shapes "$GOOD_SCREEN"
mk_plugin broken "import QtQuick
Item { isto aqui nao e QML }"

cat >"$cfg/config.json" <<'JSON'
{ "cell": { "base": 8 }, "monitors": {}, "islands": [],
  "pages": { "bar": { "grid": { "cols": 20, "rows": 4 }, "widgets": [
      { "module": "shapes.badge", "cell": { "x": 0, "y": 0, "w": 4, "h": 2 } },
      { "module": "broken.badge", "cell": { "x": 5, "y": 0, "w": 4, "h": 2 } } ] } },
  "plugins": {} }
JSON

stored() { python3 -c "
import json
w = json.load(open('$cfg/config.json'))['pages']['bar']['widgets'][$1]
print(json.dumps(w.get('options', {}).get('own', {}), sort_keys=True))"; }

# ------------------------------- a varredura, antes de qualquer clique
export VTNC_CONFIG_DIR="$cfg" VTNC_PLUGIN_DIR="$plugins"
# `plugin get` é IPC e aqui não há shell; a varredura confere-se direto
# pelo catálogo, que é o mesmo código que a shell roda.
scan=$(node --input-type=module -e "
import { loadCatalog } from '$here/cli/lib/plugins.js';
const c = loadCatalog();
console.log(JSON.stringify(c.problems));" 2>&1)
check "nenhum dos dois plugins tem problema de manifesto: quebrar é em tempo de carga, não de varredura" \
    "$scan" "[]"
check "nenhum dos dois widgets tem opção guardada ainda" \
    "$(stored 0)$(stored 1)" "{}{}"

# ---------------------------------------------------------- os cliques
log=$(VTNC_CONFIG_DIR="$cfg" VTNC_PLUGIN_DIR="$plugins" QT_QPA_PLATFORM=offscreen \
    timeout 30 qs -p "$harness" -n 2>&1 || true)

[[ -n "${OPTIONSCREEN_DEBUG:-}" ]] && echo "$log" | grep -vE "^\\s*$" | tail -30
check "a tela própria do plugin foi carregada e tinha o que clicar" \
    "$(echo "$log" | grep -c 'clicando "flip"')" "1"
check "o clique nela chegou ao config.json" "$(stored 0)" '{"glow": false}'

check "a mesma tela tentou escrever fora do schema" \
    "$(echo "$log" | grep -c 'clicando "cheat"')" "1"
check "e a shell RECUSOU: a chave inventada não entrou" "$(stored 0)" '{"glow": false}'
check "a recusa ficou visível, em vez de silenciosa" \
    "$(echo "$log" | grep -c 'recusa=\[backdoor: ')" "1"
check "o motivo diz que a chave não está no schema" \
    "$(echo "$log" | grep -c 'nao esta no schema' | awk '{print ($1>0) ? "sim" : "nao"}')" "sim"

# Esta e a medida da corrida: os tres cliques acontecem em sequencia
# rapida, em DOIS widgets diferentes. Antes da 0.516 o ultimo apagava o
# primeiro, porque cada mutacao reescrevia a lista inteira a partir de um
# retrato que ainda nao tinha a mudanca anterior.
check "duas escritas rápidas em widgets diferentes não se apagam" \
    "$(stored 0)|$(stored 1)" '{"glow": false}|{"glow": false}'

check "a tela que não compila caiu nos controles gerados" \
    "$(echo "$log" | grep -c 'clicando "on"')" "1"
check "e o controle gerado escreve igual, pelo mesmo caminho" "$(stored 1)" '{"glow": false}'

check "o harness terminou limpo" "$(echo "$log" | grep -c 'nao achei nada clicavel')" "0"

exit $fail
