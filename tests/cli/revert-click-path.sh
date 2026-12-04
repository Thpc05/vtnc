#!/usr/bin/env bash
# Camada 3 da 0.529: clicar o Revert desfaz de verdade — e, na página que
# o preset não continha, clicar não faz nada.
#
# O segundo caso é o que importa provar: um botão que parece desligado
# mas age seria pior do que um botão sem aviso.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cfg=$(mktemp -d); state=$(mktemp -d); factory=$(mktemp -d); env_f=$(mktemp)
harness="$here/.revert-click-path-test.qml"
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

sed 's#\.\./\.\./modules/page-revert#./modules/page-revert#' \
    "$here/tests/cli/revert-click-path.qml" >"$harness"

export VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" VTNC_FACTORY_PRESET_DIR="$factory"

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

# Um preset COM islands e SEM pages, aplicado. É o par que faz um Revert
# valer e o outro não.
"$here/cli/vtnc" preset "Base" save '["islands"]' >/dev/null
"$here/cli/vtnc" preset "Base" apply >/dev/null

# Agora o usuário estraga as duas coisas.
"$here/cli/vtnc" island barra delete >/dev/null
"$here/cli/vtnc" page x delete >/dev/null
check "as islands e as pages foram apagadas antes do teste" \
    "$(python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));print(len(d["islands"]),len(d["pages"]))' "$cfg/config.json")" \
    "0 0"

"$here/tools/headless/nested.sh" start "$env_f" || exit 1
# shellcheck disable=SC1090
source "$env_f"
if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" || "$HYPRLAND_INSTANCE_SIGNATURE" == "$real_sig" ]]; then
    echo "revert-click-path.sh: RECUSANDO — instância aninhada não comprovada" >&2
    exit 1
fi

log=$(QT_QPA_PLATFORM=wayland timeout 40 qs -p "$harness" -n 2>&1 || true)
clean=$(echo "$log" | sed 's/\x1b\[[0-9;]*m//g')

check "o Revert de Islands se diz disponível, antes de qualquer clique" \
    "$(echo "$clean" | grep -c 'CLICKPATH: islands problem=""')" "1"
check "e o de Pages se diz indisponível, nomeando o preset" \
    "$(echo "$clean" | grep -c 'CLICKPATH: pages problem=.*Base.*did not include this part')" "1"

check "clicar o desligado não escreveu nada: as pages continuam apagadas" \
    "$(python3 -I -c 'import json,sys;print(len(json.load(open(sys.argv[1]))["pages"]))' "$cfg/config.json")" "0"

check "clicar o disponível trouxe a island de volta, pela CLI real" \
    "$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["islands"][0]["name"])' "$cfg/config.json" 2>/dev/null || echo "nenhuma")" \
    "barra"

[[ $fail -ne 0 ]] && echo "--- log:" && echo "$clean" | tail -20
exit $fail
