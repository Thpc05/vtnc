#!/usr/bin/env bash
# Camada 4 da 0.529: a página de Presets e o Revert das outras.
#
# Três renders, e os três dizem coisas diferentes:
#   vazio      — instalação nova: sem preset nenhum, de fábrica ou do
#                usuário. É o estado do Theo hoje e o que ele vai ver
#                quando começar a criar os dele.
#   com-lista  — dois presets salvos, um deles aplicado.
#   revert     — a página Islands, com o Revert no topo, no caso em que
#                ele está DISPONÍVEL.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
cfg=$(mktemp -d); state=$(mktemp -d); factory=$(mktemp -d)
harness="$root/.presets-page-render-test.qml"
own_nest=""

cleanup() {
    if [[ -n "$own_nest" ]]; then
        "$root/tools/headless/nested.sh" stop "$own_nest" || true
        rm -f "$own_nest"
    fi
    rm -f "$harness"
    rm -rf "$cfg" "$state" "$factory"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

case "$cfg:$state:$factory" in /tmp/*:/tmp/*:/tmp/*) ;; *) echo "RECUSANDO" >&2; exit 1 ;; esac

# Reescreve TODO "../../x" para "./x", e nao as pastas uma a uma: o
# harness e compartilhado por nove scripts, e um import novo nele
# quebrava os nove de uma vez, em silencio — o import ficava fora da
# raiz da config, o Quickshell o blackholeava, e o singleton
# simplesmente nao existia.
sed 's#\.\./\.\./#./#g' \
    "$here/settings-render.qml" >"$harness"

if [[ -z "${NESTED_PID:-}" ]]; then
    own_nest=$(mktemp)
    "$root/tools/headless/nested.sh" start "$own_nest" || { echo "FAIL: compositor aninhado"; exit 1; }
    # shellcheck disable=SC1090
    source "$own_nest"
fi

cat >"$cfg/config.json" <<'JSON'
{ "cell": { "base": 8 }, "monitors": {},
  "islands": [ { "name": "barra", "anchor": {"top":true}, "offset": {"x":0,"y":0},
                 "size": {"w":40,"h":4}, "gap": 0, "layer": "top", "page": "bar" } ],
  "pages": { "bar": { "grid": {"cols":10,"rows":4}, "widgets": [] } },
  "autohide": { "enabled": false, "mode": "always", "distance": 2 },
  "hyprland": { "enabled": false, "keybinds": [] },
  "plugins": {},
  "theme": { "mode": "dark", "scheme": "scheme-tonal-spot", "colors": { "light": {}, "dark": {} } } }
JSON

render() { # $1 = saída, $2 = página
    rm -f "$1"
    VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" VTNC_FACTORY_PRESET_DIR="$factory" \
        VTNC_RENDER_OUT="$1" VTNC_RENDER_PAGE="$2" \
        timeout 40 env QT_QPA_PLATFORM=wayland qs -p "$harness" -n >/dev/null 2>&1
    [[ -s "$1" ]] || { echo "FAIL: nada foi renderizado em $1"; exit 1; }
}

render "$here/presets-page-empty.png" Presets

VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" VTNC_FACTORY_PRESET_DIR="$factory" \
    "$root/cli/vtnc" preset "Everything" save >/dev/null
VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" VTNC_FACTORY_PRESET_DIR="$factory" \
    "$root/cli/vtnc" preset "Just the islands" save '["islands"]' >/dev/null
VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" VTNC_FACTORY_PRESET_DIR="$factory" \
    "$root/cli/vtnc" preset "Just the islands" apply >/dev/null

render "$here/presets-page-list.png" Presets
render "$here/presets-page-revert.png" Islands

echo "OK: três renders dos presets."
echo
echo "  presets-page-empty.png — instalação nova. Deve mostrar o campo de"
echo "  nome, as seis fichas de parte TODAS ACESAS, o botão save apagado"
echo "  (ainda não há nome), e a frase dizendo que nenhum preset foi"
echo "  aplicado e que a pasta de fábrica está vazia."
echo
echo "  presets-page-list.png — dois presets. O \"Just the islands\" está"
echo "  aplicado, e a linha de cima deve dizer isso. Cada um mostra o que"
echo "  contém e tem apply e delete."
echo
echo "  presets-page-revert.png — a página Islands com o Revert NO TOPO,"
echo "  disponível, dizendo para qual preset volta. O painel da island"
echo "  deve ter descido e continuar inteiro: se ele encostou no Revert ou"
echo "  saiu cortado embaixo, as 4 linhas reservadas não bastam."
