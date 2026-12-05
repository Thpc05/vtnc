#!/usr/bin/env bash
# Camada 4 da 0.516: a tela própria de uma face de terceiro, desenhada
# dentro da Settings, e a queda ao lado dela.
#
# O click-path prova que o botão da tela escreve. Isto prova a outra
# metade, que nenhum teste automático pega: que a tela do plugin aparece
# no lugar certo, com o tamanho que declarou, SEM os controles gerados
# por baixo — e que o widget vizinho, cuja tela não compila, mostra os
# controles gerados e o aviso, em vez de um buraco.
#
# Reusa o harness da settings-render: ele já abre a Settings numa página
# escolhida por variável de ambiente.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
out="${1:-$here/options-screen.png}"
cfg=$(mktemp -d); plugins=$(mktemp -d)
harness="$root/.options-screen-render-test.qml"
own_nest=""

cleanup() {
    if [[ -n "$own_nest" ]]; then
        "$root/tools/headless/nested.sh" stop "$own_nest" || true
        rm -f "$own_nest"
    fi
    rm -f "$harness"
    rm -rf "$cfg" "$plugins"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

case "$cfg:$plugins" in
    /tmp/*:/tmp/*) ;;
    *) echo "options-screen-render.sh: RECUSANDO — pastas não descartáveis" >&2; exit 1 ;;
esac

# O core entra na reescrita junto com o settings: desde a 0.527 o
# settings-render.qml importa "../../core", que a partir da raiz do
# repositorio aponta para FORA dele.
# Reescreve TODO "../../x" para "./x", e nao as pastas uma a uma: o
# harness e compartilhado por nove scripts, e um import novo nele
# quebrava os nove de uma vez, em silencio — o import ficava fora da
# raiz da config, o Quickshell o blackholeava, e o singleton
# simplesmente nao existia.
sed 's#\.\./\.\./#./#g' \
    "$here/settings-render.qml" >"$harness"

mk_plugin() { # $1 = id, $2 = corpo do Options.qml
    local p="$plugins/$1"
    mkdir -p "$p/modules/badge/faces/own"
    cat >"$p/plugin.json" <<JSON
{ "id": "$1", "version": "1.0.0", "pluginApi": 1, "author": "ninguem",
  "modules": ["modules/badge"], "faces": ["modules/badge/faces/own"] }
JSON
    cat >"$p/modules/badge/meta.json" <<'JSON'
{ "module": "badge", "title": "Badge", "component": "Badge.qml",
  "defaultFace": "own", "placeable": true, "defaultCell": { "w": 4, "h": 2 },
  "provides": [ { "name": "label", "kind": "string",
                  "doc": "O texto que este module entrega as faces dele." } ] }
JSON
    cat >"$p/modules/badge/Badge.qml" <<'QML'
import QtQuick
Item { property var widgetConfig: ({}); readonly property string label: "badge" }
QML
    cat >"$p/modules/badge/faces/own/meta.json" <<JSON
{ "face": "own", "module": "$1.badge", "title": "Own", "component": "Own.qml",
  "optionsScreen": { "component": "Options.qml", "rows": 5 },
  "options": [
    { "key": "glow", "kind": "toggle", "title": "Glow", "default": true },
    { "key": "raio", "kind": "number", "title": "Raio", "default": 4,
      "min": 0, "max": 10, "unit": "plain" } ] }
JSON
    cat >"$p/modules/badge/faces/own/Own.qml" <<'QML'
import QtQuick
Item { required property string label; property var options: ({}) }
QML
    printf '%s\n' "$2" >"$p/modules/badge/faces/own/Options.qml"
}

# Uma tela que NÃO se parece com os controles gerados, de propósito: é
# assim que se vê, de olho, que foi ela que desenhou e não o painel.
read -r -d '' SCREEN <<'QML' || true
import QtQuick

Item {
    id: screen
    property var values: ({})
    property var setOption: null

    Rectangle {
        anchors.fill: parent
        anchors.rightMargin: 12
        color: "#1d3b2a"
        border.color: "#4fd28a"
        border.width: 1
        radius: 6

        Column {
            anchors.centerIn: parent
            spacing: 4

            Text {
                text: "this screen came from the plugin"
                color: "#4fd28a"
                font.pixelSize: 11
                font.bold: true
            }
            Row {
                spacing: 10
                Text { text: "glow " + screen.values.glow; color: "#cfe9db"; font.pixelSize: 11 }
                Text { text: "raio " + screen.values.raio; color: "#cfe9db"; font.pixelSize: 11 }
            }
            Rectangle {
                width: 110; height: 20; radius: 10; color: "#4fd28a"
                Text { anchors.centerIn: parent; text: "toggle glow"; color: "#0d1f16"; font.pixelSize: 10 }
                MouseArea { anchors.fill: parent; onClicked: screen.setOption("glow", !screen.values.glow) }
            }
        }
    }
}
QML

mk_plugin shapes "$SCREEN"
mk_plugin broken "import QtQuick
Item { isto aqui nao e QML }"

cat >"$cfg/config.json" <<'JSON'
{ "cell": { "base": 8 }, "monitors": {}, "islands": [],
  "pages": { "demo": { "grid": { "cols": 20, "rows": 4 }, "widgets": [
      { "module": "shapes.badge", "cell": { "x": 0, "y": 0, "w": 4, "h": 2 } },
      { "module": "broken.badge", "cell": { "x": 5, "y": 0, "w": 4, "h": 2 } } ] } },
  "plugins": {} }
JSON

if [[ -z "${NESTED_PID:-}" ]]; then
    own_nest=$(mktemp)
    if ! "$root/tools/headless/nested.sh" start "$own_nest"; then
        echo "FAIL: o compositor aninhado não subiu."
        exit 1
    fi
    # shellcheck disable=SC1090
    source "$own_nest"
fi

rm -f "$out"
log=$(VTNC_CONFIG_DIR="$cfg" VTNC_PLUGIN_DIR="$plugins" VTNC_RENDER_OUT="$out" \
      VTNC_RENDER_PAGE="Pages" timeout 40 env QT_QPA_PLATFORM=wayland qs -p "$harness" -n 2>&1)
status=$?

if [[ ! -s "$out" ]]; then
    echo "FAIL: nada foi renderizado (status $status)."
    echo "$log" | tail -20
    exit 1
fi

echo "OK: renderizado em $out — olhe a página Pages, as duas linhas de widget:"
echo
echo "    shapes.badge  deve mostrar um RETÂNGULO VERDE dizendo \"this screen"
echo "                  came from the plugin\", com os valores e um botão —"
echo "                  e NENHUMA linha de controle gerada por baixo dele."
echo
echo "    broken.badge  deve mostrar o aviso cor de tijolo de que a tela"
echo "                  própria falhou, e logo abaixo os controles gerados"
echo "                  (glow: on/off, raio: - 4 +). É a queda."
echo
echo "    Se o verde não aparecer, o Loader não carregou a tela do plugin."
echo "    Se aparecer verde E as linhas geradas, elas não foram escondidas."
echo "    Se o broken aparecer sem aviso e sem controles, a queda não existe."
