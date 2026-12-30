import QtQuick
import Quickshell

// The end of both "vtnc preview": waits for the drawing to settle, saves the
// picture to "out" and quits.
Scope {
    id: root

    required property string out
    property Item shot: null // what the picture is of

    // Last chance to change what is drawn.
    signal settled

    function fail(message) {
        console.warn("vtnc-preview: " + message);
        Qt.quit();
    }

    function take(item) {
        shot = item;
        wait.start();
    }

    // Services (battery, network, sound) take a moment to answer.
    Timer {
        id: wait
        interval: 1800
        onTriggered: {
            root.settled();
            grab.start();
        }
    }

    Timer {
        id: grab
        interval: 100
        onTriggered: {
            const started = root.shot.grabToImage(result => {
                if (!result.saveToFile(root.out))
                    console.warn("vtnc-preview: couldn't save the picture.");
                Qt.quit();
            });
            if (!started)
                root.fail("couldn't draw the picture.");
        }
    }
}
