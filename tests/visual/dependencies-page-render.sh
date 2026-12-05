#!/usr/bin/env bash
# Camada 4 da 0.531: a página Dependencies, fechada e com um item aberto.
#
# O que se olha aqui não é bonito, é legível: um "–" ao lado de um nome
# não pode parecer que a shell parou, porque ela não parou. A frase de
# topo tem de desfazer essa leitura antes de a lista começar.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
cfg=$(mktemp -d); state=$(mktemp -d); plug=$(mktemp -d)
harness="$root/.dependencies-page-render-test.qml"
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

echo '{"cell":{"base":8},"monitors":{},"islands":[],"pages":{},"plugins":{},
       "autohide":{"enabled":false,"mode":"always","distance":2},
       "hyprland":{"enabled":false,"keybinds":[]},
       "theme":{"mode":"dark","scheme":"scheme-tonal-spot","colors":{"light":{},"dark":{}}}}' \
    >"$cfg/config.json"

# Um plugin que pede algo que não existe, para a tela ter um item
# faltando de verdade — é o estado que precisa ser olhado.
mkdir -p "$plug/exemplo"
cat >"$plug/exemplo/plugin.json" <<'JSON'
{
  "id": "exemplo", "version": "1.0.0", "pluginApi": 1, "author": "teste",
  "description": "Pede algo que não existe.",
  "modules": [], "faces": [], "services": [],
  "dependencies": [
    { "need": "command", "name": "nao-existe-este-programa",
      "what": "A made-up program, so this page has something missing to show.",
      "breaks": "Nothing at all — it only exists to be absent.",
      "install": { "any": "there is nothing to install" } }
  ]
}
JSON

render() { # $1 = saída, $2 = item aberto (opcional)
    rm -f "$1"
    VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" VTNC_PLUGIN_DIR="$plug" \
        VTNC_RENDER_OUT="$1" VTNC_RENDER_PAGE="Dependencies" \
        VTNC_RENDER_EXPAND="${2:-}" \
        timeout 40 env QT_QPA_PLATFORM=wayland qs -p "$harness" -n >/dev/null 2>&1
    [[ -s "$1" ]] || { echo "FAIL: nada foi renderizado em $1"; exit 1; }
}

render "$here/dependencies-page.png"
render "$here/dependencies-page-open.png" hyprctl

echo "OK: dois renders da página Dependencies."
echo
echo "  dependencies-page.png — a lista fechada. No topo, o resumo e a"
echo "  frase dizendo que NADA disto bloqueia o vtnc. Quatro itens: os"
echo "  três que o vtnc usa, com ✓, e o inventado com –. Se o item que"
echo "  falta chamar mais atenção que a frase de topo, a página está"
echo "  ensinando a conclusão errada."
echo
echo "  dependencies-page-open.png — o hyprctl aberto. Deve mostrar o que"
echo "  ele é, o que se perde sem ele, o comando de instalação e quem"
echo "  pediu. Os itens abaixo devem ter descido, inteiros."
