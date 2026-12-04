#!/usr/bin/env bash
# Camada 3 da 0.529: os presets pela CLI, offscreen.
#
# Sem shell viva, de propósito, e isso é a afirmação do passo: um preset
# é um arquivo e a CLI sabe tudo o que precisa com a shell fechada. Se
# `vtnc preset apply` exigisse a shell no ar, ele não serviria no
# arranque — que é exatamente onde a 14.2 vai precisar dele.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cfg=$(mktemp -d); state=$(mktemp -d); factory=$(mktemp -d); xdg=$(mktemp -d)
fail=0

cleanup() { rm -rf "$cfg" "$state" "$factory" "$xdg"; }
trap cleanup EXIT
trap 'exit 130' INT TERM

case "$cfg:$state:$factory:$xdg" in
    /tmp/*:/tmp/*:/tmp/*:/tmp/*) ;;
    *) echo "presets.sh: RECUSANDO — pastas não descartáveis" >&2; exit 1 ;;
esac

export VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state"
export VTNC_FACTORY_PRESET_DIR="$factory" XDG_CONFIG_HOME="$xdg"

check() {
    local desc="$1" got="$2" expected="$3"
    if [[ "$got" == "$expected" ]]; then echo "OK: $desc"
    else echo "FAIL: $desc — esperado [$expected], obtido [$got]"; fail=1; fi
}

vtnc() { "$here/cli/vtnc" "$@" 2>&1; }
cfgjson() { python3 -I -c "import json,sys;print($1)" <"$cfg/config.json"; }
j() { python3 -I -c "import json,sys;d=json.load(sys.stdin);print($1)"; }

cat >"$cfg/config.json" <<'JSON'
{ "cell": { "base": 8 }, "monitors": {},
  "islands": [ { "name": "barra", "anchor": {"top":true}, "offset": {"x":0,"y":0},
                 "size": {"w":40,"h":4}, "gap": 0, "layer": "top", "page": "bar" } ],
  "pages": { "bar": { "grid": {"cols":10,"rows":4}, "widgets": [] } },
  "autohide": { "enabled": false, "mode": "always", "distance": 2 },
  "hyprland": { "enabled": false, "keybinds": [] },
  "plugins": {},
  "theme": { "mode": "dark", "scheme": "scheme-tonal-spot", "colors": { "light": {}, "dark": {} } } }
JSON

# --------------------------------------------- o estado de instalação nova
check "a pasta de presets de fábrica nasce vazia, e listar funciona assim" \
    "$(vtnc preset list | j 'len(d["presets"])')" "0"

check "e a lista já diz quais partes um preset pode conter" \
    "$(vtnc preset list | j '",".join(p["part"] for p in d["parts"])')" \
    "appearance,islands,pages,monitors,keybinds,plugins"

# Sem preset aplicado, TODO Revert está indisponível — é o que a página
# vai desenhar, e vem da CLI, não da tela.
check "sem preset aplicado, o Revert de toda página está indisponível" \
    "$(vtnc preset list | j 'sum(1 for v in d["applied"]["revert"].values() if v)')" "6"

check "e tentar reverter recusa, dizendo por quê" \
    "$(vtnc preset revert islands | head -1)" \
    "vtnc: no preset has been applied yet, so there is nothing to go back to"

# ------------------------------------------------------------- salvar
check "um nome que escaparia da pasta é recusado" \
    "$(vtnc preset "../fuga" save | grep -c 'may only contain')" "1"

check "salvar sem dizer as partes salva TODAS" \
    "$(vtnc preset "Tudo" save | j 'len(d["parts"])')" "6"

check "salvar parcial guarda só o que foi pedido (6.2)" \
    "$(vtnc preset "So islands" save '["islands"]' | j '",".join(d["parts"])')" "islands"

check "e o arquivo foi escrito na pasta do usuário, não na de fábrica" \
    "$(ls "$cfg/presets" | sort | tr '\n' ' ')" "So islands.json Tudo.json "

check "a pasta de fábrica continua intocada" \
    "$(ls "$factory" | wc -l)" "0"

# ------------------------------------------------------------- aplicar
vtnc preset "So islands" apply >/dev/null

check "aplicar registra qual preset está valendo" \
    "$(vtnc preset get | j 'd["name"]')" "So islands"

check "o Revert da página que o preset trazia fica DISPONÍVEL" \
    "$(vtnc preset get | j 'd["revert"]["islands"] or "disponível"')" "disponível"

check "e o das outras continua indisponível, nomeando o preset" \
    "$(vtnc preset get | j 'd["revert"]["keybinds"]')" \
    'the preset "So islands" did not include this part, so it is unchanged by it'

# ------------------------------------------------------------- reverter
vtnc island barra delete >/dev/null
check "o usuário apagou a island" "$(cfgjson 'len(json.load(sys.stdin)["islands"])')" "0"

vtnc preset revert islands >/dev/null
check "o Revert trouxe a island de volta" \
    "$(cfgjson 'json.load(sys.stdin)["islands"][0]["name"]')" "barra"

# O Revert é POR PÁGINA: o resto da config não anda junto.
vtnc page bar delete >/dev/null 2>&1
vtnc preset revert islands >/dev/null
check "e não mexeu nas pages, que são outra página da Settings" \
    "$(cfgjson 'len(json.load(sys.stdin)["pages"])')" "0"

check "o nome da PÁGINA também serve, não só o da parte" \
    "$(vtnc preset revert Islands | j 'd["reverted"]')" "islands"

# ------------------------------------------- aplicar o que estava vazio
# A diferença entre "parte salva vazia" e "parte não salva" é o que a 6.2
# inteira depende, e só um teste de ponta a ponta mostra que ela
# sobreviveu ao disco.
vtnc preset "Sem islands" save '["islands"]' >/dev/null
vtnc island nova create >/dev/null 2>&1
check "criou uma island depois de salvar" \
    "$(cfgjson 'len(json.load(sys.stdin)["islands"])')" "2"

vtnc preset "Sem islands" apply >/dev/null
check "aplicar uma parte salva VAZIA esvazia de verdade, não é ignorada" \
    "$(cfgjson 'len(json.load(sys.stdin)["islands"])')" "1"

# ------------------------------------------------------------- apagar
check "apagar um preset do usuário funciona" \
    "$(vtnc preset "Tudo" delete | j 'd["deleted"]')" "Tudo"

check "e apagar um que não existe diz isso" \
    "$(vtnc preset "Fantasma" delete | head -1)" \
    'vtnc: no preset called "Fantasma"'

# ----------------------------------------- um preset de fábrica é read-only
cp "$cfg/presets/So islands.json" "$factory/Fabrica.json"
check "um preset de fábrica aparece na lista, marcado" \
    "$(vtnc preset list | j '[p["factory"] for p in d["presets"] if p["name"]=="Fabrica"][0]')" "True"

check "e apagá-lo é recusado, dizendo que é read-only (6.4)" \
    "$(vtnc preset "Fabrica" delete | grep -c 'read-only')" "1"

check "aplicá-lo funciona normalmente" \
    "$(vtnc preset "Fabrica" apply | j 'd["applied"]')" "Fabrica"

# Um preset do usuário com o mesmo nome ganha, e o de fábrica continua lá.
vtnc preset "Fabrica" save '["pages"]' >/dev/null
check "um preset do usuário com o mesmo nome esconde o de fábrica" \
    "$(vtnc preset list | j '[",".join(p["slices"]) for p in d["presets"] if p["name"]=="Fabrica"][0]')" "pages"

check "mas o arquivo de fábrica continua intocado no disco" \
    "$(python3 -I -c 'import json,sys;print(",".join(json.load(open(sys.argv[1]))["slices"]))' "$factory/Fabrica.json")" \
    "islands"

# ------------------------------------------------- um arquivo estragado
echo 'isto nao e json' >"$cfg/presets/Quebrado.json"
check "um preset ilegível aparece na lista COM o motivo, em vez de sumir" \
    "$(vtnc preset list | j '[p["problem"] for p in d["presets"] if p["name"]=="Quebrado"][0]')" \
    "this file is missing or is not valid JSON"

check "e tentar aplicá-lo recusa em vez de escrever lixo na config" \
    "$(vtnc preset "Quebrado" apply | grep -c 'cannot be read')" "1"

# -------------------------------------------- os verbos não vazam
check "save não existe fora do namespace preset" \
    "$(vtnc island barra save | head -1)" 'vtnc: "save" is only for the preset namespace'

exit $fail
