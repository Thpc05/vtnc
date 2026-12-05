#!/usr/bin/env bash
# Camada 4 da 0.517: a página Plugins — as duas metades, instalados e
# banco — com um banco git local.
#
# A metade do banco é a que precisa de olho. Ela tem cartão, preview,
# capacidades declaradas e datas, e foi exatamente esse tipo de lista que
# vazou para fora do painel na 0.507 e na 0.508. O cálculo de altura em
# Settings.qml é um chute informado até alguém olhar.
#
# Sem internet: o banco é um repositório git numa pasta temporária.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
out="${1:-$here/plugins-page.png}"
cfg=$(mktemp -d); state=$(mktemp -d); plugins=$(mktemp -d); bank=$(mktemp -d)
harness="$root/.plugins-page-render-test.qml"
own_nest=""

cleanup() {
    if [[ -n "$own_nest" ]]; then
        "$root/tools/headless/nested.sh" stop "$own_nest" || true
        rm -f "$own_nest"
    fi
    rm -f "$harness"
    rm -rf "$cfg" "$state" "$plugins" "$bank"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

case "$cfg:$state:$plugins:$bank" in
    /tmp/*:/tmp/*:/tmp/*:/tmp/*) ;;
    *) echo "plugins-page-render.sh: RECUSANDO — pastas não descartáveis" >&2; exit 1 ;;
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

mk_bank_plugin() { # $1 = id
    local p="$bank/plugins/$1"
    mkdir -p "$p/modules/badge/faces/plain"
    cat >"$p/plugin.json" <<JSON
{ "id": "$1", "version": "1.0.0", "pluginApi": 1, "author": "ninguem",
  "modules": ["modules/badge"], "faces": ["modules/badge/faces/plain"] }
JSON
    cat >"$p/modules/badge/meta.json" <<'JSON'
{ "module": "badge", "title": "Badge", "component": "Badge.qml",
  "defaultFace": "plain", "placeable": true, "defaultCell": { "w": 4, "h": 2 },
  "provides": [ { "name": "label", "kind": "string",
                  "doc": "O texto que este module entrega as faces dele." } ] }
JSON
    printf 'import QtQuick\nItem { property var widgetConfig: ({}); readonly property string label: "x" }\n' \
        >"$p/modules/badge/Badge.qml"
    cat >"$p/modules/badge/faces/plain/meta.json" <<JSON
{ "face": "plain", "module": "$1.badge", "title": "Plain", "component": "Plain.qml" }
JSON
    printf 'import QtQuick\nItem { required property string label; property var options: ({}) }\n' \
        >"$p/modules/badge/faces/plain/Plain.qml"
}

mkdir -p "$bank/previews"
for id in shapes dials glyphs; do mk_bank_plugin "$id"; done

# Previews de verdade, para o cartão ter o que mostrar: três retângulos
# chapados, gerados aqui, porque a imagem em si não é o que se mede.
if command -v magick >/dev/null; then
    magick -size 144x96 xc:"#4a6f9a" "$bank/previews/shapes.png"
    magick -size 144x96 xc:"#9a4a6f" "$bank/previews/dials.png"
    magick -size 144x96 xc:"#4a9a6f" "$bank/previews/glyphs.png"
fi

cat >"$bank/index.json" <<'JSON'
{ "plugins": [
  { "id": "shapes", "title": "Shapes", "author": "ninguem",
    "summary": "Formas geometricas para a barra, com uma face por formato.",
    "created": "2026-11-01", "updated": "2026-12-01",
    "capabilities": ["abre processo", "le arquivos"], "preview": "previews/shapes.png" },
  { "id": "dials", "title": "Dials", "author": "outra pessoa",
    "summary": "Mostradores redondos para CPU, memoria e rede.",
    "created": "2026-10-15", "updated": "2026-10-15",
    "capabilities": [], "preview": "previews/dials.png" },
  { "id": "glyphs", "title": "Glyphs", "author": "mais alguem",
    "summary": "Um conjunto de icones alternativo, sem dependencia de fonte externa.",
    "created": "2026-09-02", "updated": "2026-11-20",
    "capabilities": ["acessa rede"], "preview": "previews/glyphs.png" },
  { "id": "PODRE", "title": "", "created": "ontem" }
] }
JSON

git -C "$bank" init -q -b main
git -C "$bank" -c user.email=t@t -c user.name=t add -A
git -C "$bank" -c user.email=t@t -c user.name=t commit -q -m "o banco"

cat >"$cfg/config.json" <<'JSON'
{ "cell": { "base": 8 }, "monitors": {}, "islands": [], "pages": {}, "plugins": {} }
JSON

export VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" VTNC_PLUGIN_DIR="$plugins" \
       VTNC_BANK_URL="file://$bank"

# O banco chega pela CLI, que é o único jeito que existe — e já prova, de
# passagem, que a shell desenha a partir do que a CLI deixou em disco.
"$root/cli/vtnc" bank refresh >/dev/null || { echo "FAIL: vtnc bank refresh falhou"; exit 1; }
"$root/cli/vtnc" bank dials install --yes >/dev/null || { echo "FAIL: a instalação falhou"; exit 1; }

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
log=$(VTNC_RENDER_OUT="$out" VTNC_RENDER_PAGE="Plugins" \
      timeout 40 env QT_QPA_PLATFORM=wayland qs -p "$harness" -n 2>&1)

if [[ ! -s "$out" ]]; then
    echo "FAIL: nada foi renderizado."
    echo "$log" | tail -20
    exit 1
fi

echo "OK: renderizado em $out — a página Plugins, com as duas metades:"
echo
echo "  INSTALLED  deve listar  vtnc  (marcado \"built in\", com os dois"
echo "             botões apagados — ele é a shell) e  dials  (que foi"
echo "             baixado do banco logo antes deste render)."
echo
echo "  BANK       três cartões com preview colorido: Shapes, Dials e"
echo "             Glyphs. O de Dials deve dizer \"installed\", apagado."
echo "             Shapes e Glyphs mostram \"declares: ...\" em âmbar, e o"
echo "             botão vem DEPOIS dele — a 4.5 manda mostrar o que o"
echo "             plugin declara antes de confirmar, e um botão acima da"
echo "             declaração é um botão que se clica sem ter lido. E uma"
echo "             linha cor de tijolo embaixo, pela entrada podre que o"
echo "             índice traz de propósito."
echo
echo "  O que olhar de verdade: se a lista CABE. Foi esse tipo de lista que"
echo "  vazou para fora do painel na 0.507 e na 0.508, e o cálculo de"
echo "  altura em Settings.qml é chute até alguém olhar."
