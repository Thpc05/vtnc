pragma Singleton

import QtQml
import Quickshell
import Quickshell.Io

// The one door between any QML in this shell and the real `cli/vtnc`
// binary. Settings uses this exclusively to change anything (decision
// 6.3's exception: the CLI writes direct, Settings never does) — it never
// touches Config or config.json itself. Acceptance criterion 4 of 0.503
// proves the boundary by making cli/vtnc non-executable and checking that
// nothing from the Islands page still reaches config.json.
QtObject {
    id: root

    property Component processComponent: Component {
        Process {}
    }

    function run(args) {
        const proc = processComponent.createObject(root, {
            command: [Quickshell.shellDir + "/cli/vtnc", ...args],
        });
        if (!proc) {
            console.warn("vtnc: CliRunner failed to create a process for", args);
            return;
        }
        // `running` flips back to false both when the command finishes
        // normally and when it never started at all (cli/vtnc not
        // executable) — one handler covers both ways this needs cleanup.
        proc.runningChanged.connect(function () {
            if (!proc.running) proc.destroy();
        });
        proc.running = true;
    }

    // Perguntar a CLI, em vez de mandar (0.529).
    //
    // Todo o resto da Settings le o estado do `Config`, que e um FileView
    // num arquivo so. Os presets nao cabem nisso: sao uma PASTA de
    // arquivos, mais a de fabrica dentro da shell, e um indice escrito
    // pela CLI — como o da 0.517 — nao veria um arquivo que alguem
    // largasse ali a mao.
    //
    // Entao a tela pergunta, e quem responde e a mesma CLI de sempre, com
    // o mesmo JSON que o usuario veria no terminal. A fronteira da 6.3
    // nao muda: a Settings continua sem logica propria.
    function query(args, onResult) {
        const proc = processComponent.createObject(root, {
            command: [Quickshell.shellDir + "/cli/vtnc", ...args],
        });
        if (!proc) {
            console.warn("vtnc: CliRunner failed to create a process for", args);
            onResult(null);
            return;
        }
        const collector = collectorComponent.createObject(proc);
        proc.stdout = collector;
        proc.exited.connect(function (code) {
            let parsed = null;
            if (code === 0) {
                try {
                    parsed = JSON.parse(collector.text);
                } catch (error) {
                    // Nao e so um log: sem isto a tela fica vazia sem
                    // dizer nada, e um JSON quebrado da CLI vira "nao ha
                    // preset nenhum" aos olhos do usuario.
                    console.warn("vtnc: could not read the answer to", args.join(" "), "—", error);
                }
            }
            onResult(parsed);
            proc.destroy();
        });
        proc.running = true;
    }

    property Component collectorComponent: Component {
        StdioCollector {}
    }
}
