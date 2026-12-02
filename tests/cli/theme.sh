#!/usr/bin/env bash
# Camada 3 da 0.524: o tema pela CLI, com o matugen DE VERDADE.
#
# Offscreen, e não contra shell viva, porque o tema inteiro sai de dois
# arquivos em disco — o config.json e a saída do matugen — e a CLI o
# responde com a shell fechada. Isso não é economia de teste: é a
# afirmação que o passo faz. Se `vtnc theme list` precisasse da shell no
# ar, ele não serviria num script de arranque, que é onde ele serve.
#
# A imagem é gerada aqui, com imagemagick, em vez de vir do repositório:
# um PNG versionado só para teste é peso morto, e uma imagem do Theo
# tornaria o resultado dependente da máquina dele.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cfg=$(mktemp -d); state=$(mktemp -d); work=$(mktemp -d)
fail=0

cleanup() { rm -rf "$cfg" "$state" "$work"; }
trap cleanup EXIT
trap 'exit 130' INT TERM

case "$cfg:$state:$work" in
    /tmp/*:/tmp/*:/tmp/*) ;;
    *) echo "theme.sh: RECUSANDO — pastas não descartáveis" >&2; exit 1 ;;
esac

if ! command -v matugen >/dev/null; then
    echo "theme.sh: PULANDO — matugen não está instalado"
    exit 0
fi

export VTNC_CONFIG_DIR="$cfg" VTNC_STATE_DIR="$state"
v() { "$here/cli/vtnc" "$@"; }
t() { v theme "$@"; }

check() {
    local desc="$1" got="$2" expected="$3"
    if [[ "$got" == "$expected" ]]; then echo "OK: $desc"
    else echo "FAIL: $desc — esperado [$expected], obtido [$got]"; fail=1; fi
}
hexy() {  # um valor é uma cor de verdade?
    [[ "$1" =~ ^#[0-9a-f]{6}$ ]] && echo "cor" || echo "[$1]"
}

echo '{"islands":[],"pages":{},"plugins":{}}' >"$cfg/config.json"

img="$work/wall.png"
magick -size 400x300 'gradient:#2a6fb0-#c04a2a' "$img" 2>/dev/null \
    || { echo "theme.sh: PULANDO — imagemagick não está instalado"; exit 0; }

# ---------------------------------------- antes de gerar: a reserva
check "sem o matugen ter rodado, o list já responde (a shell nasce com cor)" \
    "$(t list | python3 -c "
import json,sys
d = json.load(sys.stdin)
print(d['generated'], len(d['tokens']))")" "False 42"
check "e cada token já tem uma cor, nunca vazio" \
    "$(t list | python3 -c "
import json,sys
import re
d = json.load(sys.stdin)
bad = [t['token'] for t in d['tokens']
       if not re.match(r'^#[0-9a-f]{6}\$', t['dark']['color'])]
print(' '.join(bad) or 'todas')")" "todas"

before=$(t primary get | python3 -c "import json,sys; print(json.load(sys.stdin)['dark']['color'])")

# ------------------------------------------------- gerar de verdade
out=$(t generate "$img" 2>&1)
check "o matugen roda e devolve os papéis e as paletas" \
    "$(echo "$out" | python3 -c "
import json,sys
d = json.load(sys.stdin)
print(d['generated'], d['roles'] > 10, d['palettes'] > 1)" 2>/dev/null)" "True True True"
check "e o JSON fica na pasta de ESTADO, não na de config" \
    "$([[ -f "$state/matugen.json" && ! -f "$cfg/matugen.json" ]] && echo "estado" || echo "errado")" \
    "estado"

after=$(t primary get | python3 -c "import json,sys; print(json.load(sys.stdin)['dark']['color'])")
check "e a cor do token MUDOU — a imagem chegou nos tokens" \
    "$([[ "$before" != "$after" ]] && echo "mudou" || echo "igual a $before")" "mudou"
check "a cor nova é uma cor" "$(hexy "$after")" "cor"

check "o claro e o escuro saem os dois da mesma geração" \
    "$(t primary get | python3 -c "
import json,sys
d = json.load(sys.stdin)
print('diferentes' if d['dark']['color'] != d['light']['color'] else 'iguais')")" "diferentes"

# ------------------------------------------------ as quatro formas
t primary set dark "#ff0000" >/dev/null
check "cor fixa" "$(t primary get | python3 -c "
import json,sys; print(json.load(sys.stdin)['dark']['color'])")" "#ff0000"
check "e ela NÃO vaza para o modo claro" \
    "$(t primary get | python3 -c "
import json,sys; d=json.load(sys.stdin); print(d['light']['color'] != '#ff0000')")" "True"

t primary set dark "tone:primary:90" >/dev/null
check "um tom de paleta resolve numa cor da imagem" \
    "$(hexy "$(t primary get | python3 -c "
import json,sys; print(json.load(sys.stdin)['dark']['color'])")")" "cor"

t background set dark oled >/dev/null
check "oled é preto puro no escuro" "$(t background get | python3 -c "
import json,sys; print(json.load(sys.stdin)['dark']['color'])")" "#000000"
check "e branco puro no claro, quando pedido lá" \
    "$(t background set light oled >/dev/null; t background get | python3 -c "
import json,sys; print(json.load(sys.stdin)['light']['color'])")" "#ffffff"

t overSurface set dark "light:on_surface" >/dev/null
check "um token pode seguir o papel do OUTRO esquema" \
    "$(t overSurface get | python3 -c "
import json,sys; print(json.load(sys.stdin)['dark']['label'])")" "Light · On Surface"

# ------------------------------------------------------- o follows
t background set dark "" >/dev/null
check "a moldura segue o fundo enquanto ninguém a escolheu" \
    "$(python3 -c "
import json,subprocess
g = lambda t: json.loads(subprocess.run(['$here/cli/vtnc','theme',t,'get'],
    capture_output=True,text=True).stdout)['dark']['color']
print('segue' if g('frame') == g('background') else 'solta')")" "segue"
check "e um spec no FUNDO chega na moldura" \
    "$(t background set dark oled >/dev/null; t frame get | python3 -c "
import json,sys; print(json.load(sys.stdin)['dark']['color'])")" "#000000"
t frame set dark "#336699" >/dev/null
check "mas ela para de seguir no instante em que tem spec próprio" \
    "$(t frame get | python3 -c "
import json,sys; print(json.load(sys.stdin)['dark']['color'])")" "#336699"

# ------------------------------------------------- limpar e guardar
t frame set dark >/dev/null
check "set sem spec limpa, em vez de exigir aspas vazias" \
    "$(t frame get | python3 -c "
import json,sys; print(json.load(sys.stdin)['dark']['label'])")" "Auto"
check "e a chave some do config.json — a subárvore guarda as exceções" \
    "$(python3 -c "
import json
c = json.load(open('$cfg/config.json'))
print('frame' in c['theme']['colors']['dark'])")" "False"

# --------------------------------------------------------- recusas
check "um token que não existe é recusado" \
    "$(t naoexiste set dark oled 2>&1 >/dev/null | grep -c 'no such color token')" "1"
check "um modo que não existe é recusado" \
    "$(t primary set sepia oled 2>&1 >/dev/null | grep -c 'invalid mode')" "1"
check "um spec malformado é recusado dizendo as formas que existem" \
    "$(t primary set dark banana 2>&1 >/dev/null | grep -c 'is not a spec')" "1"
check "um hex incompleto é recusado" \
    "$(t primary set dark '#ff' 2>&1 >/dev/null | grep -c 'rrggbb')" "1"
# A forma errada é recusada; um papel que a imagem de HOJE não tem, não —
# ele pode vir na próxima imagem, e recusar impediria configurar antes de
# gerar.
t secondary set dark "dark:um_papel_que_nao_existe" >/dev/null 2>&1
check "um papel que esta imagem não produziu é ACEITO, e cai no padrão" \
    "$(hexy "$(t secondary get | python3 -c "
import json,sys; print(json.load(sys.stdin)['dark']['color'])")")" "cor"

check "uma imagem que não existe é recusada antes de gastar um processo" \
    "$(t generate /nao/existe.png 2>&1 >/dev/null | grep -c 'no such image')" "1"
check "um esquema que não existe é recusado com a lista" \
    "$(t set scheme banana 2>&1 >/dev/null | grep -c 'scheme-tonal-spot')" "1"

# ------------------------------------------------- o modo da shell
check "trocar o modo é uma escrita de config, não uma geração" \
    "$(t set mode light >/dev/null; python3 -c "
import json; print(json.load(open('$cfg/config.json'))['theme']['mode'])")" "light"
check "e o matugen NÃO roda de novo por causa disso" \
    "$(find "$state/matugen.json" -newermt '-1 seconds' | wc -l)" "0"

# -------------------- o esquema muda o que a MESMA imagem produz
t set scheme scheme-monochrome >/dev/null
t generate "$img" >/dev/null
mono=$(t secondary get | python3 -c "
import json,sys; print(json.load(sys.stdin)['light']['color'])")
t set scheme scheme-vibrant >/dev/null
t generate "$img" >/dev/null
vibrant=$(t secondary get | python3 -c "
import json,sys; print(json.load(sys.stdin)['light']['color'])")
check "o esquema escolhido muda o tema que a mesma imagem produz" \
    "$([[ "$mono" != "$vibrant" ]] && echo "muda" || echo "igual nos dois")" "muda"

# ------------------------------------------- um arquivo quebrado
echo 'isto nao e json' >"$state/matugen.json"
check "um matugen.json quebrado não deixa a shell sem cor: cai na reserva" \
    "$(hexy "$(t primary get | python3 -c "
import json,sys; print(json.load(sys.stdin)['dark']['color'])")")" "cor"

exit $fail
