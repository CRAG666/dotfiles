//@ pragma IconTheme Macjaro
// every window's depth buffer took as much GPU memory as another frame
//@ pragma Env QSG_NO_DEPTH_BUFFER = 1
import Quickshell
import Quickshell.Wayland
import QtQuick
import qs.notifications
import qs.osd
import qs.auth
import qs.spotlight

// The desktop's widgets, per monitor: transparent, click-through surfaces on the
// bottom layer (above the wallpaper, behind every window — conky-like), scaled
// by `u = screen height / 1440` so the layout adapts to any resolution. Each has
// one only as large as itself: a surface is redrawn whole by the compositor,
// with the windows blurring it, and the gauges change every 2 s.
ShellRoot {
    Notifications {}
    Osd {}
    Auth {}
    BatteryWarnings {}
    Privacy {}
    // in this process: one of its own kept ~120 MB more
    Spotlight {}

    // hidden, the player's is 1×1, as Spotlight's
    component Widgets: PanelWindow {
        readonly property real u: screen.height / 1440
        // room for the halo
        readonly property int margin: 32
        color: "transparent"

        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "qs-desktop-widgets"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        // empty input region → fully click-through
        mask: Region {}
    }

    Variants {
        model: Quickshell.screens

        Scope {
            id: desktop
            required property var modelData

            Widgets {
                id: top
                screen: desktop.modelData
                anchors.top: true
                implicitWidth: 2 * Math.round(500 * u)
                implicitHeight: Math.ceil(date.y + date.height) + margin

                DateBlock {
                    id: date
                    u: top.u
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 64 * u
                }
            }

            Widgets {
                id: bottom
                screen: desktop.modelData
                anchors.bottom: true
                margins.bottom: Math.floor(150 * u) - margin
                implicitWidth: player.playing ? screen.width : 1
                implicitHeight: player.playing ? Math.ceil(player.height) + 2 * margin : 1

                PlayerBlock {
                    id: player
                    u: bottom.u
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 150 * u - bottom.margins.bottom
                }
            }

            // as tall as the screen: the gauges take their colours from the wallpaper behind them
            Widgets {
                id: left
                screen: desktop.modelData
                anchors.top: true
                anchors.bottom: true
                anchors.left: true
                implicitWidth: Math.ceil(gauges.x + gauges.width) + margin

                Column {
                    id: gauges
                    readonly property real u: left.u
                    readonly property var colors: Wallpaper.gauges(Theme.systemDark, systemBlock.backs.concat(batteryBlock.backs))
                    x: 48 * u
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 22 * u

                    SystemBlock { id: systemBlock; u: gauges.u; colors: gauges.colors }
                    BatteryBlock { id: batteryBlock; anchors.horizontalCenter: parent.horizontalCenter; u: gauges.u; colors: gauges.colors.slice(systemBlock.backs.length) }
                }
            }
        }
    }
}
