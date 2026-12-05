#!/usr/bin/env bash
# Camada 4 da 0.532: Services e About.
#
# O que se olha na Services: um service DESLIGADO é o estado normal, e a
# tela tem de dizer isso antes da lista — uma coluna de "off" sem
# explicação parece avaria, e não é. Na About: os caminhos têm de estar
# legíveis e inteiros, porque são a razão de a página existir.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
cfg=$(mktemp -d); state=$(mktemp -d); plug=$(mktemp -d)
harness="$root/.services-about-render-test.qml"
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

render() { # $1 = saída, $2 = página, $3 = service a encenar como ligado
    rm -f "$1"
    VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" VTNC_PLUGIN_DIR="$plug" \
        VTNC_RENDER_OUT="$1" VTNC_RENDER_PAGE="$2" VTNC_RENDER_HOLD="${3:-}" \
        timeout 40 env QT_QPA_PLATFORM=wayland qs -p "$harness" -n >/dev/null 2>&1
    [[ -s "$1" ]] || { echo "FAIL: nada foi renderizado em $1"; exit 1; }
}

render "$here/services-page.png" Services
render "$here/services-page-held.png" Services vtnc.clock
render "$here/about-page.png" About

echo "OK: os três renders."
echo
echo "  services-page.png — a contagem no topo, o botão de atualizar e a"
echo "  frase dizendo que \"off\" é normal e que isto é um retrato. Cada"
echo "  service com um ponto (verde quando ligado) e a linha de quem o"
echo "  segura. Se a lista de \"off\" parecer uma lista de erros, a frase"
echo "  de topo não está fazendo o trabalho dela."
echo
echo "  services-page-held.png — o mesmo com um dono ENCENADO (aqui só a"
echo "  Settings é montada, então não há island para segurar nada). O"
echo "  ponto fica verde e a linha passa a nomear quem segura, que é a"
echo "  metade da tela que o render anterior não mostra."
echo
echo "  about-page.png — versão, nível de API e os três caminhos, em"
echo "  monoespaçada e inteiros, sem corte. O caminho cortado é o modo de"
echo "  falhar desta página: um caminho pela metade não leva a lugar nenhum."
