#!/usr/bin/env bash
# Camada 3 da 0.523, a parte que monitors.sh não alcança: clicar na
# página Monitors chega ao config.json pela CLI de verdade.
#
# Roda no aninhado, e não offscreen, porque a página se monta a partir de
# Quickshell.screens: sem compositor não há tela nenhuma para desenhar, e
# o teste não teria o que clicar.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cfg=$(mktemp -d); env_f=$(mktemp)
harness="$here/.monitors-click-path-test.qml"
real_sig="${HYPRLAND_INSTANCE_SIGNATURE:-}"
fail=0

cleanup() {
    "$here/tools/headless/nested.sh" stop "$env_f"
    rm -f "$harness" "$env_f"
    rm -rf "$cfg"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

case "$cfg" in /tmp/*) ;; *) echo "RECUSANDO — pasta não descartável" >&2; exit 1 ;; esac

sed 's#\.\./\.\./modules/monitors-editor#./modules/monitors-editor#' \
    "$here/tests/cli/monitors-click-path.qml" >"$harness"

cat >"$cfg/config.json" <<'EOF'
{
  "cell": { "base": 8 },
  "monitors": {},
  "islands": [
    { "name": "barra", "anchor": { "top": true }, "offset": { "x": 0, "y": 0 },
      "size": { "w": 10, "h": 2 }, "layer": "top", "page": "x" },
    { "name": "dock", "anchor": { "bottom": true }, "offset": { "x": 0, "y": 0 },
      "size": { "w": 10, "h": 2 }, "layer": "top", "page": "x" }
  ],
  "pages": { "x": { "grid": { "cols": 1, "rows": 1 }, "widgets": [] } },
  "plugins": {}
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
    echo "monitors-click-path.sh: RECUSANDO — instância aninhada não comprovada" >&2
    exit 1
fi

log=$(VTNC_CONFIG_DIR="$cfg" QT_QPA_PLATFORM=wayland \
    timeout 30 qs -p "$harness" -n 2>&1 || true)

written=$(python3 -c "
import json
m = json.load(open('$cfg/config.json'))['monitors']
first = sorted(m)[0] if m else None
print(json.dumps(m[first], sort_keys=True) if first else 'nada')")

check "o botão only chosen foi clicado" \
    "$(echo "$log" | grep -c 'CLICKPATH: clicking only chosen')" "1"
check "a lista de islands apareceu só depois dele, e dock foi clicada" \
    "$(echo "$log" | grep -c 'CLICKPATH: clicking the dock island')" "1"
check "e o passo do fator também" \
    "$(echo "$log" | grep -c 'CLICKPATH: nudging the cell factor')" "1"
check "os três cliques chegaram ao config.json pela CLI real" \
    "$written" '{"factor": 1.05, "islands": ["dock"], "policy": "only"}'

[[ $fail -ne 0 ]] && echo "--- log:" && echo "$log" | tail -20
exit $fail
