pragma Singleton

import QtQml
import Quickshell
import "../core"
import "../core/shell-url.mjs" as ShellUrl
import "../core/config-shape.mjs" as Shape

// Services are unique and shared, switched on only while some visible
// widget needs them (decision 5.2). The shell — this registry, not the
// widget — keeps the count (decision 5.2b): a widget just acquires/releases
// by name, and never knows whether it was the first or the fifth.
//
// 0.513: o nome de um service nao se resolve mais num switch escrito aqui
// dentro. A decisao 0.502i registrava esse switch como provisorio e dizia
// que ele viraria um passo proprio "quando um service de terceiro precisar
// entrar" — e e este. O registro pergunta ao catalogo onde esta o QML do
// service e instancia dali, do mesmo jeito que a Page faz com um module.
//
// E quem chama `acquire` deixou de ser o widget: a Page liga e desliga os
// services que o meta do module declara. Nao e arrumacao — e o que faz a
// 5.2b valer tambem para um plugin de terceiro, porque o module dele NAO
// alcanca este singleton (decisao 4.14: por URL absoluta ele veria uma
// copia, com a propria contagem, que a CLI nao enxerga).
QtObject {
    id: root

    property var instances: ({}) // "plugin.service" -> service instance
    property var refCounts: ({}) // "plugin.service" -> int

    // Um service pedido antes de o plugin dele aparecer na varredura: a
    // contagem fica (quem pediu continua querendo) e a instancia nasce
    // quando o catalogo crescer. Sem isto, um service que chega na segunda
    // passada da varredura ficaria contado e nunca ligado — um buraco
    // silencioso, que e o modo de falhar que este passo todo combate.
    property Connections _catalogWatch: Connections {
        target: PluginRegistry
        function onCatalogChanged() { root._reconcile(); }
    }

    function _create(name) {
        const url = ShellUrl.loadableUrl(PluginRegistry.serviceUrl(name), Quickshell.shellDir, "../");
        if (url === "") return null;
        // Um service quebrado de terceiro nao pode derrubar a shell
        // (decisao 3.4d): vira aviso, e o widget que o pediu simplesmente
        // nao recebe nada.
        const component = Qt.createComponent(url);
        if (component.status !== Component.Ready) {
            console.warn("vtnc: service", name, "nao carregou:", component.errorString());
            component.destroy();
            return null;
        }
        const instance = component.createObject(root);
        component.destroy();
        if (!instance) {
            console.warn("vtnc: service", name, "nao instanciou");
            return null;
        }

        // O canal do service (decisao 5.7): a subarvore de config DELE, so
        // para leitura, e a pasta de dados DELE. Nada alem disso - nem o
        // CliRunner, nem a config do vtnc. Quem grava continua sendo a
        // shell (4b.4).
        //
        // Atribuido depois de criar, e nao como propriedade inicial,
        // porque um service que nao declara estas propriedades e o caso
        // comum: o clock do vtnc nao precisa de nenhuma. Atribuir numa
        // propriedade que nao existe e erro; perguntar antes nao e.
        const pluginId = PluginRegistry.pluginIdOfService(name);
        if (instance.hasOwnProperty("config"))
            instance.config = Qt.binding(() => Shape.pluginSettings(Config.data, pluginId));
        if (instance.hasOwnProperty("dataDir"))
            instance.dataDir = Paths.pluginStateDir(pluginId);
        return instance;
    }

    function _reconcile() {
        for (const name in refCounts) {
            if (name in instances) continue;
            const instance = _create(name);
            if (instance) instances = Object.assign({}, instances, { [name]: instance });
        }
    }

    function acquire(name) {
        const count = (refCounts[name] ?? 0) + 1;
        refCounts = Object.assign({}, refCounts, { [name]: count });
        if (count === 1) _reconcile();
    }

    function release(name) {
        const count = (refCounts[name] ?? 0) - 1;

        if (count <= 0) {
            const nextCounts = Object.assign({}, refCounts);
            delete nextCounts[name];
            refCounts = nextCounts;

            const instance = instances[name];
            const nextInstances = Object.assign({}, instances);
            delete nextInstances[name];
            instances = nextInstances;
            if (instance) instance.destroy();
        } else {
            refCounts = Object.assign({}, refCounts, { [name]: count });
        }
    }

    function get(name) {
        return instances[name] ?? null;
    }

    // 0.515: rodar um comando que um plugin declarou. Quem chama e a IPC,
    // e o service alvo pode nao estar ligado - a 5.2 so o liga enquanto um
    // widget visivel precisa dele.
    //
    // Por isso a chamada SEGURA o service pela mesma contagem de sempre,
    // em vez de inventar um caminho paralelo: se ninguem o tinha, ele e
    // construido para o comando e desmontado depois; se um widget ja o
    // tinha, a contagem sobe e desce e ele nem percebe. Um service caro
    // pagaria a construcao a cada comando, e e exatamente isso que o
    // temporizador de inatividade (oq-service-churn) resolve quando
    // chegar - a forma ja esta decidida, a medida e que falta.
    function runCommand(serviceName, command, verb, args) {
        acquire(serviceName);
        try {
            const instance = instances[serviceName];
            if (!instance)
                return { error: "service nao ligou: " + serviceName };
            if (typeof instance.cli !== "function")
                return { error: "o service " + serviceName + " declara comandos mas nao tem a funcao cli(name, verb, args)" };
            return { ok: instance.cli(command, verb, args) };
        } catch (error) {
            // Um comando de terceiro que lanca nao pode derrubar a IPC da
            // shell: vira resposta de erro, com a mensagem dele.
            return { error: "o comando " + command + " falhou: " + error };
        } finally {
            release(serviceName);
        }
    }

    function isRunning(name) {
        return name in instances;
    }

    function holders(name) {
        return refCounts[name] ?? 0;
    }

    // Quais services existem vem do catalogo, nao de uma lista aqui: um
    // service de terceiro aparece no `vtnc service list` sem esta shell
    // saber o nome dele.
    function list() {
        return PluginRegistry.serviceIds().map((name) => ({
            name: name,
            title: PluginRegistry.serviceTitle(name),
            running: isRunning(name),
            holders: holders(name),
        }));
    }
}
