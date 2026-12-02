-- Disposable config for the nested test Hyprland (tools/headless/nested.sh).
-- Outputs are created at runtime with `hyprctl output create headless`;
-- Hyprland names them HEADLESS-1, HEADLESS-2... in creation order and
-- matches these rules against them as they appear. Theo's real hardware:
-- a FullHD laptop panel and a QuadHD monitor.

-- A janela do proprio aninhado, DESLIGADA.
--
-- O Hyprland aninhado roda como cliente do Hyprland do Theo, entao ele
-- ganha de graca uma saida chamada WAYLAND-1 que E essa janela: 1270x1428
-- em escala 2, medido, e o tamanho muda com a sessao dele. Ela ficava ao
-- lado das duas virtuais e nada impedia um teste de cair nela — com
-- escala diferente e geometria que ninguem controla.
--
-- Foi o Theo quem levantou ("nao da pra confiar tanto assim no aninhado,
-- principalmente com testes visuais, ja que ele roda dentro de uma
-- janela"). Desligada, sobram so as duas virtuais, e a geometria de todo
-- teste passa a ser conhecida.
--
-- Isto nao torna o aninhado equivalente a tela real: posicionamento de
-- janela e decisao do compositor e a configuracao dele aqui e a padrao,
-- nao a do Theo. Para essas perguntas, a tela real continua sendo a
-- resposta — pedida a ele a cada vez.
hl.monitor({ output = "WAYLAND-1", disabled = true })

hl.monitor({ output = "HEADLESS-1", mode = "1920x1080@60", position = "0x0", scale = 1 })
hl.monitor({ output = "HEADLESS-2", mode = "2560x1440@60", position = "1920x0", scale = 1 })

hl.config({
    misc = {
        disable_hyprland_logo = true,
        force_default_wallpaper = 0,
    },
})
