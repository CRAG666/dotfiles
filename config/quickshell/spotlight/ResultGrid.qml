import Quickshell
import QtQuick
import qs

// The results as Raycast's grid (emoji): square cells, `columns` to a row,
// under section headers with their count; the selected cell is outlined. Rows
// of cells are the list's model, so it stays virtual over thousands of emoji
Item {
    id: root
    property var host
    readonly property int columns: 8
    readonly property real gap: Spot.px(10)
    readonly property real cell: Math.floor((width - (columns - 1) * gap) / columns)

    // `rows`: { section, count (on a section's first row), first, cells: [result
    // index] }; none while the list shows the results, so no keystroke builds
    // hidden cells. One pass over locals: each read of a QML property is a
    // lookup of its own
    readonly property var layout: {
        const results = host.results;
        const built = [];
        // result index → its row, so moving through the grid scans no rows
        const at = [];
        if (!results.grid)
            return { rows: built, rowAt: at };
        const width = columns;
        const counts = Object.create(null);
        const opening = [];
        let last = null;
        for (let index = 0; index < results.length; index++) {
            const section = results[index].section;
            counts[section] = (counts[section] ?? 0) + 1;
            if (last && last.section === section && last.cells.length < width) {
                last.cells.push(index);
            } else {
                const opens = !last || last.section !== section;
                last = { section, count: 0, first: index, cells: [index] };
                built.push(last);
                if (opens)
                    opening.push(last);
            }
            at.push(built.length - 1);
        }
        for (let index = 0; index < opening.length; index++)
            opening[index].count = counts[opening[index].section];
        return { rows: built, rowAt: at };
    }
    readonly property var rows: layout.rows
    onRowsChanged: list.relist()

    function rowOf(index) {
        return layout.rowAt[index] ?? -1;
    }

    function reveal(index) {
        list.positionViewAtIndex(Math.max(0, rowOf(index)), ListView.Contain);
    }

    // the cell above or below, in the same column or the row's last
    function stepRow(delta) {
        const at = rowOf(host.current);
        if (at < 0)
            return;
        const target = rows[Math.max(0, Math.min(rows.length - 1, at + delta))];
        host.pick(target.first + Math.min(host.current - rows[at].first, target.cells.length - 1));
    }

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: 0
        reuseItems: true
        // rows are known by their first result, so a keystroke updates them in place
        // instead of remaking every row
        model: ScriptModel {
            id: gridRows
            objectProp: "first"
        }
        // the rows gridRows holds
        property var shown: []
        function relist() {
            Spot.relist(gridRows, shown, root.rows, row => row.first);
            shown = root.rows;
        }
        Component.onCompleted: relist()

        delegate: Column {
            id: gridRow
            required property var modelData
            required property int index
            width: ListView.view.width
            bottomPadding: root.gap

            Row {
                visible: gridRow.modelData.count > 0
                leftPadding: Spot.px(4)
                topPadding: gridRow.index ? Spot.px(8) : Spot.px(4)
                bottomPadding: Spot.px(8)
                spacing: Spot.px(10)

                Label {
                    text: gridRow.modelData.section
                    color: Theme.inkSoft
                    font.pixelSize: Spot.px(14)
                    font.weight: Font.DemiBold
                }
                Label {
                    text: gridRow.modelData.count
                    color: Theme.inkSoft
                    font.pixelSize: Spot.px(14)
                }
            }

            Row {
                spacing: root.gap

                Repeater {
                    // a count, as a row's cells are consecutive results
                    model: gridRow.modelData.cells.length

                    Rectangle {
                        id: cell
                        required property int index
                        readonly property int at: gridRow.modelData.first + index
                        readonly property var item: root.host.results[at]
                        readonly property bool isCurrent: at === root.host.current
                        width: root.cell
                        height: root.cell
                        radius: Spot.px(10)
                        color: cellMouse.containsMouse ? Theme.hairline : Theme.sheetFill
                        border.width: isCurrent ? Spot.px(2) : 0
                        border.color: Theme.ink

                        Label {
                            anchors.centerIn: parent
                            text: cell.item?.glyph ?? ""
                            font.family: "Noto Color Emoji"
                            font.pixelSize: Math.max(Spot.px(12), Math.round(root.cell * 0.4))
                        }
                        MouseArea {
                            id: cellMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: root.host.pick(cell.at)
                            onDoubleClicked: root.host.activate(cell.item, { ctrl: false, shift: false })
                        }
                    }
                }
            }
        }
    }
}
