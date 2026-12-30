import QtQuick
import QtQuick.Shapes
import "common/Theme.js" as Theme

// Tree with curved lines linking parent and children. It doesn't know what the
// nodes are: each one is { id, label, children }. The user of it keeps what is
// open and chosen. The keyboard stays on the whole tree, so rows can be rebuilt.
Flickable {
    id: root

    required property var nodes // top level
    required property var expanded // id -> true
    required property string current
    signal picked(string id)
    signal toggled(string id, bool open)

    readonly property int rowHeight: 28
    readonly property int indent: 18
    readonly property var rows: flatten(nodes, 0, [], null, [])
    readonly property int currentRow: rows.findIndex(row => row.id === current)

    contentWidth: width
    contentHeight: rows.length * rowHeight + 16
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    acceptedButtons: Qt.NoButton
    activeFocusOnTab: true

    // "guides" says, for each column before the parent's, whether the line goes on.
    function flatten(list, depth, guides, parent, out) {
        list.forEach((node, index) => {
            const last = index === list.length - 1;
            const children = node.children ?? [];
            const open = children.length > 0 && expanded[node.id] === true;
            out.push({ id: node.id, label: node.label, depth: depth, guides: guides, last: last,
                parent: parent, child: children.length > 0 ? children[0].id : null, open: open });
            if (open)
                flatten(children, depth + 1, depth === 0 ? [] : guides.concat([!last]), node.id, out);
        });
        return out;
    }

    function lines(row) {
        const x = column => 9 + column * indent;
        const middle = rowHeight / 2;
        let path = "";
        row.guides.forEach((continues, column) => {
            if (continues)
                path += "M " + x(column) + " 0 V " + rowHeight + " ";
        });
        if (row.depth > 0) {
            const px = x(row.depth - 1);
            path += "M " + px + " 0 V " + (middle - 8) + " Q " + px + " " + middle + " " + (px + 8) + " " + middle
                + " H " + (x(row.depth) - 7) + " ";
            if (!row.last)
                path += "M " + px + " " + (middle - 8) + " V " + rowHeight + " ";
        }
        if (row.open)
            path += "M " + x(row.depth) + " " + (middle + 7) + " V " + rowHeight;
        return path || "M 0 0";
    }

    function step(delta) {
        const next = rows[Math.max(0, Math.min(rows.length - 1, currentRow + delta))];
        if (next)
            picked(next.id);
    }

    function show() {
        if (currentRow < 0)
            return;
        const top = 8 + currentRow * rowHeight;
        if (top < contentY)
            contentY = Math.max(0, top - 8);
        else if (top + rowHeight > contentY + height)
            contentY = top + rowHeight + 8 - height;
    }

    onCurrentRowChanged: Qt.callLater(show)

    Keys.onPressed: event => {
        const row = rows[currentRow];
        if (!row)
            return;
        if (event.key === Qt.Key_Up)
            step(-1);
        else if (event.key === Qt.Key_Down)
            step(1);
        else if (event.key === Qt.Key_Home)
            step(-rows.length);
        else if (event.key === Qt.Key_End)
            step(rows.length);
        else if (event.key === Qt.Key_Right) {
            if (row.child !== null && !row.open)
                toggled(row.id, true);
            else if (row.child !== null)
                picked(row.child);
        } else if (event.key === Qt.Key_Left) {
            if (row.open)
                toggled(row.id, false);
            else if (row.parent !== null)
                picked(row.parent);
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            if (row.child !== null)
                toggled(row.id, !row.open);
        } else
            return;
        event.accepted = true;
    }

    Item {
        y: 8
        width: root.width

        Repeater {
            model: root.rows.length

            Item {
                id: line

                required property int index
                // When shrinking, the row disappears a moment after the list.
                readonly property var row: root.rows[index] ?? { id: "", label: "", depth: 0, guides: [], last: true, child: null, open: false }
                readonly property bool selected: row.id === root.current
                readonly property real nodeX: 9 + row.depth * root.indent

                y: index * root.rowHeight
                width: root.width
                height: root.rowHeight

                Rectangle {
                    x: line.nodeX + 9
                    width: Math.max(0, parent.width - x - 4)
                    y: 2
                    height: parent.height - 4
                    radius: Theme.rowRadius
                    color: line.selected ? Theme.selected : hover.hovered ? Theme.field : "transparent"
                    border.width: line.selected && root.activeFocus ? 2 : 0
                    border.color: Theme.accent
                }

                Shape {
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        strokeColor: Theme.line
                        strokeWidth: 1.4
                        fillColor: "transparent"
                        PathSvg {
                            path: root.lines(line.row)
                        }
                    }
                }

                // Branch: a circle with + or −. Leaf: a dot.
                Rectangle {
                    readonly property bool branch: line.row.child !== null
                    x: line.nodeX - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: branch ? 13 : 5
                    height: width
                    radius: width / 2
                    color: branch ? Theme.panel : Theme.line
                    border.width: branch ? 1 : 0
                    border.color: Theme.dim

                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -1
                        visible: parent.branch
                        text: line.row.open ? "−" : "+"
                        color: Theme.text
                        font.pixelSize: 11
                    }
                }

                Text {
                    x: line.nodeX + 14
                    width: Math.max(0, parent.width - x - 8)
                    anchors.verticalCenter: parent.verticalCenter
                    text: line.row.label
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.text
                    font.pixelSize: Theme.textSize
                }

                HoverHandler {
                    id: hover
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: mouse => {
                        // All read before taking the focus: the field that loses it
                        // saves, and that may rebuild the rows, this one too.
                        const tree = root;
                        const row = line.row;
                        const marker = Math.abs(mouse.x - line.nodeX) <= 10;
                        // One click opens the branch; on the chosen one, closes it.
                        const open = marker ? !row.open : !(row.open && line.selected);
                        tree.forceActiveFocus();
                        if (!marker || row.child === null)
                            tree.picked(row.id);
                        // Last: opening or closing rebuilds the rows too.
                        if (row.child !== null)
                            tree.toggled(row.id, open);
                    }
                }
            }
        }
    }
}
