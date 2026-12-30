import QtQuick
import Quickshell
import Quickshell.Io

// Where the file of a widget type is. A widget in the user's folder takes the
// place of the project's one with the same name.
Scope {
    id: root

    property string userDirectory: "" // "": only the project's widgets
    property bool missing: false

    // Only reading tells whether a file exists.
    FileView {
        id: probe
        blockAllReads: true
        printErrors: false
        onLoadFailed: failure => root.missing = failure === FileViewError.FileNotFound
    }

    // The type becomes a folder and a file name.
    function isType(type) {
        return typeof type === "string" && /^[a-z][a-z0-9]*$/.test(type);
    }

    // The "clock" type is the file clock/Clock.qml.
    function fileName(type) {
        return type.charAt(0).toUpperCase() + type.slice(1) + ".qml";
    }

    function exists(path) {
        missing = false;
        probe.path = path;
        probe.reload();
        probe.text();
        return !missing;
    }

    // The user's folder of this type, or "" if there is no widget in it.
    function userFolder(type) {
        if (userDirectory === "")
            return "";
        const folder = userDirectory + "/" + type;
        return exists(folder + "/" + fileName(type)) ? folder : "";
    }

    // A path as a URL: "#" and "?" would cut it.
    function url(path) {
        return "file://" + encodeURI(path).replace(/#/g, "%23").replace(/\?/g, "%3F");
    }
}
