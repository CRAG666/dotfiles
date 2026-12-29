pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// eyes palette + fonts. Each widget zone (date / player / system) gets its own
// light/dark variant, chosen from the wallpaper brightness behind it. newm's
// wallpaper.lua writes `date=`/`player=`/`system=` (light|dark) into
// theme.state, which FileView watches live, plus `strip=`: the mean colours of
// the wallpaper's left edge, top to bottom, behind the gauges, `wall=`: the
// image wall.set points to, and `thumb=`: a small copy of it (see Wallpaper).
// Colours are functions of a `dark` bool so each widget can resolve its own
// palette.
Singleton {
    id: root

    // a binding on the file's text, which blocks until loaded, so the first
    // read already has it; a missing file reads as "", all dark
    readonly property var parsed: parseState(stateFile.text())
    readonly property bool dateDark: parsed.dateDark
    readonly property bool playerDark: parsed.playerDark
    readonly property bool systemDark: parsed.systemDark
    readonly property var strip: parsed.strip
    readonly property string wall: parsed.wall
    readonly property string thumb: parsed.thumb

    FileView {
        id: stateFile
        path: Quickshell.env("HOME") + "/.config/quickshell/theme.state"
        watchChanges: true
        blockLoading: true
        // rewritten after each wallpaper change, so the gauges take its hues
        onFileChanged: reload()
    }

    // global light/dark mode chosen by eyes-theme (drives the rofi-style menus)
    property bool eyesDark: false

    FileView {
        path: Quickshell.env("HOME") + "/.config/eyes/mode"
        watchChanges: true
        blockLoading: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.eyesDark = text().trim() === "dark"
    }

    function parseState(t) {
        function zone(key) {
            const m = t.match(new RegExp(key + "\\s*=\\s*(\\w+)"));
            return m ? (m[1].toLowerCase() !== "light") : true;
        }
        function path(key) {
            const m = t.match(new RegExp("^" + key + "=(.+)$", "m"));
            return m ? m[1] : "";
        }
        const m = t.match(/strip\s*=\s*([#0-9a-fA-F,]+)/);
        return {
            dateDark: zone("date"),
            playerDark: zone("player"),
            systemDark: zone("system"),
            strip: m ? m[1].split(",") : [],
            wall: path("wall"),
            thumb: path("thumb")
        };
    }

    // palette: each colour is a function of `d` (dark?) → eyes-dark : eyes-light
    function fg(d)     { return d ? "#e4e0cc" : "#1b201a"; }
    function muted(d)  { return d ? "#bcbab2" : "#3a4838"; }
    function blue(d)   { return d ? "#a2cdf7" : "#003567"; }
    function teal(d)   { return d ? "#95ded1" : "#003d35"; }
    function green(d)  { return d ? "#bfe6a1" : "#193e00"; }
    function pink(d)   { return d ? "#efb7db" : "#5e134c"; }
    function orange(d) { return d ? "#ffbab1" : "#630005"; }
    function yellow(d) { return d ? "#f1de95" : "#423500"; }
    function line(d)   { return d ? Qt.rgba(0.89, 0.88, 0.80, 0.65) : Qt.rgba(0.10, 0.13, 0.10, 0.55); }
    function track(d)  { return d ? Qt.rgba(0.89, 0.88, 0.80, 0.25) : Qt.rgba(0.10, 0.13, 0.10, 0.22); }
    function shadow(d) { return d ? "#000000" : "#eef2ea"; }
    function bg(d)     { return d ? "#192019" : "#cfe8cc"; }
    function bgAlt(d)  { return d ? "#2c372c" : "#e2f2e0"; }

    // selection colours, one picked at random per menu like rofi/colors/eyes*.txt
    function accents(d) {
        return d
            ? ["#ffbab1", "#f7bc95", "#f4cb94", "#f1de95", "#bfe6a1", "#96d4a6", "#95ded1", "#96d4e2", "#a2cdf7", "#a8d7f0", "#d5c9fc", "#efb7db", "#b1bead", "#667366"]
            : ["#630005", "#5c2400", "#532c00", "#423500", "#193e00", "#003d1b", "#003d35", "#003b49", "#003567", "#00314e", "#3f206c", "#5e134c", "#2e3a2a", "#85a183"];
    }

    // nvim's eyes palette (config/nvim/colors/eyes.lua), whole and by name, for
    // the macOS Sequoia popups (Spotlight, notifications, the HUD, the auth sheet)
    readonly property var eyes: eyesDark ? ({
        bg0: "#192019",
        bg1: "#1f271f",
        bg2: "#252f25",
        bg3: "#2c372c",
        bg4: "#3a463a",
        bg5: "#667366",
        fg0: "#e4e0cc",
        fg1: "#d0d4be",
        fg2: "#bbc7b0",
        green0: "#bfe6a1",
        green1: "#96d4a6",
        green2: "#c3c799",
        teal: "#95ded1",
        blue0: "#a2cdf7",
        blue1: "#a8d7f0",
        violet: "#d5c9fc",
        aqua: "#96d4e2",
        orange0: "#f7bc95",
        orange1: "#f4cb94",
        red: "#ffbab1",
        yellow: "#f1de95",
        pink: "#efb7db",
        ash: "#a6c1a8",
        gray0: "#b1bead",
        gray1: "#bcbab2",
        gray2: "#b0beae",
        winterGreen: "#253525",
        winterBlue: "#223243",
        winterRed: "#442928",
        winterYellow: "#3b3520"
    }) : ({
        bg0: "#cfe8cc",
        bg1: "#cae5c8",
        bg2: "#c6e2c4",
        bg3: "#e2f2e0",
        bg4: "#abc9a8",
        bg5: "#85a183",
        fg0: "#1b201a",
        fg1: "#202b1e",
        fg2: "#283b26",
        green0: "#193e00",
        green1: "#003d1b",
        green2: "#333a12",
        teal: "#003d35",
        blue0: "#003567",
        blue1: "#00314e",
        violet: "#3f206c",
        aqua: "#003b49",
        orange0: "#5c2400",
        orange1: "#532c00",
        red: "#630005",
        yellow: "#423500",
        pink: "#5e134c",
        ash: "#293b29",
        gray0: "#2e3a2a",
        gray1: "#38372f",
        gray2: "#293426",
        winterGreen: "#b6e6b3",
        winterBlue: "#bbe0f2",
        winterRed: "#fbd0cb",
        winterYellow: "#e4dcab"
    })

    // their roles, as nvim gives them to its floats: the Pmenu bg3 under a
    // FloatBorder bg5 edge, so they stand off the bg0 terminals; blue0, eyes'
    // Title and url colour, as macOS's accent, which also marks the selection in
    // light mode, as macOS's does (the dark one keeps eyes' bg5)
    readonly property color ink: eyes.fg0
    readonly property color inkSoft: eyesDark ? eyes.fg2 : eyes.gray2
    readonly property color glass: Qt.alpha(eyes.bg3, 0.9)
    // Spotlight's, as the terminals: bg0, as translucent as newm draws them
    readonly property color sheet: Qt.alpha(eyes.bg0, 0.88)
    readonly property color sheetFill: eyesDark ? eyes.bg4 : Qt.alpha(eyes.bg4, 0.5)
    readonly property color border: eyes.bg5
    readonly property color hairline: eyes.bg4
    readonly property color fill: eyesDark ? eyes.bg4 : eyes.bg1
    readonly property color selection: eyesDark ? eyes.bg5 : eyes.blue0
    readonly property color selectionText: eyesDark ? eyes.fg0 : eyes.bg0
    readonly property color accent: eyes.blue0
    readonly property color accentText: eyes.bg0
    readonly property color alert: eyes.red

    readonly property string sans: "SFProDisplay Nerd Font Propo"
    readonly property string mono: "SFMono Nerd Font Mono"
    readonly property string cursive: "Inspiration"
    readonly property string menu: "SFProDisplay Nerd Font Propo"
    readonly property string menuText: "SFProText Nerd Font Propo"
}
