#!/usr/bin/env bash
# Camada 3 da 0.517: o banco de extensões.
#
# O banco de verdade é um repositório git no GitHub. Este teste monta um
# banco git LOCAL e aponta a CLI para ele — mesmo código, mesmo `git
# clone --sparse`, zero internet. Um teste que dependesse da rede falharia
# por motivos que não são o vtnc, e deixaria de ser um teste.
#
# O que só aqui se prova:
#
#   1. `refresh` traz o índice e os previews, e NÃO traz as pastas dos
#      plugins — é o checkout esparso fazendo o seu trabalho. Sem isso, a
#      página Plugins custaria a coleção inteira para desenhar uma lista;
#   2. `install` sem `--yes` NÃO instala: imprime o que o plugin declara
#      (4.5) e para;
#   3. com `--yes`, a pasta aparece na pasta de plugins e a shell passa a
#      enxergar o plugin pela varredura de sempre — o banco não é um
#      caminho paralelo de carga;
#   4. um índice com entrada podre descarta a entrada, não o banco.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cfg=$(mktemp -d); state=$(mktemp -d); plugins=$(mktemp -d); bank=$(mktemp -d)
fail=0

cleanup() { rm -rf "$cfg" "$state" "$plugins" "$bank"; }
trap cleanup EXIT
trap 'exit 130' INT TERM

check() {
    local desc="$1" got="$2" expected="$3"
    if [[ "$got" == "$expected" ]]; then echo "OK: $desc"
    else echo "FAIL: $desc — esperado [$expected], obtido [$got]"; fail=1; fi
}

case "$cfg:$state:$plugins:$bank" in
    /tmp/*:/tmp/*:/tmp/*:/tmp/*) ;;
    *) echo "bank.sh: RECUSANDO — pastas não descartáveis" >&2; exit 1 ;;
esac

# ------------------------------------------------ o banco git descartável
mk_bank_plugin() { # $1 = id
    local p="$bank/plugins/$1"
    mkdir -p "$p/modules/badge/faces/plain"
    cat >"$p/plugin.json" <<JSON
{ "id": "$1", "version": "1.0.0", "pluginApi": 1, "author": "ninguem",
  "modules": ["modules/badge"], "faces": ["modules/badge/faces/plain"] }
JSON
    cat >"$p/modules/badge/meta.json" <<'JSON'
{ "module": "badge", "title": "Badge", "component": "Badge.qml",
  "defaultFace": "plain", "placeable": true, "defaultCell": { "w": 4, "h": 2 },
  "provides": [ { "name": "label", "kind": "string",
                  "doc": "O texto que este module entrega as faces dele." } ] }
JSON
    printf 'import QtQuick\nItem { property var widgetConfig: ({}); readonly property string label: "x" }\n' \
        >"$p/modules/badge/Badge.qml"
    cat >"$p/modules/badge/faces/plain/meta.json" <<JSON
{ "face": "plain", "module": "$1.badge", "title": "Plain", "component": "Plain.qml" }
JSON
    printf 'import QtQuick\nItem { required property string label; property var options: ({}) }\n' \
        >"$p/modules/badge/faces/plain/Plain.qml"
}

mkdir -p "$bank/previews"
mk_bank_plugin shapes
mk_bank_plugin dials
printf 'nao e uma imagem de verdade, e nao precisa ser\n' >"$bank/previews/shapes.png"
printf 'idem\n' >"$bank/previews/dials.png"

# Uma entrada boa, outra boa, e uma podre de propósito.
cat >"$bank/index.json" <<'JSON'
{ "plugins": [
  { "id": "shapes", "title": "Shapes", "author": "ninguem",
    "summary": "Formas para a barra.", "created": "2026-11-01", "updated": "2026-12-01",
    "capabilities": ["abre processo"], "preview": "previews/shapes.png" },
  { "id": "dials", "title": "Dials", "author": "outra pessoa",
    "summary": "Mostradores redondos.", "created": "2026-10-15", "updated": "2026-10-15",
    "capabilities": [], "preview": "previews/dials.png" },
  { "id": "PODRE", "title": "", "created": "ontem" }
] }
JSON

git -C "$bank" init -q -b main
git -C "$bank" -c user.email=t@t -c user.name=t add -A
git -C "$bank" -c user.email=t@t -c user.name=t commit -q -m "o banco"

export VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" VTNC_PLUGIN_DIR="$plugins" \
       VTNC_BANK_URL="file://$bank"
v() { "$here/cli/vtnc" "$@"; }
j() { python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }

# -------------------------------------- antes de baixar, o banco não existe
check "sem baixar, list diz o que fazer em vez de dar erro mudo" \
    "$(v bank list 2>&1 >/dev/null | grep -c 'vtnc bank refresh')" "1"
check "e install também não inventa nada" \
    "$(v bank shapes install 2>&1 >/dev/null | grep -c 'no such plugin in the bank')" "1"

# -------------------------------------------------------- refresh
check "refresh traz o índice e conta os plugins bons" \
    "$(v bank refresh | j "d['plugins']")" "2"
check "e diz o que descartou, em vez de esconder" \
    "$(v bank refresh | j "len(d['problems'])")" "1"
check "uma entrada podre não derruba as outras" \
    "$(v bank list | j "' '.join(e['id'] for e in d)")" "shapes dials"
check "o índice traz o que a página precisa para desenhar sem baixar nada" \
    "$(v bank shapes get | j "d['title'] + '|' + d['author'] + '|' + d['updated'] + '|' + str(d['capabilities'])")" \
    "Shapes|ninguem|2026-12-01|['abre processo']"

# -------------------------- o checkout esparso: previews sim, plugins não
repo="$state/bank/repo"
check "o preview veio" "$([[ -f "$repo/previews/shapes.png" ]] && echo veio || echo falta)" "veio"
check "mas a pasta do plugin NÃO veio: a lista não custa a coleção inteira" \
    "$([[ -d "$repo/plugins/shapes" ]] && echo veio || echo "nao veio")" "nao veio"

# ------------------------------- install sem --yes mostra e não instala (4.5)
check "install sem --yes diz o que o plugin declara" \
    "$(v bank shapes install | j "str(d['declares'])")" "['abre processo']"
check "e diz como confirmar" \
    "$(v bank shapes install | j "d['confirm']")" "vtnc bank shapes install --yes"
check "e NÃO instalou nada" \
    "$([[ -d "$plugins/shapes" ]] && echo instalou || echo "nao instalou")" "nao instalou"

# ------------------------------------------------ install com --yes
check "com --yes, a pasta chega na pasta de plugins" \
    "$(v bank shapes install --yes | j "d['installed']")" "shapes"
check "e é cópia, não link: o usuário pode mexer no que baixou" \
    "$([[ -d "$plugins/shapes" && ! -L "$plugins/shapes" ]] && echo copia || echo link)" "copia"
check "o .git do banco não foi junto" \
    "$([[ -e "$plugins/shapes/.git" ]] && echo foi || echo "nao foi")" "nao foi"

# ------------- o banco não é caminho paralelo: a varredura de sempre o acha
scan=$(node --input-type=module -e "
import { loadCatalog } from '$here/cli/lib/plugins.js';
const c = loadCatalog();
console.log(c.modules.map(m => m.id).filter(id => !id.startsWith('vtnc.')).join(','));")
check "a shell enxerga o plugin baixado pela varredura normal" "$scan" "shapes.badge"

check "o que não foi instalado continua fora" \
    "$([[ -d "$plugins/dials" ]] && echo veio || echo fora)" "fora"

# -------------------------------- atualizar o banco não desinstala nada
printf 'mudou\n' >"$bank/previews/shapes.png"
git -C "$bank" -c user.email=t@t -c user.name=t commit -q -am "mexi no preview"
v bank refresh >/dev/null
# Atualizar o banco DEPOIS de um commit novo: é aqui que o `git pull
# --ff-only` recusava num clone raso, e a CLI despejava a pilha do node.
check "atualizar o banco com commit novo funciona, e diz o que achou" \
    "$(v bank refresh | j "d['plugins']")" "2"
check "refresh depois de instalar mantém o plugin instalado" \
    "$([[ -d "$plugins/shapes" ]] && echo esta || echo sumiu)" "esta"
check "e o checkout esparso passou a trazer a pasta dele também" \
    "$([[ -d "$repo/plugins/shapes" ]] && echo traz || echo "nao traz")" "traz"

# ----------------------------------------------- as recusas de verbo
check "um verbo que o banco não tem é recusado com a lista do que ele tem" \
    "$(v bank shapes call 2>&1 >/dev/null | grep -c 'list, get, install and refresh')" "1"
check "refresh fora do banco é recusado" \
    "$(v island refresh 2>&1 >/dev/null | grep -c 'only for the bank')" "1"
check "nenhum plugin pode se chamar bank" \
    "$(node --input-type=module -e "
import { RESERVED_NAMESPACES } from '$here/core/plugin-catalog.mjs';
console.log(RESERVED_NAMESPACES.includes('bank') ? 'reservado' : 'livre');")" "reservado"

exit $fail
