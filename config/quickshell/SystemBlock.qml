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
    // as wide as the widest uptime it shows in practice, so its text changing
    // width neither resizes the layer and its halo nor shifts the gauges
    width: Math.max(implicitWidth, uptimeGlyph.implicitWidth + uptime.spacing + widestUptime.advanceWidth)

    TextMetrics {
        id: widestUptime
        font: uptimeText.font
        text: "9 days, 20 hours, 49 minutes"
    }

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
        id: uptime
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 8 * u
        WText { id: uptimeGlyph; anchors.verticalCenter: parent.verticalCenter; dark: root.dark; text: ""; font.family: Theme.mono; font.pixelSize: 16 * root.u; color: Theme.yellow(root.dark) }
        WText { id: uptimeText; anchors.verticalCenter: parent.verticalCenter; dark: root.dark; text: SysInfo.uptime; font.pixelSize: 14 * root.u }
    }
}
