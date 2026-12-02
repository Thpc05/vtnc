#!/usr/bin/env bash
# Camada 3 da 0.524, o outro lado: a CLI escreve o tema, a SHELL o lê.
#
# `theme.sh` prova a CLI de ponta a ponta, mas sem isto o passo provaria
# só metade: o matugen.json podia estar perfeito e o singleton Theme
# nunca abri-lo. Offscreen, porque nada aqui precisa de tela.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cfg=$(mktemp -d); state=$(mktemp -d); work=$(mktemp -d)
harness="$here/.theme-singleton-test.qml"
fail=0

cleanup() { rm -f "$harness"; rm -rf "$cfg" "$state" "$work"; }
trap cleanup EXIT
trap 'exit 130' INT TERM

case "$cfg:$state:$work" in
    /tmp/*:/tmp/*:/tmp/*) ;;
    *) echo "theme-singleton.sh: RECUSANDO — pastas não descartáveis" >&2; exit 1 ;;
esac

command -v matugen >/dev/null || { echo "theme-singleton.sh: PULANDO — sem matugen"; exit 0; }

export VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state"
v() { "$here/cli/vtnc" "$@"; }

check() {
    local desc="$1" got="$2" expected="$3"
    if [[ "$got" == "$expected" ]]; then echo "OK: $desc"
    else echo "FAIL: $desc — esperado [$expected], obtido [$got]"; fail=1; fi
}

# O harness precisa morar na raiz do repositório para o `import "../../core"`
# resolver como ele resolve de dentro de tests/cli/.
sed 's#\.\./\.\./core#./core#' "$here/tests/cli/theme-singleton.qml" >"$harness"

echo '{"islands":[],"pages":{},"plugins":{}}' >"$cfg/config.json"

img="$work/wall.png"
magick -size 400x300 'gradient:#2a6fb0-#c04a2a' "$img" 2>/dev/null \
    || { echo "theme-singleton.sh: PULANDO — sem imagemagick"; exit 0; }

read_theme() {
    QT_QPA_PLATFORM=offscreen timeout 30 qs -p "$harness" -n 2>&1 \
        | sed -n "s/.*THEME: $1=//p" | tail -1 | tr -d '\r'
}

# ------------------------------- antes de gerar: o estado de instalação nova
check "sem matugen.json, o singleton diz que não foi gerado" "$(read_theme generated)" "false"
check "e mesmo assim entrega os 42 tokens" "$(read_theme count)" "42"
check "com a cor de reserva, e não vazio" "$(read_theme primary)" "#99ccfa"

# ------------------------------------------- a CLI escreve, a shell lê
v theme generate "$img" >/dev/null
check "depois do generate, a shell enxerga o arquivo que a CLI deixou" \
    "$(read_theme generated)" "true"
generated_primary=$(read_theme primary)
check "e o primary já não é mais a reserva" \
    "$([[ "$generated_primary" != "#99ccfa" ]] && echo "mudou" || echo "igual")" "mudou"

# ---------------------------------------------- o spec chega pela config
v theme primary set dark "#ff0000" >/dev/null
check "um spec escrito pela CLI aparece na shell" "$(read_theme primary)" "#ff0000"
check "e não contamina o outro modo, que a shell também expõe" \
    "$([[ "$(read_theme other-primary)" != "#ff0000" ]] && echo "limpo" || echo "vazou")" "limpo"

v theme set mode light >/dev/null
check "trocar o modo troca o que a shell lê" "$(read_theme mode)" "light"

# ------------------------------------------------------ o follows
v theme background set light oled >/dev/null
check "a moldura segue o fundo dentro da shell, não só na CLI" \
    "$(read_theme frame)" "#ffffff"

# ---------------------------------------------- um arquivo quebrado
echo 'isto nao e json' >"$state/matugen.json"
check "um matugen.json quebrado não deixa a shell sem cor" \
    "$(read_theme generated)" "false"
check "e os tokens voltam inteiros para a reserva" \
    "$(read_theme count)" "42"

# ---------------------------------------------- um token inventado
check "um token que não existe vira a cor-aviso, e não undefined" \
    "$(read_theme unknown)" "#ff00ff"

exit $fail
