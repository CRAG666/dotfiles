pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The current awww wallpaper (wall.set symlink) and a pastel tint lifted from
// its most saturated colour, so the lock and launchers match any wallpaper,
// and the desktop gauges' colours from its hues and the colour behind each.
// The url never changes when wall.set is repointed, so a resident window calls
// refresh() as it opens, and Theme when theme.state is rewritten: the revision
// bumps, and the image reloads, only when the link now points elsewhere.
Singleton {
    id: root
    readonly property string link: Quickshell.env("HOME") + "/.config/awww/wall.set"
    property int revision: 0
    readonly property string source: "file://" + link + (revision ? "?" + revision : "")

    function refresh() {
        target.running = true;
    }

    Process {
        id: target
        property string path: ""
        running: true
        command: ["readlink", "-f", root.link]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.trim();
                if (target.path && path !== target.path)
                    root.revision++;
                target.path = path;
            }
        }
    }

    readonly property color vivid: {
        let best = Qt.hsla(0, 0, 0.8, 1);
        for (const c of palette.colors)
            if (c.hslSaturation > best.hslSaturation)
                best = c;
        return best;
    }
    readonly property color tint: Qt.hsla(Math.max(0, vivid.hslHue), Math.min(vivid.hslSaturation, 0.6), 0.8, 1)

    // The wallpaper's own OKLCH hues, most chromatic first and 20° apart (its
    // near-greys still carry its tint); empty for a grey wallpaper.
    readonly property var hues: {
        const found = [];
        for (let i = 0; i < huePalette.colors.length; i++)
            found.push(oklch(huePalette.colors[i]));
        found.sort((x, y) => y.chroma - x.chroma);
        const picked = [];
        for (let i = 0; i < found.length; i++)
            if (found[i].chroma >= 0.008 && apart(found[i].hue, picked) >= 20)
                picked.push(found[i].hue);
        return picked;
    }

    // The wallpaper colour behind `item`, from Theme.strip, or null. Reading
    // every ancestor's y makes the calling binding follow layout moves.
    function behind(item) {
        let top = item;
        for (let p = item; p; p = p.parent) {
            p.y;
            top = p;
        }
        const strip = Theme.strip;
        if (!strip.length || !top.height)
            return null;
        const y = item.mapToItem(null, 0, item.height / 2).y / top.height;
        return Qt.color(strip[Math.max(0, Math.min(strip.length - 1, Math.floor(y * strip.length)))]);
    }

    // One colour per entry of `backs`, the wallpaper behind each gauge, at eyes'
    // pastel accent lightness for the zone, so contrast stays as eyes measured
    // it. Each gauge takes the hue farthest from what is behind it, at least 45°
    // off it and 40° from the gauges before it: the wallpaper's own hues first,
    // then ones 15° apart around its main hue. The eyes accents without any.
    function gauges(dark, backs) {
        const colors = [];
        if (!hues.length) {
            const eyes = [Theme.blue, Theme.pink, Theme.orange, Theme.teal, Theme.yellow, Theme.green];
            for (let i = 0; i < backs.length; i++)
                colors.push(eyes[i % eyes.length](dark));
            return colors;
        }
        const candidates = hues.slice();
        for (let k = 1; k < 24; k++) {
            const hue = (hues[0] + 15 * k) % 360;
            if (apart(hue, hues) >= 15)
                candidates.push(hue);
        }
        const gaps = [40, 25, 0];
        const taken = [];
        for (let i = 0; i < backs.length; i++) {
            const back = backs[i] ? oklch(backs[i]) : null;
            const backHue = back && back.chroma >= 0.03 ? back.hue : -1;
            let pick = -1;
            for (let g = 0; g < gaps.length && pick < 0; g++) {
                let best = -Infinity;
                for (let j = 0; j < candidates.length; j++) {
                    const hue = candidates[j];
                    if (taken.indexOf(hue) >= 0 || apart(hue, taken) < gaps[g])
                        continue;
                    const away = backHue < 0 ? 180 : angle(hue, backHue);
                    if (away < 45 && gaps[g])
                        continue;
                    const score = (j < hues.length ? 360 : 0) + (backHue < 0 ? -j : away);
                    if (score > best) {
                        best = score;
                        pick = j;
                    }
                }
            }
            taken.push(candidates[pick]);
            colors.push(tone(candidates[pick], dark));
        }
        return colors;
    }

    function tone(hue, dark) {
        const radians = hue * Math.PI / 180;
        for (let chroma = dark ? 0.085 : 0.1; ; chroma -= 0.005) {
            const rgb = srgb(dark ? 0.85 : 0.37, chroma * Math.cos(radians), chroma * Math.sin(radians));
            if (rgb)
                return Qt.rgba(rgb[0], rgb[1], rgb[2], 1);
        }
    }

    function angle(x, y) {
        const d = Math.abs(x - y) % 360;
        return Math.min(d, 360 - d);
    }

    function apart(hue, list) {
        let min = 180;
        for (let i = 0; i < list.length; i++)
            min = Math.min(min, angle(hue, list[i]));
        return min;
    }

    function oklch(color) {
        function linear(x) {
            return x <= 0.04045 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4);
        }
        const r = linear(color.r), g = linear(color.g), b = linear(color.b);
        const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
        const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
        const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
        const a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
        const bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
        return { chroma: Math.hypot(a, bb), hue: (Math.atan2(bb, a) * 180 / Math.PI + 360) % 360 };
    }

    // OKLab → sRGB, null when out of gamut
    function srgb(L, a, b) {
        const l = Math.pow(L + 0.3963377774 * a + 0.2158037573 * b, 3);
        const m = Math.pow(L - 0.1055613458 * a - 0.0638541728 * b, 3);
        const s = Math.pow(L - 0.0894841775 * a - 1.2914855480 * b, 3);
        const rgb = [
            4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
            -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
            -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
        ];
        for (let i = 0; i < 3; i++) {
            if (rgb[i] < -1e-4 || rgb[i] > 1 + 1e-4)
                return null;
            const x = Math.min(Math.max(rgb[i], 0), 1);
            rgb[i] = x <= 0.0031308 ? 12.92 * x : 1.055 * Math.pow(x, 1 / 2.4) - 0.055;
        }
        return rgb;
    }

    ColorQuantizer {
        id: palette
        source: root.source
        depth: 3
        rescaleSize: 64
    }

    ColorQuantizer {
        id: huePalette
        source: root.source
        depth: 5
        rescaleSize: 64
    }
}
