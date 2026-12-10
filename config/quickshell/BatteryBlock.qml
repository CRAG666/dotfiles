import QtQuick

// Battery gauge: circular charge ring with status and time remaining.
Column {
    id: root
    layer.enabled: true
    layer.effect: Halo {
        dark: root.dark
    }
    property real u: 1
    property bool dark: Theme.systemDark
    property var colors
    readonly property var backs: [Wallpaper.behind(bat)]
    spacing: 18 * u
    visible: SysInfo.batPresent
    // as wide as its widest status, so a new one never resizes the layer and
    // its halo or shifts the gauge
    width: Math.max(implicitWidth, widestStatus.advanceWidth)

    TextMetrics {
        id: widestStatus
        font: status.font
        text: "NOT CHARGING"
    }

    CircleStat {
        id: bat
        anchors.horizontalCenter: parent.horizontalCenter
        u: root.u; dark: root.dark
        label: "BAT"
        value: SysInfo.batPct
        centerText: Math.round(SysInfo.batPct) + "%"
        subText: SysInfo.batTime
        ringColor: SysInfo.batPct <= 15 && SysInfo.batStatus !== "Charging" ? Theme.orange(root.dark) : root.colors[0]
    }

    // status label
    WText {
        id: status
        anchors.horizontalCenter: parent.horizontalCenter
        dark: root.dark
        text: SysInfo.batStatus.toUpperCase()
        color: Theme.muted(root.dark)
        font.pixelSize: 14 * root.u
        font.letterSpacing: 3 * root.u
    }
}
