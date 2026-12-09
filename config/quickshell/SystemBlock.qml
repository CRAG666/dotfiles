import QtQuick

// System panel: circular CPU / RAM / TEMP / NET gauges + uptime.
Column {
    id: root
    layer.enabled: true
    layer.effect: Halo {
        dark: root.dark
    }
    property real u: 1
    property bool dark: Theme.systemDark
    property var colors
    readonly property var backs: [Wallpaper.behind(cpu), Wallpaper.behind(ram), Wallpaper.behind(temp), Wallpaper.behind(net)]
    spacing: 22 * u

    CircleStat {
        id: cpu
        anchors.horizontalCenter: parent.horizontalCenter
        u: root.u; dark: root.dark
        label: "CPU"
        value: SysInfo.cpu
        ringColor: root.colors[0]
    }
    CircleStat {
        id: ram
        anchors.horizontalCenter: parent.horizontalCenter
        u: root.u; dark: root.dark
        label: "RAM"
        value: SysInfo.ram
        subText: SysInfo.ramshort
        ringColor: root.colors[1]
    }
    CircleStat {
        id: temp
        anchors.horizontalCenter: parent.horizontalCenter
        u: root.u; dark: root.dark
        label: "TEMP"
        value: SysInfo.temp
        centerText: Math.round(SysInfo.temp) + "°"
        ringColor: root.colors[2]
    }
    CircleStat {
        id: net
        anchors.horizontalCenter: parent.horizontalCenter
        u: root.u; dark: root.dark
        label: "NET"
        value: SysInfo.netpct                       // arc = total throughput activity
        centerText: "↓" + SysInfo.netdown      // ↓ download
        subText: "↑" + SysInfo.netup           // ↑ upload
        mono: true
        ringColor: root.colors[3]
    }

    // uptime
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 8 * u
        WText { anchors.verticalCenter: parent.verticalCenter; dark: root.dark; text: ""; font.family: Theme.mono; font.pixelSize: 16 * root.u; color: Theme.yellow(root.dark) }
        WText { anchors.verticalCenter: parent.verticalCenter; dark: root.dark; text: SysInfo.uptime; font.pixelSize: 14 * root.u }
    }
}
