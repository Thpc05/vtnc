#!/usr/bin/env bash
# Camada 4 da 0.521: a página Islands, nos dois estados que importam.
#
# O estado VAZIO é o ponto da etapa. Antes dela, "islands": [] deixava
# aqui só o botão global de autohide, e a página parecia quebrada — a
# config do Theo estava exatamente assim. Agora tem de dizer o que fazer.
#
# Dois renders: sem island nenhuma, e com duas, uma vestida e uma sem page.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
cfg=$(mktemp -d)
harness="$root/.islands-page-render-test.qml"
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

# O core entra na reescrita junto com o settings (0.527). Sem isso, o
# `import "../../core"` do harness aponta para FORA do repositorio a
# partir da raiz, o import falha calado, e o EditorState que a linha de
# renomear usa simplesmente nao existe — os dois renders saiam iguais.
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

render() { # $1 = saída, $2 = island com a linha de renomear aberta (opcional)
    rm -f "$1"
    VTNC_CONFIG_DIR="$cfg" VTNC_RENDER_OUT="$1" VTNC_RENDER_PAGE="Islands" \
        VTNC_RENDER_RENAMING="${2:-}" \
        timeout 40 env QT_QPA_PLATFORM=wayland qs -p "$harness" -n >/dev/null 2>&1
    [[ -s "$1" ]] || { echo "FAIL: nada foi renderizado em $1"; exit 1; }
}

cat >"$cfg/config.json" <<'JSON'
{ "cell": { "base": 8 }, "monitors": {}, "islands": [], "pages": {}, "plugins": {} }
JSON
render "$here/islands-page-empty.png"

cat >"$cfg/config.json" <<'JSON'
{ "cell": { "base": 8 }, "monitors": {},
  "islands": [
    { "name": "barra", "anchor": { "top": true, "left": true, "right": true },
      "offset": {"x":0,"y":0}, "size": {"w":40,"h":4}, "gap": 0, "layer": "top", "page": "bar" },
    { "name": "island1", "anchor": { "top": true }, "offset": {"x":0,"y":0},
      "size": {"w":8,"h":3}, "gap": 0, "layer": "top", "page": "" },
    { "name": "guardada", "anchor": { "bottom": true }, "offset": {"x":0,"y":0},
      "size": {"w":8,"h":3}, "gap": 0, "layer": "top", "page": "bar", "enabled": false }
  ],
  "pages": { "bar": { "grid": {"cols":10,"rows":4}, "widgets": [] } },
  "plugins": {},
  "hyprland": { "enabled": false, "keybinds": [
      { "key": "SUPER + B", "commands": ["vtnc island barra call bar"], "enabled": true } ] } }
JSON
render "$here/islands-page-two.png"

# 0.527: o mesmo config, com a linha de renomear da "barra" aberta. Os
# dois PNGs lado a lado são a medida: o painel fechado encolheu, e o
# aberto não cortou nada.
render "$here/islands-page-renaming.png" barra

echo "OK: três renders da página Islands."
echo
echo "  islands-page-empty.png — o estado que a 0.521 veio resolver. Deve"
echo "  mostrar o botão azul \"new island\" e, ao lado, a frase explicando"
echo "  que ainda não há nenhuma e que a nova aparece como uma bolinha no"
echo "  topo da tela. Se esta tela estiver vazia ou só com o autohide, a"
echo "  etapa não fez o que prometeu."
echo
echo "  islands-page-two.png — com três islands e os botões da 0.522."
echo "  Cada painel deve ter, ao lado do nome: on/off, duplicate, rename"
echo "  e remove. A \"guardada\" está desativada, e o painel dela inteiro"
echo "  deve estar APAGADO — dá para ver de relance qual está fora da"
echo "  tela, sem ler rótulo nenhum; ela continua editável, porque"
echo "  desativar guarda tudo (14.4). A island1 está sem page de"
echo "  propósito: é como uma recém-criada se parece, e o chip \"none\""
echo "  da linha page deve estar aceso nela."
echo
echo "  islands-page-renaming.png — o MESMO config, com a linha de"
echo "  renomear da \"barra\" aberta. É o par que a 0.527 precisa:"
echo "  comparado com o anterior, os painéis fechados devem ter encolhido"
echo "  (eram 16 linhas cada, agora 12), e o painel da \"barra\" deve"
echo "  mostrar INTEIRO o campo, o botão apply, o aviso dos keybinds e,"
echo "  abaixo deles, as linhas \"page\" e \"autohide\" — se qualquer uma"
echo "  dessas estiver cortada, as 12 linhas não bastam e o número está"
echo "  errado. É exatamente esse corte que fez a 0.522 reservar 16."
