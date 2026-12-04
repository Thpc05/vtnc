#!/usr/bin/env bash
# Camada 3 da 0.531: as dependências pela CLI, offscreen.
#
# A afirmação central do passo é NEGATIVA, e por isso ela é o primeiro
# teste: faltar dependência não impede nada. A 5.4 original mandava
# recusar a config; o Theo substituiu isso — se alguém quiser rodar o
# vtnc sem Hyprland, a CLI não faz nada contra.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cfg=$(mktemp -d); state=$(mktemp -d); plug=$(mktemp -d); bin=$(mktemp -d)
fail=0

cleanup() { rm -rf "$cfg" "$state" "$plug" "$bin"; }
trap cleanup EXIT
trap 'exit 130' INT TERM

case "$cfg:$state:$plug:$bin" in /tmp/*:/tmp/*:/tmp/*:/tmp/*) ;; *) echo "RECUSANDO" >&2; exit 1 ;; esac

export VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state" VTNC_PLUGIN_DIR="$plug"

check() {
    local desc="$1" got="$2" expected="$3"
    if [[ "$got" == "$expected" ]]; then echo "OK: $desc"
    else echo "FAIL: $desc — esperado [$expected], obtido [$got]"; fail=1; fi
}

vtnc() { "$here/cli/vtnc" "$@" 2>&1; }
j() { python3 -I -c "import json,sys;d=json.load(sys.stdin);print($1)"; }

echo '{"cell":{"base":8},"monitors":{},"islands":[],"pages":{},"plugins":{},
       "autohide":{"enabled":false,"mode":"always","distance":2},
       "hyprland":{"enabled":false,"keybinds":[]},
       "theme":{"mode":"dark","scheme":"scheme-tonal-spot","colors":{"light":{},"dark":{}}}}' \
    >"$cfg/config.json"

# Um plugin que pede um binário que com certeza não existe.
mkdir -p "$plug/fantasma"
cat >"$plug/fantasma/plugin.json" <<'JSON'
{
  "id": "fantasma", "version": "1.0.0", "pluginApi": 1, "author": "teste",
  "description": "Pede algo que não existe.",
  "modules": [], "faces": [], "services": [],
  "dependencies": [
    { "need": "command", "name": "vtnc-nao-existe-mesmo",
      "what": "Um programa inventado para este teste.",
      "breaks": "Nada, porque ele não existe.",
      "install": { "arch": "pacman -S nada", "any": "não instale" } }
  ]
}
JSON

# ------------------------------------------- a afirmação negativa, primeiro
check "a saída diz, em campo próprio, que nada disto bloqueia" \
    "$(vtnc dependency list | j 'd["blocking"]')" "False"

check "e o resumo repete isso em palavras, onde o usuário lê" \
    "$(vtnc dependency list | j '"diz" if "reminder, not a gate" in d["summary"] else d["summary"]')" \
    "diz"

check "um item que FALTA aparece marcado como não achado" \
    "$(vtnc dependency list | j '[e["found"] for e in d["dependencies"] if e["name"]=="vtnc-nao-existe-mesmo"][0]')" \
    "False"

# E com ele faltando, a config continua sendo escrita normalmente. É o
# coração do passo: nenhum comando passa a recusar.
check "com uma dependência faltando, escrever config CONTINUA funcionando" \
    "$(vtnc island nova create >/dev/null 2>&1; python3 -I -c 'import json,sys;print(len(json.load(open(sys.argv[1]))["islands"]))' "$cfg/config.json")" \
    "1"

# `set` imprime a island resultante, como sempre. O que não pode
# aparecer é AVISO de dependência: o lembrete mora na página e no
# arranque, e não no caminho de escrita — checar o PATH e o fontconfig a
# cada `set` seria gasto puro, e ninguém leria.
check "e o caminho de escrita não ganhou aviso de dependência nenhum" \
    "$(vtnc island nova set gap 1 | grep -ci 'depend')" "0"

# ------------------------------------------------------ o que o vtnc pede
check "o próprio vtnc declara o que usa, e hyprctl está entre eles" \
    "$(vtnc dependency list | j '"sim" if any(e["name"]=="hyprctl" for e in d["dependencies"]) else "não"')" \
    "sim"

check "cada item diz o que QUEBRA sem ele, que é o que substitui severidade" \
    "$(vtnc dependency list | j '"todos" if all(e["breaks"] for e in d["dependencies"]) else "algum sem"')" \
    "todos"

check "e quem pediu, para o usuário saber de onde vem a exigência" \
    "$(vtnc dependency list | j '[e["wantedBy"] for e in d["dependencies"] if e["name"]=="hyprctl"][0][0]')" \
    "vtnc"

# ------------------------------------------------- a dica de instalação
check "a dica vem da distro pedida" \
    "$(vtnc dependency list arch | j '[e["hint"] for e in d["dependencies"] if e["name"]=="hyprctl"][0]')" \
    "pacman -S hyprland"

check "e cai na genérica quando a distro não tem a sua" \
    "$(vtnc dependency list nixos | j '[e["hint"] for e in d["dependencies"] if e["name"]=="hyprctl"][0]')" \
    "install Hyprland from your distribution"

# -------------------------------------------- um plugin desligado não pede
vtnc plugin fantasma set enabled false >/dev/null 2>&1
check "desligar o plugin tira a exigência dele da lista" \
    "$(vtnc dependency list | j '"sumiu" if not any(e["name"]=="vtnc-nao-existe-mesmo" for e in d["dependencies"]) else "ficou"')" \
    "sumiu"

# --------------------------------------- um manifesto mal declarado avisa
mkdir -p "$plug/torto"
cat >"$plug/torto/plugin.json" <<'JSON'
{
  "id": "torto", "version": "1.0.0", "pluginApi": 1, "author": "teste",
  "description": "Declara uma dependência sem dizer o que quebra.",
  "modules": [], "faces": [], "services": [],
  "dependencies": [ { "need": "command", "name": "algo", "what": "Alguma coisa." } ]
}
JSON

# `vtnc plugin list` fala com a shell viva por IPC, e este teste roda
# offscreen de propósito — então a varredura é chamada direto, que é o
# mesmo código que a shell usa.
catalog() {
    node -e '
Promise.all([import("'"$here"'/cli/lib/plugins.js"), import("'"$here"'/cli/lib/store.js")])
  .then(([p, s]) => {
      const cat = p.loadCatalog(s.readConfig());
      const e = cat.plugins.find((x) => x.id === "torto");
      console.log(JSON.stringify({ problems: e ? e.problems : null, loaded: e ? e.loaded : null }));
  });'
}

check "uma dependência sem 'breaks' vira problema DO PLUGIN, nomeado" \
    "$(catalog | j '"avisa" if any("what stops working" in p for p in d["problems"]) else "calou"')" \
    "avisa"

check "e o problema nomeia a dependência, não só o plugin" \
    "$(catalog | j '"nomeia" if any("algo" in p for p in d["problems"]) else "genérico"')" \
    "nomeia"

# Mas não impede o plugin de carregar: seria estranho recusar o plugin
# inteiro por causa do texto de um lembrete que não bloqueia nada.
check "e mesmo assim o plugin carrega" \
    "$(catalog | j 'd["loaded"]')" "True"

check "get de um nome que ninguém pede recusa com motivo" \
    "$(vtnc dependency "inventado" get | head -1)" \
    'vtnc: nothing called "inventado" is required (vtnc dependency list shows them all)'

check "e um verbo que não existe no namespace diz quais existem" \
    "$(vtnc dependency set | head -1)" \
    "vtnc: dependency takes list and get — not set"

exit $fail
