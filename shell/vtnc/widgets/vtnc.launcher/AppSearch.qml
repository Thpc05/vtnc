import QtQuick
import Quickshell

// The launcher's search: the installed apps, their order, filtering, the
// terminal and opening. Nothing here is visual.
QtObject {
    id: root

    // The menu apps (Quickshell already drops NoDisplay and Hidden), in
    // alphabetical order, with the name ready to compare.
    readonly property var apps: DesktopEntries.applications.values
        .filter(entry => entry.command.length > 0)
        .map(entry => ({ key: root.fold(entry.name), entry: entry }))
        .sort((a, b) => a.key.localeCompare(b.key))

    // Those starting with the text, then those only containing it.
    function filter(text) {
        const query = fold(text);
        const starts = apps.filter(app => app.key.startsWith(query));
        const contains = apps.filter(app => app.key.indexOf(query) > 0);
        return starts.concat(contains).map(app => app.entry);
    }

    // Lowercase and without accents.
    function fold(text) {
        return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    }

    // "terminal" is the widget's option: a text or a list of texts.
    function terminalCommand(terminal) {
        if (typeof terminal === "string" && terminal !== "")
            return [terminal];
        // A JSON list gets here as a Qt list, which Array.isArray rejects.
        const parts = [];
        for (let i = 0; typeof terminal === "object" && i < (terminal?.length ?? 0); i++)
            parts.push(terminal[i]);
        if (parts.length > 0 && parts.every(part => typeof part === "string"))
            return parts;
        if (terminal !== undefined)
            console.warn("vtnc: launcher: \"terminal\" must be a text or a list of texts, using \"kitty\".");
        return ["kitty"];
    }

    // Opens one of the results; "terminal" is used by the apps that need one.
    function open(entry, terminal) {
        // open-app: the app stays open when vtnc closes.
        Quickshell.execDetached({
            command: [Quickshell.shellPath("common/open-app")].concat(entry.runInTerminal ? terminalCommand(terminal) : [], [...entry.command]),
            workingDirectory: entry.workingDirectory || Quickshell.env("HOME")
        });
    }
}
