import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import QtQuick
import "js/search.js" as Search

// Quick system toggles: Wi-Fi and Bluetooth (rfkill), the default audio output
// and input, muting the microphone (PipeWire, through osd/vol so the mic-mute
// LED follows) and the brightness of the laptop and external screens
// (brightness.sh), and the output volume. "brightness 40" or "volume 40" sets
// 40% at once; "Set Brightness" or "Set Volume" asks. The power profile
// (power-profiles-daemon, through UPower) and the night light: wlsunset warms
// the screens to 5500 K from 21:00 to 07:30 (Automatic) or all the time (On).
Scope {
    id: root
    property var host
    readonly property string brightnessScript: Spot.home + "/.config/scroll/brightness.sh"
    readonly property var radios: [
        { type: "wlan", title: "Wi-Fi", words: "wifi wireless network internet", icon: "network-wireless-secure-signal-excellent" },
        { type: "bluetooth", title: "Bluetooth", words: "bt", icon: "bluetooth" }
    ]
    // the audio devices, a new list only when one comes or goes: a stream
    // starting or stopping changes Pipewire's nodes too, and a new list would
    // make the search of everything compute again while typing
    property var sinks: []
    property var sources: []
    readonly property var sinkNodes: Pipewire.nodes.values.filter(node => node.isSink && !node.isStream && node.audio)
    readonly property var sourceNodes: Pipewire.nodes.values.filter(node => !node.isSink && !node.isStream && node.audio)
    onSinkNodesChanged: if (!same(sinks, sinkNodes)) sinks = sinkNodes
    onSourceNodesChanged: if (!same(sources, sourceNodes)) sources = sourceNodes
    Component.onCompleted: {
        sinks = sinkNodes;
        sources = sourceNodes;
    }
    readonly property string volScript: Spot.home + "/.config/quickshell/osd/vol"
    readonly property var levels: [
        { name: "Brightness", words: "set brightness screen display backlight", icon: "brightnesssettings", now: () => state.items.backlight.length ? state.items.backlight[0] : "", set: level => setBrightness(level) },
        { name: "Volume", words: "set volume sound audio output speakers", icon: "audio-volume-high", now: () => Pipewire.defaultAudioSink?.audio ? Math.round(Pipewire.defaultAudioSink.audio.volume * 100) + "%" : "", set: level => setVolume(level) }
    ]

    readonly property var profiles: [
        { profile: PowerProfile.PowerSaver, title: "Power Saver", icon: "preferences-system-power" },
        { profile: PowerProfile.Balanced, title: "Balanced", icon: "preferences-system-power-management" },
        { profile: PowerProfile.Performance, title: "Performance", icon: "preferences-system-performance" }
    ]
    // wlsunset's arguments per mode; On makes day as warm as night
    readonly property var nightModes: [
        { mode: "auto", title: "Automatic", args: ["-S", "07:30", "-s", "21:00", "-t", "5500"] },
        { mode: "on", title: "On", args: ["-S", "07:30", "-s", "21:00", "-t", "5500", "-T", "5501"] },
        { mode: "off", title: "Off", args: [] }
    ]

    function load() {
        state.load();
    }

    function same(list, other) {
        if (list.length !== other.length)
            return false;
        for (let index = 0; index < list.length; index++)
            if (list[index] !== other[index])
                return false;
        return true;
    }

    // the toggles as items, each with the text it is found by folded once and
    // made again only when what its title or hint shows changes, so a
    // keystroke only matches them; the levels depend on the typed number
    readonly property var radioList: radios
        .filter(radio => radio.type in state.items.rfkill)
        .map(radio => {
            const on = state.items.rfkill[radio.type];
            return { key: "radio:" + radio.type, kind: "radio", store: root, radio, on, title: `Turn ${radio.title} ${on ? "Off" : "On"}`, hint: on ? "On" : "Off", icon: radio.icon, text: Search.fold(`toggle turn ${radio.title} ${radio.words}`) };
        })
    readonly property var sinkList: sinks.map(node => ({ key: "sink:" + node.name, kind: "sink", store: root, node, title: "Audio Output: " + (node.nickname || node.description), hint: node === Pipewire.defaultAudioSink ? "Current" : "", icon: "audio-speakers", text: Search.fold(`audio output sound speakers headphones ${node.description}`) }))
    readonly property var sourceList: sources.map(node => ({ key: "source:" + node.name, kind: "source", store: root, node, title: "Audio Input: " + (node.nickname || node.description), hint: node === Pipewire.defaultAudioSource ? "Current" : "", icon: "audio-input-microphone", text: Search.fold(`audio input microphone mic ${node.description}`) }))
    readonly property var muteList: [
        { node: Pipewire.defaultAudioSink, name: "Audio Output", words: "mute unmute sound audio output volume speakers", volArg: "mute", icons: ["audio-volume-muted", "audio-volume-high"] },
        { node: Pipewire.defaultAudioSource, name: "Microphone", words: "mute unmute microphone mic", volArg: "mic", icons: ["mic-off", "audio-input-microphone"] }
    ]
        .filter(device => device.node?.audio)
        .map(device => {
            const muted = device.node.audio.muted;
            return { key: "mute:" + device.volArg, kind: "mute", store: root, device, title: `${muted ? "Unmute" : "Mute"} ${device.name}`, hint: muted ? "Muted" : "On", icon: device.icons[muted ? 0 : 1], text: Search.fold(device.words) };
        })
    readonly property var profileList: profiles
        .filter(entry => entry.profile !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)
        .map(entry => ({ key: "profile:" + entry.title, kind: "profile", store: root, entry, title: "Power Profile: " + entry.title, hint: entry.profile === PowerProfiles.profile ? "Current" : "", icon: entry.icon, text: Search.fold(`power profile mode energy battery ${entry.title}`) }))
    readonly property var nightList: nightModes.map(entry => ({ key: "night:" + entry.mode, kind: "night", store: root, entry, title: "Night Light: " + entry.title, hint: entry.mode === state.items.nightLight ? "Current" : "", icon: entry.mode === "off" ? "redshift-status-off" : "redshift-status-on", text: Search.fold(`night light shift warm screen color temperature blue ${entry.title}`) }))

    function items(tokens) {
        const matching = (list, name) => Search.matching(list, name, item => item.text, tokens);
        return matching(radioList, "radios").concat(matching(muteList, "mute"), matching(sinkList, "sinks"), matching(sourceList, "sources"), levelItems(tokens), profileItems(tokens), nightItems(tokens));
    }

    function profileItems(tokens) {
        return Search.matching(profileList, "profiles", item => item.text, tokens);
    }

    function nightItems(tokens) {
        return Search.matching(nightList, "night", item => item.text, tokens);
    }

    function levelItems(tokens) {
        const isLevel = token => /^\d{1,3}%?$/.test(token) && parseInt(token) <= 100;
        const words = tokens.filter(token => !isLevel(token));
        const level = tokens.find(isLevel);
        // a bare number is no setting
        if (level !== undefined && !words.length)
            return [];
        return levels.filter(setting => Spot.matches(setting.words, words)).map(setting => {
            const item = { key: setting.name.toLowerCase(), kind: "level", store: root, setting, title: `Set ${setting.name}`, hint: setting.now(), icon: setting.icon };
            return level === undefined ? item : Object.assign(item, { key: `${item.key}:${parseInt(level)}`, level: parseInt(level), title: `Set ${setting.name} to ${parseInt(level)}%` });
        });
    }

    // unmutes the output too: setting a volume means wanting to hear it
    function setVolume(level) {
        Quickshell.execDetached(["sh", "-c", 'wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ "$1%"', "sh", String(level)]);
    }

    function setBrightness(level) {
        Quickshell.execDetached([brightnessScript, "init", String(level)]);
    }

    function describe(item) {
        switch (item.kind) {
        case "radio":
            return { icon: item.icon, title: item.radio.title, subtitle: item.on ? "On" : "Off", actions: [["Enter", item.title]] };
        case "sink":
            return { icon: item.icon, title: item.node.nickname || item.node.description, subtitle: item.hint ? "Current output" : "Audio Output", metadata: [["Device", item.node.name]], actions: [["Enter", "Use this output"]] };
        case "source":
            return { icon: item.icon, title: item.node.nickname || item.node.description, subtitle: item.hint ? "Current input" : "Audio Input", metadata: [["Device", item.node.name]], actions: [["Enter", "Use this input"]] };
        case "mute":
            return { icon: item.icon, title: item.title, subtitle: `${item.device.name} ${item.hint.toLowerCase()}`, metadata: [["Device", item.device.node.nickname || item.device.node.description]], actions: [["Enter", item.title]] };
        case "profile": {
            const degraded = item.entry.profile === PowerProfile.Performance && PowerProfiles.degradationReason !== PerformanceDegradationReason.None;
            return { icon: item.icon, title: item.entry.title, subtitle: item.hint ? "Current power profile" : "Power Profile", metadata: degraded ? [["Limited", PerformanceDegradationReason.toString(PowerProfiles.degradationReason).replace(/([a-z])([A-Z])/g, (match, last, next) => last + " " + next.toLowerCase())]] : [], actions: [["Enter", "Use this profile"]] };
        }
        case "night":
            return { icon: item.icon, title: "Night Light " + item.entry.title, subtitle: item.hint ? "Current mode" : "Night Light", metadata: item.entry.mode === "off" ? [] : [["Warmth", "5500 K"], ["Hours", item.entry.mode === "auto" ? "21:00–07:30" : "All day"]], actions: [["Enter", "Use this mode"]] };
        default:
            return { icon: item.icon, title: item.title, subtitle: item.hint ? "Now " + item.hint : item.setting.name, actions: [["Enter", item.level === undefined ? "Choose a level" : "Set"]] };
        }
    }

    function activate(item, keys) {
        switch (item.kind) {
        case "radio":
            radioToggle.command = ["sh", "-c", 'rfkill "$1" "$2" && notify-send -t 2000 -i "$3" "$4"', "sh", item.on ? "block" : "unblock", item.radio.type, item.icon, `${item.radio.title} ${item.on ? "off" : "on"}`];
            radioToggle.running = true;
            return false;
        case "sink":
            Pipewire.preferredDefaultAudioSink = item.node;
            return true;
        case "source":
            Pipewire.preferredDefaultAudioSource = item.node;
            return true;
        case "mute":
            Quickshell.execDetached([volScript, item.device.volArg]);
            return true;
        case "profile":
            PowerProfiles.profile = item.entry.profile;
            return true;
        case "night":
            Quickshell.execDetached(["sh", "-c", 'pkill -x wlsunset; [ $# -eq 0 ] || exec wlsunset "$@"', "sh"].concat(item.entry.args));
            return true;
        }
        if (item.level !== undefined) {
            item.setting.set(item.level);
            return true;
        }
        host.openForm({
            title: item.setting.name,
            fields: [{ key: "level", label: `${item.setting.name} (0–100)`, value: "", options: ["10", "25", "50", "75", "100"] }],
            submit: values => {
                const level = parseInt(values.level);
                if (!(level >= 0 && level <= 100)) {
                    host.notify(`${item.setting.name} takes a number from 0 to 100`);
                    return false;
                }
                item.setting.set(level);
                return true;
            }
        });
        return false;
    }

    // volume and muted are only kept up to date for tracked nodes
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
    }

    // Spotlight stays open on a radio toggle; the item flips once rfkill is done
    Process {
        id: radioToggle
        onExited: state.reload()
    }

    // from the resident helper (helper/system_state.py), which reads them in
    // /sys and /proc instead of starting rfkill, pgrep and brightnessctl:
    // `rfkill` type → whether a radio of it is on, `nightLight` "on", "auto"
    // or "off" from the running wlsunset's arguments, `backlight` the first
    // screen's level ("40%"), or none; all unknown until it answers
    Source {
        id: state
        readonly property var unknown: ({ rfkill: {}, nightLight: "", backlight: [] })
        maxAge: 1000
        request: ["system-state"]
        items: unknown
        parse: output => output.trim() ? JSON.parse(output) : unknown
    }
}
