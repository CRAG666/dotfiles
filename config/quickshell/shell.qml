//@ pragma IconTheme Macjaro
import Quickshell
import Quickshell.Wayland
import QtQuick
import qs.notifications
import qs.osd
import qs.auth
import qs.spotlight

// One fullscreen, transparent, click-through surface per monitor, pinned to
// the bottom layer (above the wallpaper, behind every window — conky-like).
// Widgets are
// anchored inside and scale with `u = screen height / 1440`, so the layout
// adapts to any resolution.
ShellRoot {
    Notifications {}
    Osd {}
    Auth {}
    BatteryWarnings {}
    Privacy {}
    // in this process: one of its own kept ~120 MB more
    Spotlight {}

    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData
            color: "transparent"

            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "qs-desktop-widgets"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            // empty input region → fully click-through
            mask: Region {}

            Item {
                anchors.fill: parent
                property real u: height / 1440

                DateBlock {
                    u: parent.u
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 64 * parent.u
                }

                PlayerBlock {
                    u: parent.u
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 150 * parent.u
                }

                Column {
                    id: gauges
                    property real u: parent.u
                    readonly property var colors: Wallpaper.gauges(Theme.systemDark, systemBlock.backs.concat(batteryBlock.backs))
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 48 * parent.u
                    spacing: 22 * parent.u

                    SystemBlock { id: systemBlock; u: parent.u; colors: gauges.colors }
                    BatteryBlock { id: batteryBlock; anchors.horizontalCenter: parent.horizontalCenter; u: parent.u; colors: gauges.colors.slice(systemBlock.backs.length) }
                }
            }
        }
    }
}
