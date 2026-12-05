#!/usr/bin/env bash
# Camada 4 da 0.526: a prova de que a shell PUXA do tema.
#
# Três renders da mesma tela: a paleta de reserva (nenhum matugen),
# depois o mesmo com um tema gerado de uma imagem, depois no modo claro.
# Se os três saírem iguais, a troca dos 111 hexadecimais não ligou coisa
# nenhuma — e um teste que só contasse hexadecimais no texto teria
# passado mesmo assim.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
cfg=$(mktemp -d); state=$(mktemp -d); work=$(mktemp -d)
harness="$root/.themed-render-test.qml"
own_nest=""

cleanup() {
    if [[ -n "$own_nest" ]]; then
        "$root/tools/headless/nested.sh" stop "$own_nest" || true
        rm -f "$own_nest"
    fi
    rm -f "$harness"; rm -rf "$cfg" "$state" "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

case "$cfg:$state:$work" in /tmp/*:/tmp/*:/tmp/*) ;;
    *) echo "RECUSANDO — pastas não descartáveis" >&2; exit 1 ;; esac

command -v matugen >/dev/null || { echo "themed-render.sh: PULANDO — sem matugen"; exit 0; }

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
{ "cell": { "base": 8 }, "monitors": {},
  "islands": [
    { "name": "barra", "anchor": { "top": true }, "offset": {"x":0,"y":0},
      "size": {"w":40,"h":4}, "gap": 0, "layer": "top", "page": "bar" }
  ],
  "pages": { "bar": { "grid": {"cols":10,"rows":4}, "widgets": [] } },
  "plugins": {} }
JSON

render() {
    rm -f "$1"
    VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" VTNC_RENDER_OUT="$1" VTNC_RENDER_PAGE="Islands" \
        timeout 40 env QT_QPA_PLATFORM=wayland qs -p "$harness" -n >/dev/null 2>&1
    [[ -s "$1" ]] || { echo "FAIL: nada foi renderizado em $1"; exit 1; }
}

render "$here/themed-fallback.png"

magick -size 400x300 'gradient:#1f7a3d-#7a1f5c' "$work/wall.png" 2>/dev/null \
    || { echo "themed-render.sh: PULANDO — sem imagemagick"; exit 0; }
VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" "$root/cli/vtnc" theme generate "$work/wall.png" >/dev/null
render "$here/themed-dark.png"

VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" "$root/cli/vtnc" theme set mode light >/dev/null
render "$here/themed-light.png"

same() { [[ "$(magick "$1" -format '%#' info:)" == "$(magick "$2" -format '%#' info:)" ]]; }
fail=0
if same "$here/themed-fallback.png" "$here/themed-dark.png"; then
    echo "FAIL: gerar um tema não mudou NADA na tela — a shell não está puxando dos tokens."
    fail=1
else
    echo "OK: o tema gerado mudou a tela — a shell puxa dos tokens."
fi
if same "$here/themed-dark.png" "$here/themed-light.png"; then
    echo "FAIL: o modo claro saiu idêntico ao escuro."
    fail=1
else
    echo "OK: o modo claro é outro desenho, do mesmo tema."
fi

echo
echo "  Olhe os três, lado a lado:"
echo "    themed-fallback.png — a reserva, o cinza-azulado de instalação nova."
echo "    themed-dark.png     — verde/roxo da imagem, ESCURO. Todo painel,"
echo "                          ficha e texto deve ter mudado junto; um que"
echo "                          continue cinza é um hexadecimal que escapou."
echo "    themed-light.png    — o mesmo tema CLARO. Aqui o que se procura é"
echo "                          texto escuro sobre fundo claro: um rótulo que"
echo "                          continue branco sumiu, e é contraste, não gosto."
exit $fail
