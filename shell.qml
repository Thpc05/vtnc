import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "./core/config-shape.mjs" as ConfigShape
import "./core/face-schema.mjs" as FaceSchema
import "./core/grid.mjs" as Grid
import "./core"
import "./island"
import "./services"
import "./settings"

// Entry point. The CLI's `set` writes config.json directly (decision 4b.4),
// picked up live by Config's FileView; `call`, `get` and `list` talk to this
// running process over Quickshell's own IPC (decision 1b.1 — the
// infrastructure exists for the CLI to reach into it).
ShellRoot {
    IslandManager {
        configRef: Config
    }

    // 0.507: writes ~/.config/hypr/vtnc/keybinds.lua and reloads Hyprland
    // whenever config.hyprland changes and consent has been given.
    HyprlandSync {
        configRef: Config
    }

    // A plain window, not a layer-shell surface (decision 1d.6) — opens
    // with the shell for now; a toggle/keybind to show it on demand is a
    // later step's job, out of 0.503's scope.
    Settings {}

    // The island declares no trigger (decision 1b.5) — `call` lives on
    // `page` below. `end` is the one lifecycle verb that does belong here:
    // unstacking doesn't need to name a page, just which island to pop
    // (decision 1e.2).
    IpcHandler {
        target: "island"

        // 0.522: uma island desativada nao responde (decisao 14.4). A
        // recusa DIZ que ela esta desativada em vez de fingir que nao
        // existe: "no such island" mandaria o usuario procurar um erro de
        // digitacao que nao existe, e ele tem como religa-la.
        function _disabled(name) {
            const island = Config.island(name);
            return island && !ConfigShape.islandEnabled(island);
        }

        function end(name: string) {
            if (_disabled(name)) return;
            IslandState.end(name);
        }

        function get(name: string): string {
            const island = Config.island(name);
            if (!island) return JSON.stringify({ error: "no such island: " + name });
            if (!ConfigShape.islandEnabled(island))
                return JSON.stringify({ error: "island is disabled: " + name });
            const calledPage = IslandState.calledPage(name);
            return JSON.stringify({
                name: island.name,
                anchor: island.anchor ?? {},
                offset: island.offset ?? { x: 0, y: 0 },
                size: island.size ?? { w: 1, h: 1 },
                gap: island.gap ?? 0,
                layer: island.layer ?? "top",
                idlePage: island.page ?? "",
                calledPage: calledPage,
                page: calledPage !== "" ? calledPage : (island.page ?? ""),
                autohide: ConfigShape.resolveAutohide(Config.data, island),
                // Which page each mirror actually draws (0.506 criterion
                // 3) — a called page reaches only the focused monitor's
                // mirror; the rest report their own idle page, read back
                // without comparing a single pixel.
                mirrors: IslandState.mirrorPagesFor(name),
                // 0.508: o que a shell de fato enxerga da page que esta
                // island veste agora. `widgetCount` torna a decisao 6.1
                // observavel - duas islands na mesma page mudam juntas, e
                // isso se le daqui sem olhar pixel; `empty` e o estado da
                // 14.3, a page que nao existe mais.
                widgetCount: ((Config.page(calledPage !== "" ? calledPage : (island.page ?? "")) ?? {}).widgets ?? []).length,
                empty: !Config.page(calledPage !== "" ? calledPage : (island.page ?? "")),
                // 0.509: o module e a face que cada widget esta vestindo de
                // fato, resolvidos pelo registro e nao copiados da config -
                // uma instancia sem `face` veste o padrao do module, e e o
                // padrao que aparece aqui. E o que torna a troca de face
                // (3.3) observavel na shell viva, e nao so no config.json.
                widgets: (((Config.page(calledPage !== "" ? calledPage : (island.page ?? "")) ?? {}).widgets) ?? []).map((widget) => {
                    const face = widget.face ?? PluginRegistry.defaultFaceOf(widget.module);
                    return {
                        module: widget.module,
                        face: face,
                        // 0.510: os valores que a shell RESOLVEU para o
                        // face — o guardado quando serve, o default
                        // declarado quando nao. Os papeis de cor saem pelo
                        // nome, e nao ja virados cor: a tabela de cores e
                        // provisoria (3.4c) e um teste nao deve depender
                        // dela. O que se quer observar aqui e a resolucao,
                        // nao a pintura.
                        options: FaceSchema.resolveOptions(
                            PluginRegistry.optionSchemaOf(widget.module, face),
                            FaceSchema.storedOptionsFor(widget, face))
                    };
                }),
            });
        }

        // 0.522: a desativada some daqui tambem. A 14.4 diz, em letras,
        // "so nao aparece nem responde a CLI" - se ela respondesse, um
        // script acharia a island, mandaria chamar uma page e nada
        // aconteceria na tela, sem erro nenhum.
        function list(): string {
            const islands = ConfigShape.enabledIslands(Config.data);
            return JSON.stringify(islands.map((island) => ({
                name: island.name,
                anchor: island.anchor ?? {},
                offset: island.offset ?? { x: 0, y: 0 },
                size: island.size ?? { w: 1, h: 1 },
                gap: island.gap ?? 0,
                layer: island.layer ?? "top",
                page: IslandState.calledPage(island.name) || (island.page ?? ""),
                autohide: ConfigShape.resolveAutohide(Config.data, island),
                mirrors: IslandState.mirrorPagesFor(island.name),
            })));
        }
    }

    // Os monitores (0.523). Este e o unico namespace cujo `list` conta
    // algo que NAO esta no config.json: quais telas estao ligadas agora.
    // Por isso ele e IPC e nao calculo da CLI — so a shell tem
    // Quickshell.screens.
    //
    // A lista junta as duas coisas: o que esta ligado e o que esta
    // configurado. Um monitor configurado e desligado aparece com
    // `connected: false`, em vez de sumir: configurar a tela de casa
    // estando no escritorio tem de funcionar, e sem isso o usuario
    // escreveria uma configuracao que some da tela e pareceria perdida.
    IpcHandler {
        target: "monitor"

        // `listed` e a lista que o usuario escreveu; `islands` e quem
        // de fato aparece nesta tela depois da politica e do enabled.
        // Os dois nomes sao diferentes de proposito: com um so, a tela
        // nao teria como mostrar "voce bloqueou estas" ao lado de "estas
        // estao aqui", que e exatamente o que o usuario precisa ver.
        function _describe(name) {
            const entry = ConfigShape.monitorEntry(Config.data, name);
            return {
                name: name,
                connected: Quickshell.screens.some((screen) => screen.name === name),
                factor: entry.factor,
                policy: entry.policy,
                listed: entry.islands,
                islands: ConfigShape.islandsForMonitor(Config.data, name).map((i) => i.name),
                cellPx: Grid.cellSizePx(Config.data, name),
            };
        }

        function list(): string {
            const live = Quickshell.screens.map((screen) => screen.name);
            const names = [...new Set([...live, ...Object.keys(Config.data.monitors ?? {})])];
            return JSON.stringify(names.map((name) => _describe(name)));
        }

        function get(name: string): string {
            return JSON.stringify(_describe(name));
        }
    }

    // Global autohide config (0.505, decision 11.2c/12.4): no target name,
    // so it only answers `list`, the same grammar `page list` uses for a
    // nameless read. `set` writes config.json directly (decision 4b.4) and
    // never comes through here.
    IpcHandler {
        target: "autohide"

        function list(): string {
            return JSON.stringify(Config.data.autohide ?? ConfigShape.defaultAutohide());
        }
    }

    // Global hyprland config (0.507, decision 10.3b): no target name, same
    // nameless grammar as "autohide" above. `set` writes config.json
    // directly and never comes through here; `generate` is a local
    // write+reload (cli/vtnc), not IPC, so it doesn't appear here either.
    IpcHandler {
        target: "hyprland"

        function list(): string {
            return JSON.stringify(Config.data.hyprland ?? ConfigShape.defaultHyprland());
        }
    }

    IpcHandler {
        target: "page"

        // The trigger lives here, not on `island` (decision 1b.5):
        // `vtnc page <name> call <island>` pushes this page onto that
        // island's stack. Whatever's focused right now is captured once,
        // here — decision 1e.3b: the called page sticks to that monitor
        // until it closes, it doesn't follow focus afterwards.
        function call(name: string, island: string) {
            // 0.522: chamar uma page numa island desativada nao faz nada.
            // O alvo e a island, entao a recusa da 14.4 vale aqui tambem
            // - sem isto, a page seria empilhada numa island que nao esta
            // na tela e o usuario veria um comando "funcionar" sem efeito
            // nenhum, que e o pior tipo de silencio.
            const target = Config.island(island);
            if (target && !ConfigShape.islandEnabled(target)) return;
            IslandState.call(island, name, Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "");
        }

        function list(): string {
            const pages = Config.data.pages ?? {};
            return JSON.stringify(Object.keys(pages).map((name) => ({
                name: name,
                widgetCount: (pages[name].widgets ?? []).length,
            })));
        }

        function get(name: string): string {
            const page = Config.page(name);
            if (!page) return JSON.stringify({ error: "no such page: " + name });
            return JSON.stringify(page);
        }
    }

    // 0.512: o que a varredura de plugins achou. E o unico jeito de ver,
    // de fora, que um plugin existe mas nao carregou - um pluginApi fora
    // da faixa aparece aqui com `compatible: false` e o motivo escrito,
    // em vez de simplesmente nao desenhar e deixar o usuario adivinhando.
    IpcHandler {
        target: "plugin"

        function list(): string {
            return JSON.stringify(PluginRegistry.plugins().map((plugin) => ({
                id: plugin.id,
                version: plugin.version,
                pluginApi: plugin.pluginApi,
                author: plugin.author,
                builtin: plugin.builtin,
                compatible: plugin.compatible,
                // 0.514: instalado e habilitado sao dois estados
                // distintos (4.3), e quem desenha a pagina Plugins
                // precisa dos dois para oferecer o caminho de volta.
                enabled: plugin.enabled,
                loaded: plugin.loaded,
                modules: PluginRegistry.catalog.modules
                    .filter((entry) => entry.pluginId === plugin.id).map((entry) => entry.id),
                faces: PluginRegistry.catalog.faces
                    .filter((entry) => entry.pluginId === plugin.id)
                    .map((entry) => entry.moduleId + "/" + entry.face),
                problems: plugin.problems,
            })));
        }

        function get(name: string): string {
            const plugin = PluginRegistry.plugins().find((entry) => entry.id === name);
            if (!plugin) return JSON.stringify({ error: "no such plugin: " + name });
            return JSON.stringify(plugin);
        }

        // 0.515: os comandos que UM plugin declara, e rodar um deles. Os
        // dois ficam no namespace `plugin` e nao num namespace proprio
        // por plugin, porque a IPC do Quickshell tem alvos fixos escritos
        // neste arquivo - o namespace por plugin e coisa da CLI, que
        // traduz `vtnc shapes beat call` nesta chamada aqui.
        function commands(pluginId: string): string {
            return JSON.stringify(PluginRegistry.commands(pluginId));
        }

        function command(pluginId: string, name: string, payloadJson: string): string {
            let verb = "", args = [];
            try {
                const payload = JSON.parse(payloadJson);
                verb = payload.verb; args = payload.args;
            } catch (error) {
                return JSON.stringify({ error: "bad payload: " + error });
            }
            const entry = PluginRegistry.commandEntry(pluginId, name);
            if (!entry)
                return JSON.stringify({ error: "no such command: " + pluginId + " " + name });
            if (!entry.verbs.includes(verb))
                return JSON.stringify({
                    error: "the command " + name + " takes " + entry.verbs.join(", ") + ", not " + verb });
            return JSON.stringify(ServiceRegistry.runCommand(entry.serviceId, name, verb, args));
        }
    }

    IpcHandler {
        target: "service"

        function list(): string {
            return JSON.stringify(ServiceRegistry.list());
        }

        // 0.513: o nome e completo ("vtnc.clock"), e quem nao existe no
        // catalogo diz que nao existe em vez de responder "desligado" —
        // desligado e uma resposta valida sobre um service real, e a
        // diferenca entre as duas e exatamente o que alguem depurando um
        // plugin precisa ver.
        function get(name: string): string {
            const entry = ServiceRegistry.list().find((service) => service.name === name);
            if (!entry) return JSON.stringify({ error: "no such service: " + name });
            return JSON.stringify(entry);
        }
    }
}
