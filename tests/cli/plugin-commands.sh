#!/usr/bin/env bash
# Camada 3 da 0.515: o namespace de CLI que um plugin declara para si.
#
# O que só aqui se prova, e que node nenhum prova: que `vtnc shapes beat
# call` sai da CLI, atravessa a IPC, encontra o service certo e volta com
# o que ELE respondeu.
#
# E, junto, a coisa que eu mais queria medir e que não é óbvia: um comando
# chega à MESMA instância que o widget na tela está segurando — e não a uma
# cópia. O teste mede isso dos dois lados, com widget e sem, porque os dois
# lados têm comportamento diferente e os dois são corretos:
#
#   com um widget na tela  → o service está vivo, o contador acumula;
#   sem widget nenhum      → o service é construído para o comando e
#                            desmontado depois, então o contador volta a
#                            zero a cada chamada.
#
# O segundo é consequência direta da 5.2 (o service só vive enquanto algum
# widget visível precisa dele), e é exatamente o que o temporizador de
# inatividade do `oq-service-churn` vai mudar quando chegar. Está medido
# aqui para que a mudança apareça como uma falha deste teste, e não como
# uma surpresa.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cfg=$(mktemp -d); env_f=$(mktemp); plugins=$(mktemp -d); state=$(mktemp -d)
real_sig="${HYPRLAND_INSTANCE_SIGNATURE:-}"
fail=0

cleanup() {
    [[ -n "${QS_PID:-}" ]] && kill "$QS_PID" 2>/dev/null
    "$here/tools/headless/nested.sh" stop "$env_f"
    rm -rf "$cfg" "$env_f" "$plugins" "$state"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

check() {
    local desc="$1" got="$2" expected="$3"
    if [[ "$got" == "$expected" ]]; then echo "OK: $desc"
    else echo "FAIL: $desc — esperado [$expected], obtido [$got]"; fail=1; fi
}

case "$cfg:$plugins:$state" in
    /tmp/*:/tmp/*:/tmp/*) ;;
    *) echo "plugin-commands.sh: RECUSANDO — as pastas não são descartáveis" >&2; exit 1 ;;
esac

# --------------------------------------------------- o plugin descartável
mkdir -p "$plugins/shapes/modules/hexclock/faces/neon" "$plugins/shapes/services/pulse"
cat >"$plugins/shapes/plugin.json" <<'JSON'
{ "id": "shapes", "version": "1.0.0", "pluginApi": 1, "author": "ninguem",
  "modules": ["modules/hexclock"], "faces": ["modules/hexclock/faces/neon"],
  "services": ["services/pulse"] }
JSON

# Os comandos moram no meta do SERVICE, e não no manifesto do plugin: é o
# service que os atende, então declará-los noutro lugar deixaria a shell
# adivinhando a quem entregar.
cat >"$plugins/shapes/services/pulse/meta.json" <<'JSON'
{ "service": "pulse", "title": "Pulse", "component": "Pulse.qml",
  "commands": [
    { "name": "beat", "verbs": ["call", "get"], "summary": "Bate uma vez, ou diz quantas bateu" },
    { "name": "echo", "verbs": ["call"], "summary": "Devolve o que recebeu" }
  ] }
JSON
cat >"$plugins/shapes/services/pulse/Pulse.qml" <<'QML'
import QtQml

// Uma porta só para os comandos (0.515): `cli(name, verb, args)`. A shell
// confere o nome e o verbo contra o manifesto ANTES de chegar aqui, então
// este lado não precisa validar — só atender.
QtObject {
    id: service
    property int beats: 0
    readonly property string label: "beats=" + beats

    function cli(name, verb, args) {
        if (name === "beat")
            return verb === "call" ? { beats: ++service.beats } : { beats: service.beats };
        if (name === "echo") return { heard: args };
        return { error: "nao conheco " + name };
    }
}
QML

cat >"$plugins/shapes/modules/hexclock/meta.json" <<'JSON'
{ "module": "hexclock", "title": "Hex clock", "component": "HexClock.qml",
  "services": ["shapes.pulse"], "defaultFace": "neon", "placeable": true,
  "defaultCell": { "w": 4, "h": 2 } }
JSON
cat >"$plugins/shapes/modules/hexclock/HexClock.qml" <<QML
import QtQuick
import "file:$here/core" as VtncCore
Item {
    id: root
    property var widgetConfig: ({})
    property var services: ({})
    readonly property string label: {
        const pulse = root.services["shapes.pulse"];
        return pulse ? pulse.label : "sem service";
    }
    readonly property string faceUrl: VtncCore.PluginRegistry.catalog
        ? VtncCore.PluginRegistry.resolvedFaceUrl("shapes.hexclock", "neon") : ""
    onFaceUrlChanged: root.loadFace()
    function loadFace() {
        if (root.faceUrl === "") return;
        faceLoader.setSource(root.faceUrl, { label: Qt.binding(() => root.label) });
    }
    Loader { id: faceLoader; anchors.fill: parent; Component.onCompleted: root.loadFace() }
}
QML
cat >"$plugins/shapes/modules/hexclock/faces/neon/meta.json" <<'JSON'
{ "face": "neon", "module": "shapes.hexclock", "title": "Neon", "component": "Neon.qml" }
JSON
cat >"$plugins/shapes/modules/hexclock/faces/neon/Neon.qml" <<'QML'
import QtQuick
Item {
    required property string label
    property var options: ({})
    Rectangle { anchors.fill: parent; color: "#ff00aa"
        Text { anchors.centerIn: parent; text: parent.parent.label; color: "white" } }
}
QML

# Duas pages: uma COM o widget do plugin, outra sem. Trocar a page da
# island é o que liga e desliga o service, e é assim que o teste chega aos
# dois lados da medida.
cat >"$cfg/config.json" <<'JSON'
{ "cell": { "base": 8 }, "monitors": {},
  "islands": [
    { "name": "bar", "anchor": { "top": true, "left": true, "right": true },
      "offset": {"x":0,"y":0}, "size": {"w":40,"h":4}, "gap": 0,
      "layer": "top", "page": "comwidget" }
  ],
  "pages": {
    "comwidget": { "grid": {"cols":40,"rows":4}, "widgets": [
        { "module": "shapes.hexclock", "cell": {"x":0,"y":0,"w":6,"h":2} } ] },
    "semwidget": { "grid": {"cols":40,"rows":4}, "widgets": [
        { "module": "vtnc.clock", "cell": {"x":0,"y":0,"w":6,"h":2} } ] }
  },
  "plugins": {} }
JSON

export VTNC_CONFIG_DIR="$cfg" VTNC_PLUGIN_DIR="$plugins" VTNC_STATE_DIR="$state"
v() { "$here/cli/vtnc" "$@"; }
j() { python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }

# ------------------------------------------- recusas, sem shell no ar
# Elas respondem antes da IPC de propósito: um nome errado não deve virar
# uma viagem até a shell só para voltar com erro, e a CLI tem de dizer o
# que há de errado mesmo com a shell fora do ar.
check "um namespace que não é plugin nenhum continua sendo erro de namespace" \
    "$(v naoexiste list 2>&1 >/dev/null | grep -c 'unknown namespace')" "1"
check "um comando que o plugin não declara é recusado, dizendo quais existem" \
    "$(v shapes naoexiste call 2>&1 >/dev/null | grep -c 'beat, echo')" "1"
check "um verbo que o comando não aceita é recusado, dizendo quais aceita" \
    "$(v shapes echo get 2>&1 >/dev/null | grep -c 'takes call, not get')" "1"
check "e nada disso precisou da shell" \
    "$(v shapes list | j 'len(d)')" "2"

# ----------------------------------------------------- a shell viva
"$here/tools/headless/nested.sh" start "$env_f" || exit 1
# shellcheck disable=SC1090
source "$env_f"
if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" || "$HYPRLAND_INSTANCE_SIGNATURE" == "$real_sig" ]]; then
    echo "plugin-commands.sh: RECUSANDO — instância aninhada não comprovada" >&2
    exit 1
fi

QT_QPA_PLATFORM=wayland qs -p "$here" -n >"$cfg/qs.log" 2>&1 &
QS_PID=$!
for _ in $(seq 1 80); do v island list >/dev/null 2>&1 && break; sleep 0.2; done
sleep 1.5

# --------------------------------- o comando chega ao service, e volta
check "o plugin declara dois comandos, com o resumo que a ajuda mostra" \
    "$(v shapes list | j "' '.join(sorted(c['name'] for c in d))")" "beat echo"
check "e cada um diz de que service veio" \
    "$(v shapes list | j "' '.join(sorted({c['serviceId'] for c in d}))")" "shapes.pulse"
check "os argumentos chegam inteiros do outro lado" \
    "$(v shapes echo call um dois | j "d['ok']['heard']")" "['um', 'dois']"
check "um comando sem argumento nenhum também chega" \
    "$(v shapes echo call | j "d['ok']['heard']")" "[]"

# ------------------- COM widget na tela: o comando acha a mesma instância
# A island é por monitor, então um widget numa island vira um widget por
# tela — a contagem é o número de monitores, e no aninhado são três. O
# número vem de `hyprctl`, e não escrito aqui, porque o arranjo do
# aninhado pode mudar e isto não é o que o teste quer medir.
monitors=$(hyprctl monitors -j | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))')
check "a island espelha-se em todos os monitores" \
    "$(v island bar get | j "len(d['mirrors'])")" "$monitors"
check "com o widget na tela, o service está ligado, com um dono por monitor" \
    "$(v service shapes.pulse get | j "str(d['running']) + ' ' + str(d['holders'])")" "True $monitors"
v shapes beat call >/dev/null
v shapes beat call >/dev/null
# Esta é A medida do passo. Se o comando falasse com uma cópia do service
# — que é o defeito que a fronteira de plugin produz com facilidade, e que
# a 0.512 já pegou uma vez — cada chamada ergueria a sua própria instância
# e a contagem nunca passaria de 1.
check "duas batidas acumulam: o comando achou a instância que o widget segura" \
    "$(v shapes beat get | j "d['ok']['beats']")" "2"
check "o comando não mudou quem segura o service" \
    "$(v service shapes.pulse get | j "str(d['holders'])")" "$monitors"
# O caminho de volta — o widget na tela enxergar o que o comando mudou —
# não dá para medir por aqui: `island get` devolve a CONFIGURAÇÃO da
# island, não as propriedades vivas do widget. Quem prova aquele sentido é
# o render da 0.514, que leva um valor do service até os pixels.

# ------------------ SEM widget: o comando ergue o service e o desmonta
v island bar set page semwidget >/dev/null
sleep 1
check "trocando a page, ninguém segura mais o service" \
    "$(v service shapes.pulse get | j "str(d['running']) + ' ' + str(d['holders'])")" "False 0"
check "o comando roda assim mesmo: ele ergue o service para a chamada" \
    "$(v shapes beat call | j "d['ok']['beats']")" "1"
check "mas a contagem recomeça, porque a instância foi desmontada depois" \
    "$(v shapes beat call | j "d['ok']['beats']")" "1"
check "e o service continua desligado depois do comando, sem vazar dono" \
    "$(v service shapes.pulse get | j "str(d['running']) + ' ' + str(d['holders'])")" "False 0"

# --------------------------------------- desabilitado some com o namespace
v plugin shapes set enabled false >/dev/null
sleep 0.8
check "um plugin desabilitado não atende comando, e diz como religá-lo" \
    "$(v shapes beat call 2>&1 >/dev/null | grep -c 'is disabled')" "1"
v plugin shapes set enabled true >/dev/null
sleep 0.8
check "religado, ele volta a atender" \
    "$(v shapes beat call | j "d['ok']['beats']")" "1"

# ------------------------------------- um comando que lança não derruba nada
check "o vtnc continua respondendo depois de tudo isso" \
    "$(v island list | j 'len(d)')" "1"

exit $fail
