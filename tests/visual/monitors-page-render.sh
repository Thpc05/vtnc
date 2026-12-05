#!/usr/bin/env bash
# Camada 4 da 0.523: a página Monitors.
#
# O que se olha: se a linha de cada tela cabe, e se o estado "só chosen,
# e nada escolhido" — que deixa a tela VAZIA — aparece em voz alta. Essa
# é a configuração que faz o usuário achar que a shell quebrou, e a
# página tem de dizer que foi ele quem pediu.
#
# A tela desligada também: ela continua na lista, apagada, porque
# configurar a tela de casa estando no escritório é o caso normal.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
cfg=$(mktemp -d)
harness="$root/.monitors-page-render-test.qml"
own_nest=""

cleanup() {
    if [[ -n "$own_nest" ]]; then
        "$root/tools/headless/nested.sh" stop "$own_nest" || true
        rm -f "$own_nest"
    fi
    rm -f "$harness"
    rm -rf "$cfg"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

case "$cfg" in /tmp/*) ;; *) echo "RECUSANDO — pasta não descartável" >&2; exit 1 ;; esac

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

if [[ -z "${NESTED_PID:-}" ]]; then
    own_nest=$(mktemp)
    "$root/tools/headless/nested.sh" start "$own_nest" || { echo "FAIL: compositor aninhado"; exit 1; }
    # shellcheck disable=SC1090
    source "$own_nest"
fi

cat >"$cfg/config.json" <<'JSON'
{ "cell": { "base": 8 },
  "monitors": {
    "DESLIGADA-1": { "factor": 1.25, "policy": "only", "islands": ["barra"] }
  },
  "islands": [
    { "name": "barra", "anchor": { "top": true }, "offset": {"x":0,"y":0},
      "size": {"w":40,"h":4}, "gap": 0, "layer": "top", "page": "dash" },
    { "name": "dock", "anchor": { "bottom": true }, "offset": {"x":0,"y":0},
      "size": {"w":8,"h":3}, "gap": 0, "layer": "top", "page": "dash" }
  ],
  "pages": { "dash": { "grid": {"cols":10,"rows":4}, "widgets": [] } },
  "plugins": {} }
JSON

out="$here/monitors-page.png"
rm -f "$out"
VTNC_CONFIG_DIR="$cfg" VTNC_RENDER_OUT="$out" VTNC_RENDER_PAGE="Monitors" \
    timeout 40 env QT_QPA_PLATFORM=wayland qs -p "$harness" -n >/dev/null 2>&1
[[ -s "$out" ]] || { echo "FAIL: nada foi renderizado."; exit 1; }

echo "OK: renderizado em $out — a página Monitors."
echo
echo "  As telas do aninhado (três) devem aparecer marcadas \"connected\","
echo "  cada uma com o fator em 1.00 e \"= 8 px per cell (base 8)\" ao"
echo "  lado — o fator sozinho não quer dizer nada, é o pixel que ele"
echo "  produz que importa. A política deve estar em \"show all\", e a"
echo "  linha de baixo listando barra e dock."
echo
echo "  DESLIGADA-1 é a prova do caso normal: uma tela configurada e não"
echo "  plugada. Ela deve estar na lista, APAGADA, dizendo \"not connected"
echo "  right now\", com fator 1.25, política \"only chosen\" e só \"barra\""
echo "  acesa na lista de islands."
