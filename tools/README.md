# tools

## Ambiente de teste: dois modos

**Padrão: Hyprland aninhado** (`headless/nested.sh`). Lançar o binário do
Hyprland de dentro de uma sessão Hyprland real abre uma nova instância
aninhada, numa janela, isolada da sessão real — é a forma documentada pelo
próprio wiki do Hyprland de testá-lo. `nested.sh start <env-file>` sobe essa
instância com dois outputs headless (FullHD e QuadHD, o par real do Theo) e
escreve `WAYLAND_DISPLAY`/`HYPRLAND_INSTANCE_SIGNATURE` em `<env-file>`;
`nested.sh stop <env-file>` a derruba.

Cuidado real: preserve o ambiente do chamador ao lançar — em especial
`WAYLAND_DISPLAY` — porque é dele que o backend Wayland aninhado do
Aquamarine tira seu *allocator*. Um `env -i` quebra isso silenciosamente
(foi o primeiro erro deste passo). Nunca rode `hyprctl dispatch` contra a
instância aninhada nem troque de workspace nela; selecione sempre pelo
`HYPRLAND_INSTANCE_SIGNATURE` para não confundir com a sessão real.

Limitações conhecidas: janelas sem foco renderizam a 15fps por padrão (não
confie nisso para timing/suavidade); D-Bus é da sessão inteira, não do
compositor aninhado (notificações/portais vão esbarrar na sessão real —
isole com `dbus-run-session` se for testar isso).

**Não usamos weston nem sway.** O aninhado é a forma documentada e correta
de testar o Hyprland; trocar de compositor hospedeiro não traria nada e
fugiria do caminho já comprovado pelo próprio projeto.

**Opt-in: a tela real do Theo.** Só quando o aninhado não dá confiabilidade
suficiente: suavidade/tempo de animação, comportamento real de múltiplos
monitores no hardware dele, qualquer coisa de sessão inteira (portais,
atalhos globais, notificação real), e a aceitação visual final. Pedir
autorização a cada vez, dizendo o que vai rodar e por quanto tempo, e como
abortar — nunca entrar nesse modo por conta própria.

**O que a tela real mostra de diferente** (medido em 2026-12-01, rodando
os quatro renders nela): uma janela de teste e TILADA pelo layout do
Theo, entao `grabToImage` captura o tamanho que o Hyprland deu a ela e nao
o que o harness pediu - no aninhado ela fica flutuante e sai no tamanho
pedido. Na pratica a captura da tela real vem maior e com o topo do
conteudo cortado. Nao e defeito da shell: e a diferenca entre pedir uma
janela de 400x120 num compositor que tila e noutro que nao tila. Quem
comparar as duas capturas lado a lado vai estranhar, e e so isso.

Os scripts de camada 4 reusam a sessao que estiver no ambiente quando
`NESTED_PID` ja estiver definido, em vez de subir o aninhado. E assim que
eles rodam na tela real:

```sh
NESTED_PID=real ./tests/visual/render-check.sh /tmp/saida.png
```

**Antes de qualquer compositor**: só as camadas 1 (lógica pura) e 2
(compilação do QML) dispensam compositor, com `QT_QPA_PLATFORM=offscreen`. A
camada 3 (contrato da CLI), a camada 4 (visual) e a geometria real de uma
island precisam do aninhado — no offscreen o `grabToImage` nunca chama o
callback de volta.

A largada do aninhado **não é confiável**: mais ou menos uma tentativa em
três morre cedo com `could not connect to wayland server` e nunca registra
a instância. Por isso o `nested.sh` tenta até três vezes e espera o
`hyprctl instances` listá-la, em vez de esperar um arquivo aparecer. A linha
`unable to lock lockfile .../wayland-N.lock` no log é **esperada**: o
Hyprland tenta primeiro nomear o próprio socket como o `WAYLAND_DISPLAY` do
hospedeiro, falha, e cai para o próximo livre.

## Arquivos

- `headless/nested.sh` — sobe/derruba o Hyprland aninhado.
- `headless/hyprland.lua` — config descartável do aninhado.
- `manual/` — roteiros para a tela do Theo, com config descartável, que
  devolvem os workspaces e o cursor no Ctrl-C.

## O que o aninhado NAO prova (2026-12-02)

O Theo levantou isto, e a medida deu razao a ele: *"nao da pra confiar
tanto assim no aninhado, principalmente com testes visuais, ja que ele
roda dentro de uma janela do hyprland"*.

Ele rodava com **tres** saidas, nao duas. Alem das duas virtuais, o
Hyprland aninhado ganha de graca uma saida chamada `WAYLAND-1` que E a
janela dele dentro da sessao do Theo — medido em **1270x1428, escala 2**,
num canto do espaco de telas. Nada impedia um teste de cair nela, com
escala diferente da que ele pensava estar medindo e geometria que muda
com a sessao. Ela agora entra `disabled` em
`tools/headless/hyprland.lua`, e sobram so as duas virtuais.

Isso conserta a geometria, e nao transforma o aninhado em tela real.
Continuam fora do alcance dele:

- **onde o compositor poe uma janela.** O aninhado roda a configuracao
  PADRAO do Hyprland; o Theo roda a dele, com dwindle, gaps e regras
  proprias. A mesma janela de Settings sai AZULEJADA no aninhado e
  FLUTUANDO E CENTRADA na tela dele — medido nos dois. Um numero de
  posicao tirado daqui nao descreve a maquina dele, e foi assim que a
  0.525 relatou um "fora da tela" que nao existia.
- **escala fracionaria**, que ele nao usa hoje mas um usuario usa.
- **o que de fato aparece aceso**, porque ninguem olha para estas telas:
  um render e um arquivo, e quem o olha sou eu, depois.

A regra que sai disto: pergunta sobre **conteudo** se responde no
aninhado; pergunta sobre **posicao, tamanho ou escala de janela** se
responde na tela do Theo, pedida a ele a cada vez.

## O fundo que o render não capturava (2026-12-04)

`grabToImage(contentItem)` **não inclui o `color` da Window**. Medido:
tudo o que nenhum widget cobria saía com alpha 0, e um visualizador
mostra transparência como **branco**.

Todo render feito até aqui tinha essa faixa, e eu a li como fundo — ela
nunca me levou a uma conclusão errada, mas podia, porque um fundo claro
numa shell escura é exatamente o tipo de coisa que a camada 4 existe
para pegar. Hoje o `settings-render.qml` repinta a cor da janela num
`Rectangle` atrás de tudo.

Não é maquiagem: a janela de verdade pinta essa cor. O render é que não
a estava capturando.
