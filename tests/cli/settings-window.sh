#!/usr/bin/env bash
# Camada 3 da 0.525: a janela da Settings flutua, e o tamanho que ela pede
# passa a valer.
#
# A medida que importa é a do COMPOSITOR, não a do QML. A Settings é janela
# comum de Hyprland e não camada (1d.6), então até aqui o compositor a
# azulejava e o `width: 720` dela era simplesmente ignorado — medido em
# 1878x1038 numa tela de 1920x1080. Um teste que perguntasse o tamanho ao
# QML teria lido 720 e passado, com a janela ocupando a tela inteira.
#
# Roda com um config próprio do Hyprland (NESTED_HYPR_CONFIG), porque o
# config compartilhado do aninhado de propósito não puxa os arquivos que o
# vtnc gera — é a mesma necessidade que a 0.507 teve.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cfg=$(mktemp -d); xdg=$(mktemp -d); work=$(mktemp -d); env_f=$(mktemp)
real_sig="${HYPRLAND_INSTANCE_SIGNATURE:-}"
fail=0

cleanup() {
    [[ -n "${QS_PID:-}" ]] && kill "$QS_PID" 2>/dev/null
    "$here/tools/headless/nested.sh" stop "$env_f"
    rm -rf "$cfg" "$xdg" "$work" "$env_f"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

case "$cfg:$xdg:$work" in
    /tmp/*:/tmp/*:/tmp/*) ;;
    *) echo "settings-window.sh: RECUSANDO — pastas não descartáveis" >&2; exit 1 ;;
esac

check() {
    local desc="$1" got="$2" expected="$3"
    if [[ "$got" == "$expected" ]]; then echo "OK: $desc"
    else echo "FAIL: $desc — esperado [$expected], obtido [$got]"; fail=1; fi
}

echo '{"islands":[],"pages":{},"plugins":{},"hyprland":{"enabled":true,"keybinds":[]}}' \
    >"$cfg/config.json"

# As regras saem da CLI, no HOME descartável — nunca no do Theo. O
# `hyprctl reload` que o sync faz ainda não tem instância para atingir, e
# é isso que se quer: o arquivo é escrito antes de o aninhado existir.
mkdir -p "$xdg/hypr"
XDG_CONFIG_HOME="$xdg" HYPRLAND_INSTANCE_SIGNATURE="" \
    node -e 'import("'"$here"'/cli/lib/hyprland-write.js").then(m =>
        m.syncHyprlandFiles({ hyprland: { enabled: true, keybinds: [] } }))' >/dev/null 2>&1

check "a CLI escreveu o windows.lua ao lado dos keybinds" \
    "$([[ -f "$xdg/hypr/vtnc/windows.lua" ]] && echo "escreveu" || echo "faltou")" "escreveu"
check "e o init passou a puxá-lo sozinho, sem o usuário reeditar nada (7.6)" \
    "$(grep -c 'require("vtnc/windows")' "$xdg/hypr/vtnc/init.lua")" "1"
check "a regra casa classe E título, não só a classe" \
    "$(grep -c 'class = "org.quickshell", title = "vtnc Settings"' "$xdg/hypr/vtnc/windows.lua")" "1"

cat >"$work/hyprland.lua" <<EOF
hl.monitor({ output = "HEADLESS-1", mode = "1920x1080@60", position = "0x0", scale = 1 })
hl.config({ misc = { disable_hyprland_logo = true, force_default_wallpaper = 0 } })
package.path = "$xdg/hypr/?.lua;" .. package.path
require("vtnc/windows")
EOF

NESTED_HYPR_CONFIG="$work/hyprland.lua" "$here/tools/headless/nested.sh" start "$env_f" || exit 1
# shellcheck disable=SC1090
source "$env_f"
if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" || "$HYPRLAND_INSTANCE_SIGNATURE" == "$real_sig" ]]; then
    echo "settings-window.sh: RECUSANDO — instância aninhada não comprovada" >&2
    exit 1
fi

# XDG_CONFIG_HOME vai para a SHELL também, e não só para a CLI acima.
# Sem isto o HyprlandSync dela, que roda `vtnc hyprland generate` sozinho
# quando config.hyprland muda, escrevia no ~/.config/hypr REAL do Theo e
# recarregava a sessão dele. Aconteceu de verdade na 0.526, e o teste
# passou do mesmo jeito — o alvo da escrita não era medido.
XDG_CONFIG_HOME="$xdg" VTNC_CONFIG_DIR="$cfg" QT_QPA_PLATFORM=wayland \
    qs -p "$here" -n >"$work/qs.log" 2>&1 &
QS_PID=$!
for _ in $(seq 1 60); do
    hyprctl clients -j 2>/dev/null | grep -q 'vtnc Settings' && break
    sleep 0.3
done
sleep 1

win() {
    hyprctl clients -j | python3 -c "
import json,sys
w = [c for c in json.load(sys.stdin) if c.get('title') == 'vtnc Settings']
print($1 if w else 'nenhuma janela')" 2>/dev/null
}

check "a janela existe e o compositor a deixou FLUTUANDO" "$(win "w[0]['floating']")" "True"

# A tela do aninhado é 1920x1080; 70% de cada lado, com teto de 1280x900.
check "e ela ocupa cerca de metade da tela, não a tela inteira" \
    "$(win "'%dx%d' % tuple(w[0]['size'])")" "1280x756"

check "o tamanho pedido passou a valer: ela não é mais do tamanho do monitor" \
    "$(win "'cabe' if w[0]['size'][0] < 1800 else 'tela cheia (%d)' % w[0]['size'][0]")" "cabe"

# Flutuar NÃO posiciona. A primeira versão desta etapa conferiu só
# `floating` e `size`, e a janela nascia em 1275,-42 — fora da tela,
# cortada em cima e à direita. O Theo cutucou e a medida apareceu.
check "e ela nasce CENTRADA, e não fora da tela" \
    "$(win "'centrada' if abs(w[0]['at'][0] + w[0]['size'][0]//2 - 960) < 40 and abs(w[0]['at'][1] + w[0]['size'][1]//2 - 540) < 40 else 'em %d,%d' % tuple(w[0]['at'])")" \
    "centrada"
check "e inteira dentro da tela, sem canto cortado" \
    "$(win "'dentro' if w[0]['at'][0] >= 0 and w[0]['at'][1] >= 0 and w[0]['at'][0]+w[0]['size'][0] <= 1920 and w[0]['at'][1]+w[0]['size'][1] <= 1080 else 'vazando'")" \
    "dentro"

# E a prova de que a escrita ficou onde devia. Não é zelo: a primeira
# versão deste teste escreveu no ~/.config/hypr real e passou.
check "nada foi escrito fora do HOME descartável" \
    "$(find "$xdg/hypr/vtnc" -newermt '-5 minutes' -name '*.lua' | wc -l | xargs test 3 -le && echo "escreveu lá" || echo "não escreveu lá")" \
    "escreveu lá"

exit $fail
