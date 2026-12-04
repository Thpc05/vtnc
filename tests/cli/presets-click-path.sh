#!/usr/bin/env bash
# Camada 3 da 0.529, a parte que presets.sh não alcança: clicar na
# página de Presets chega ao disco pela CLI de verdade.
#
# Lá os comandos são digitados; aqui o caminho é botão → module →
# CliRunner → cli/vtnc → arquivo.
#
# Roda no aninhado porque `qs` precisa de compositor para montar a tela
# que vai ser clicada.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cfg=$(mktemp -d); state=$(mktemp -d); factory=$(mktemp -d); env_f=$(mktemp)
harness="$here/.presets-click-path-test.qml"
real_sig="${HYPRLAND_INSTANCE_SIGNATURE:-}"
fail=0

cleanup() {
    "$here/tools/headless/nested.sh" stop "$env_f"
    rm -f "$harness" "$env_f"
    rm -rf "$cfg" "$state" "$factory"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

case "$cfg:$state:$factory" in /tmp/*:/tmp/*:/tmp/*) ;; *) echo "RECUSANDO" >&2; exit 1 ;; esac

sed 's#\.\./\.\./modules/presets-editor#./modules/presets-editor#' \
    "$here/tests/cli/presets-click-path.qml" >"$harness"

cat >"$cfg/config.json" <<'EOF'
{
  "cell": { "base": 8 },
  "monitors": {},
  "islands": [ { "name": "barra", "anchor": { "top": true }, "offset": { "x": 0, "y": 0 },
                 "size": { "w": 10, "h": 2 }, "gap": 0, "layer": "top", "page": "x" } ],
  "pages": { "x": { "grid": { "cols": 1, "rows": 1 }, "widgets": [] } },
  "autohide": { "enabled": false, "mode": "always", "distance": 2 },
  "hyprland": { "enabled": false, "keybinds": [] },
  "plugins": {},
  "theme": { "mode": "dark", "scheme": "scheme-tonal-spot", "colors": { "light": {}, "dark": {} } }
}
EOF

check() {
    local desc="$1" got="$2" expected="$3"
    if [[ "$got" == "$expected" ]]; then echo "OK: $desc"
    else echo "FAIL: $desc — esperado [$expected], obtido [$got]"; fail=1; fi
}

"$here/tools/headless/nested.sh" start "$env_f" || exit 1
# shellcheck disable=SC1090
source "$env_f"
if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" || "$HYPRLAND_INSTANCE_SIGNATURE" == "$real_sig" ]]; then
    echo "presets-click-path.sh: RECUSANDO — instância aninhada não comprovada" >&2
    exit 1
fi

log=$(VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" VTNC_FACTORY_PRESET_DIR="$factory" \
    QT_QPA_PLATFORM=wayland timeout 40 qs -p "$harness" -n 2>&1 || true)

check "o campo de nome foi preenchido" \
    "$(echo "$log" | grep -c 'CLICKPATH: named it')" "1"
check "a ficha da parte Pages foi desmarcada" \
    "$(echo "$log" | grep -c 'CLICKPATH: unticking the Pages part')" "1"
check "e o save foi clicado" \
    "$(echo "$log" | grep -c 'CLICKPATH: clicking save')" "1"

check "o clique escreveu o arquivo, pela CLI real" \
    "$([[ -f "$cfg/presets/Clicado.json" ]] && echo "escreveu" || echo "não escreveu")" "escreveu"

# A caixa desmarcada tem de ter consequência: salvar sem `pages` é o que
# depois deixa o Revert daquela página indisponível (6.2).
check "e guardou as cinco partes marcadas, sem a que foi desmarcada" \
    "$(python3 -I -c 'import json,sys;print(",".join(json.load(open(sys.argv[1]))["slices"]))' "$cfg/presets/Clicado.json")" \
    "appearance,islands,monitors,keybinds,plugins"

# O `apply` só existe na tela depois de o preset aparecer na lista, então
# clicá-lo prova também que a tela vê o que a CLI escreveu.
check "o apply foi clicado, o que só é possível com a lista já recarregada" \
    "$(echo "$log" | grep -c 'CLICKPATH: clicking apply on the saved preset')" "1"

check "e aplicar registrou o preset no estado" \
    "$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["name"])' "$state/applied-preset.json" 2>/dev/null || echo "nada")" \
    "Clicado"

# O que o Revert vai mostrar depois disto, vindo do mesmo registro.
check "o Revert de Pages nasce indisponível, porque a caixa foi desmarcada" \
    "$(VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" VTNC_FACTORY_PRESET_DIR="$factory" \
        "$here/cli/vtnc" preset get | python3 -I -c 'import json,sys;print("indisponível" if json.load(sys.stdin)["revert"]["pages"] else "disponível")')" \
    "indisponível"

[[ $fail -ne 0 ]] && echo "--- log:" && echo "$log" | tail -20
exit $fail
