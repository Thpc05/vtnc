#!/usr/bin/env bash
# A invariante da 0.526, e a única medida que o Theo pediu para este passo:
# "todos puxarem dos token e nao declararem nada sozinhos".
#
# Nenhum QML da shell escreve uma cor. Nem um hexadecimal, nem um nome de
# cor do Qt ("white", "red", "transparent" é o único permitido, porque
# ausência de cor não é cor).
#
# Isto é grep e não teste de unidade de propósito: a regra é sobre o TEXTO
# dos arquivos, e qualquer coisa mais esperta deixaria passar o caso que
# importa — alguém escrevendo uma cor nova amanhã, por pressa.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$here"
fail=0

# A paleta de reserva vive em core/tokens.mjs, que não é QML — é lá, e só
# lá, que um hexadecimal é a resposta certa.
# A UNICA excecao: o magenta de "este token nao existe", em core/Theme.qml.
# Ele nao e uma cor da shell, e um aviso — e tem de continuar visivel mesmo
# quando o tema inteiro falhou. Cair num token real o esconderia.
hex=$(grep -rn '"#[0-9a-fA-F]\{3,8\}"' --include='*.qml' \
        island/ settings/ modules/ page/ core/ services/ 2>/dev/null \
        | grep -v '^core/Theme.qml:.*#ff00ff' || true)
if [[ -n "$hex" ]]; then
    echo "FAIL: cor escrita à mão no QML — ela devia vir de um token:"
    echo "$hex" | sed 's/^/    /'
    fail=1
else
    echo "OK: nenhum hexadecimal escrito à mão no QML da shell"
fi

# Nomes de cor do Qt são a mesma coisa por outro caminho.
named=$(grep -rnE 'color:[[:space:]]*"(white|black|red|green|blue|gray|grey|yellow|orange|cyan|magenta|lightgray|darkgray)"' \
        --include='*.qml' island/ settings/ modules/ page/ core/ services/ 2>/dev/null || true)
if [[ -n "$named" ]]; then
    echo "FAIL: nome de cor do Qt no QML — ele também não vem do tema:"
    echo "$named" | sed 's/^/    /'
    fail=1
else
    echo "OK: nenhum nome de cor do Qt"
fi

# E toda face declara o canal: uma que esqueça fica sem cor só quando
# alguém abre aquela tela, que é tarde demais para descobrir.
missing=""
for face in modules/*/faces/*/*.qml; do
    grep -q 'property var palette' "$face" || missing+="    $face"$'\n'
done
if [[ -n "$missing" ]]; then
    echo "FAIL: face sem o canal palette:"
    printf '%s' "$missing"
    fail=1
else
    echo "OK: todas as $(ls modules/*/faces/*/*.qml | wc -l) faces declaram o canal palette"
fi

exit $fail
