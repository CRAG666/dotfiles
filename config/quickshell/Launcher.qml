import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import qs.spotlight as Spotlight

// Fullscreen app launcher (rofi `launcher`): the desktop, dimmed and blurred by
// the compositor, with a search pill over an 8×4 grid of apps. Arrows/Tab move, Enter or
// click launches; Esc or a click on empty space closes. It stays resident and
// hidden, as Spotlight does, so opening only grows a ready window:
// `spotlight.sh launcher` toggles it.
FocusedPanel {
    id: win
    // the screen's height: hidden, the window is 1×1
    readonly property real u: screen.height / 1440
    // the best `depth` apps, ordered: the pages in sight and more, grown as the
    // selection or the scrolling nears their end. Growing re-sorts what the
    // query found without matching it again, and another query starts again
    // from a page
    readonly property int page: 64
    property real grown: page
    property string grownFor: ""
    readonly property real depth: grownFor === search.text ? grown : page
    readonly property var found: Apps.matching(search.text)
    readonly property var apps: Apps.first(found, depth)
    // the apps appModel holds, and the query they answer
    property var shownApps: []
    property string listedQuery: ""
    function relist() {
        Spotlight.Spot.relist(appModel, shownApps, apps, app => app.id);
        shownApps = apps;
        if (listedQuery !== search.text) {
            listedQuery = search.text;
            grid.currentIndex = 0;
        }
    }

    // a page more once `index` nears the end of the apps ordered so far
    function reach(index) {
        if (apps.more && index >= apps.length - 2 * grid.columns)
            grow(Math.max(depth, index + page));
    }

    function grow(to) {
        grown = to;
        grownFor = search.text;
    }

    // keys that wrap from the first app to the last order them all first
    function orderAll() {
        if (apps.more)
            grow(Infinity);
    }
    onAppsChanged: relist()
    Component.onCompleted: relist()

    property bool shown: false

    function toggle() {
        if (shown)
            close();
        else
            open();
    }

    function open() {
        follow();
        shown = true;
        search.forceActiveFocus();
    }

    function close() {
        shown = false;
        search.text = "";
        grid.currentIndex = 0;
    }

    // whole pixels keep text and icons on the pixel grid, so they stay sharp
    function px(value) {
        return Math.round(value * u);
    }

    function launch(app) {
        Apps.launch(app);
        close();
    }

    // hidden, it sits in the background layer with no keyboard focus and no
    // input region, draws nothing and is 1×1 (see Spotlight's anchors); growing
    // back delays its first frame to the next refresh
    color: "transparent"
    WlrLayershell.layer: shown ? WlrLayer.Overlay : WlrLayer.Background
    WlrLayershell.namespace: "qs-launcher"
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: shown ? null : noInput
    BackgroundEffect.blurRegion: shown ? blurred : null
    exclusionMode: ExclusionMode.Ignore
    anchors {
        top: true
        bottom: shown
        left: true
        right: shown
    }
    implicitWidth: 1
    implicitHeight: 1

    // the halo is a separate layer behind the text, so the glyphs themselves
    // are drawn natively instead of being resampled from a texture
    component Label: Item {
        property alias text: label.text
        property alias color: label.color
        property alias font: label.font
        property alias elide: label.elide
        property alias horizontalAlignment: label.horizontalAlignment
        implicitWidth: label.implicitWidth
        implicitHeight: label.implicitHeight

        MultiEffect {
            anchors.fill: label
            source: label
            shadowEnabled: true
            shadowColor: "black"
            shadowOpacity: 0.6
            shadowBlur: 0.5
            blurMax: 24
        }
        Text {
            id: label
            width: parent.width
            color: Theme.fg(true)
            font.family: Theme.menu
            font.weight: Font.DemiBold
            renderType: Text.NativeRendering
        }
    }

    Region {
        id: noInput
    }

    Region {
        id: blurred
        item: win.contentItem
    }

    MouseArea {
        anchors.fill: parent
        visible: win.shown
        onClicked: win.close()
    }

    // animated in only: Behaviors would keep drawing frames after it is hidden
    Item {
        id: content
        anchors.fill: parent
        visible: win.shown
        opacity: 0
        scale: 1.04
        states: State {
            name: "shown"
            when: win.shown
            PropertyChanges {
                content.opacity: 1
                content.scale: 1
            }
        }
        transitions: Transition {
            to: "shown"
            NumberAnimation { property: "opacity"; duration: 350; easing.type: Easing.OutCubic }
            NumberAnimation { property: "scale"; duration: 450; easing.type: Easing.OutCubic }
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.5)
        }

        Rectangle {
            id: pill
            width: win.px(680)
            height: win.px(72)
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: win.px(110)
            radius: height / 2
            color: Qt.alpha(Wallpaper.tint, 0.14)
            border.width: Math.max(1, win.px(2))
            border.color: search.text !== "" ? Wallpaper.tint : Qt.alpha(Wallpaper.tint, 0.45)
            Behavior on border.color {
                enabled: win.shown
                ColorAnimation { duration: 200 }
            }

            Label {
                id: searchIcon
                anchors.left: parent.left
                anchors.leftMargin: win.px(30)
                anchors.verticalCenter: parent.verticalCenter
                text: "\uf002"
                color: Wallpaper.tint
                font.pixelSize: win.px(26)
            }

            Label {
                anchors.left: search.left
                anchors.verticalCenter: parent.verticalCenter
                visible: search.text === ""
                text: "Search apps"
                color: Qt.alpha(Theme.fg(true), 0.65)
                font.pixelSize: win.px(26)
            }

            TextInput {
                id: search
                anchors.left: searchIcon.right
                anchors.leftMargin: win.px(18)
                anchors.right: parent.right
                anchors.rightMargin: win.px(30)
                anchors.verticalCenter: parent.verticalCenter
                focus: true
                clip: true
                color: Theme.fg(true)
                selectionColor: Qt.alpha(Wallpaper.tint, 0.5)
                font.family: Theme.menu
                font.weight: Font.DemiBold
                font.pixelSize: win.px(26)
                renderType: Text.NativeRendering
                onAccepted: if (grid.count) win.launch(win.apps[grid.currentIndex])

                Keys.onPressed: event => {
                    const page = grid.columns * grid.rows;
                    switch (event.key) {
                    case Qt.Key_Escape:
                        win.close();
                        break;
                    case Qt.Key_Left:
                        if (grid.currentIndex === 0)
                            win.orderAll();
                        grid.moveCurrentIndexLeft();
                        break;
                    case Qt.Key_Right:
                        grid.moveCurrentIndexRight();
                        break;
                    case Qt.Key_Up:
                        if (grid.currentIndex < grid.columns)
                            win.orderAll();
                        grid.moveCurrentIndexUp();
                        break;
                    case Qt.Key_Down:
                        grid.moveCurrentIndexDown();
                        break;
                    case Qt.Key_Tab:
                        if (grid.count)
                            grid.currentIndex = (grid.currentIndex + 1) % grid.count;
                        break;
                    case Qt.Key_Backtab:
                        if (grid.currentIndex === 0)
                            win.orderAll();
                        if (grid.count)
                            grid.currentIndex = (grid.currentIndex - 1 + grid.count) % grid.count;
                        break;
                    case Qt.Key_PageUp:
                        grid.currentIndex = Math.max(0, grid.currentIndex - page);
                        break;
                    case Qt.Key_PageDown:
                        grid.currentIndex = Math.min(grid.count - 1, grid.currentIndex + page);
                        break;
                    default:
                        return;
                    }
                    event.accepted = true;
                }
            }
        }

        GridView {
            id: grid
            readonly property int columns: 8
            readonly property int rows: 4
            anchors.top: pill.bottom
            anchors.topMargin: win.px(60)
            anchors.horizontalCenter: parent.horizontalCenter
            cellWidth: win.px(220)
            cellHeight: win.px(240)
            width: columns * cellWidth
            height: rows * cellHeight
            clip: true
            keyNavigationWraps: true
            model: ScriptModel {
                id: appModel
            }
            reuseItems: true
            onCurrentIndexChanged: win.reach(currentIndex)
            onAtYEndChanged: if (atYEnd) win.reach(count - 1)
            highlightMoveDuration: 120
            highlight: Rectangle {
                radius: win.px(28)
                color: Qt.alpha(Wallpaper.tint, 0.3)
                border.width: 1
                border.color: Qt.alpha(Wallpaper.tint, 0.7)
            }

            delegate: Item {
                id: tile
                required property var modelData
                required property int index
                width: grid.cellWidth
                height: grid.cellHeight

                Column {
                    x: Math.round((parent.width - width) / 2)
                    y: Math.round((parent.height - height) / 2)
                    width: parent.width - win.px(24)
                    spacing: win.px(18)

                    Image {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: win.px(128)
                        height: width
                        sourceSize: Qt.size(width, height)
                        source: Quickshell.iconPath(tile.modelData.icon, "application-x-executable")
                        asynchronous: true
                    }
                    Label {
                        width: parent.width
                        text: tile.modelData.name
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        font.pixelSize: win.px(24)
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: grid.currentIndex = tile.index
                    onClicked: win.launch(tile.modelData)
                }
            }

            Label {
                anchors.centerIn: parent
                visible: grid.count === 0
                text: "No matches"
                color: Qt.alpha(Theme.fg(true), 0.65)
                font.pixelSize: win.px(26)
            }
        }
    }
}
