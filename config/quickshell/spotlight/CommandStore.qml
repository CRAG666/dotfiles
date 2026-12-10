import Quickshell
import Quickshell.Services.Mpris
import QtQuick
import "js/search.js" as Search
import qs

// Commands: power, dark mode, wallpaper, caffeine, screenshots and window
// management; the terminal tools (XF86Tools opens them as the "tools" view);
// play / pause / next for the active player; and an entry per view with its
// alias. Commands marked `confirm` need a second Enter.
Scope {
    id: root
    property var host
    readonly property string quickshellDir: Spot.home + "/.config/quickshell"

    readonly property var commands: [
        { title: "Lock Screen", icon: "system-lock-screen", command: [quickshellDir + "/lock.sh"] },
        { title: "Sleep", icon: "system-suspend", command: ["systemctl", "suspend"] },
        { title: "Hibernate", icon: "system-hibernate", command: ["systemctl", "hibernate"], confirm: true },
        { title: "Restart", icon: "system-reboot", command: ["systemctl", "reboot"], confirm: true },
        { title: "Shut Down", icon: "system-shutdown", command: ["systemctl", "poweroff"], confirm: true },
        { title: "Log Out", icon: "system-log-out", command: ["scrollmsg", "exit"], confirm: true },
        { title: "Toggle Dark Mode", icon: "weather-clear-night", command: ["eyes-theme", "toggle"] },
        { title: "Next Wallpaper", icon: "preferences-desktop-wallpaper", command: [Spot.home + "/.config/awww/awwwallpaper.sh", "-n"] },
        { title: "Toggle Caffeine", icon: "caffeine", command: ["sh", "-c", 'if pkill swayidle; then notify-send -t 2000 "Caffeine on"; else swayidle -w & notify-send -t 2000 "Caffeine off"; fi'] },
        { title: "Screenshot Area", icon: "applets-screenshooter", command: ["sh", "-c", 'grim -g "$(slurp -d)" - | swappy -f -'], offScreen: true },
        // tesseract reads the area in every language it has data for
        { title: "Copy Text from Screen", icon: "edit-copy", words: "ocr live text recognize", command: ["sh", "-c", 'area=$(slurp -d) || exit 0; text=$(grim -g "$area" - | tesseract stdin stdout -l "$(tesseract --list-langs 2> /dev/null | tail -n +2 | grep -vx osd | paste -sd+)" 2> /dev/null | tr -d "\\f"); if [ -n "$(printf %s "$text" | tr -d "[:space:]")" ]; then printf %s "$text" | wl-copy; notify-send -t 3000 -i edit-copy "Text copied" "$(printf %s "$text" | head -c 200)"; else notify-send -t 3000 -i edit-copy "No text found"; fi'], offScreen: true },
        { title: "Screenshot Screen", icon: "applets-screenshooter", command: ["sh", "-c", 'grim -o "$(scrollmsg -t get_outputs | jq -r ".[] | select(.focused) | .name")" - | swappy -f -'], offScreen: true },
        { title: "Empty Trash", icon: "user-trash-full", command: ["gio", "trash", "--empty"], confirm: true },
        { title: "Edit Aliases, Snippets, Quicklinks and AI Commands", icon: "accessories-text-editor", command: [...host.userConfig.terminal, ...Spot.editor(Spot.configFile)] },
        { title: "Close Window", icon: "window-close", command: ["scrollmsg", "kill"] },
        { title: "Toggle Fullscreen", icon: "view-fullscreen", command: ["scrollmsg", "fullscreen", "toggle"] },
        { title: "Toggle Floating", icon: "window-new", command: ["scrollmsg", "floating", "toggle"] },
        ...[["1/3", "0.33333333"], ["1/2", "0.5"], ["2/3", "0.66666667"], ["Full", "1.0"]].map(([name, fraction]) => ({ title: `Window Width ${name}`, icon: "view-dual", command: ["scrollmsg", "set_size", "h", fraction] })),
        { title: "Center Column", icon: "format-justify-center", command: ["scrollmsg", "align", "center"] },
        { title: "Center Window", icon: "format-justify-center", command: ["scrollmsg", "align", "middle"] },
        { title: "Reset Column Alignment", icon: "format-justify-fill", command: ["scrollmsg", "align", "reset"] },
        { title: "Fit Visible Columns", icon: "zoom-fit-best", command: ["scrollmsg", "fit_size", "h", "visible", "proportional"] },
        { title: "Fit All Columns Equally", icon: "zoom-fit-best", command: ["scrollmsg", "fit_size", "h", "all", "equal"] },
        { title: "Pin Column Left", icon: "window-pin", command: ["scrollmsg", "pin", "beginning"] },
        { title: "Pin Column Right", icon: "window-pin", command: ["scrollmsg", "pin", "end"] },
        { title: "Workspace Overview", icon: "view-grid", command: ["scrollmsg", "scale_workspace", "overview"] },
        { title: "All Workspaces Overview", icon: "view-grid", command: ["scrollmsg", "scale_workspaces", "toggle"] },
        { title: "Jump to Window", icon: "go-jump", command: ["scrollmsg", "jump"] },
        { title: "Transpose Layout", icon: "object-rotate-right", command: ["scrollmsg", "layout_transpose"] },
        { title: "Move Window to Scratchpad", icon: "go-down", command: ["scrollmsg", "move", "scratchpad"] },
        { title: "Show Scratchpad", icon: "go-up", command: ["scrollmsg", "scratchpad", "show"] },
        ...["Left", "Right"].map(side => ({ title: `Move Window to ${side} Monitor`, icon: "video-display", command: ["scrollmsg", "move", "container", "to", "output", side.toLowerCase()] })),
        ...["Left", "Right"].map(side => ({ title: `Move Workspace to ${side} Monitor`, icon: "video-display", command: ["scrollmsg", "move", "workspace", "to", "output", side.toLowerCase()] })),
        ...Array.from({ length: 9 }, (_, index) => ({ title: `Move Window to Workspace ${index + 1}`, icon: "go-next", command: ["scrollmsg", "move", "--no-auto-back-and-forth", "container", "to", "workspace", String(index + 1)] }))
    ]

    readonly property MprisPlayer player: {
        const players = Mpris.players.values;
        return players.find(candidate => candidate.isPlaying) ?? players[0] ?? null;
    }

    // the commands, views and tools as items, each with the text it is found by
    // folded once, so a keystroke only matches them (Search.matching)
    readonly property var commandEntries: commands.map(command => ({ key: "cmd:" + command.title, kind: "command", store: root, title: command.title, icon: command.icon, command: command.command, offScreen: command.offScreen ?? false, confirm: command.confirm ?? false, text: Search.fold(`${command.title} ${command.words ?? ""}`) }))
    // the share view only opens when share-picker asks
    readonly property var viewEntries: host.views.filter(view => view.mode !== "share").map(view => Object.assign(viewItem(view), { text: Search.fold(`${view.title} ${view.alias ?? ""}`) }))
    readonly property var toolEntries: host.userConfig.tools.map(tool => ({ key: "tool:" + tool.title, kind: "command", store: root, title: tool.title, hint: tool.command.join(" "), icon: tool.icon ?? Spot.iconFor(tool.command[0]), command: [...(tool.floating ? host.userConfig.floatingTerminal : host.userConfig.terminal), ...(tool.hold ? Spot.hold(tool.command) : tool.command)], text: Search.fold(`${tool.title} ${tool.command[0]}`) }))

    function items(tokens) {
        return Search.matching(commandEntries, "commands", item => item.text, tokens);
    }

    function viewItem(view) {
        return { key: "mode:" + view.mode, kind: "mode", store: root, mode: view.mode, title: view.title, hint: view.alias ?? "", icon: view.icon, glyph: view.glyph };
    }

    function viewItems(tokens) {
        return Search.matching(viewEntries, "views", item => item.text, tokens);
    }

    function toolItems(tokens) {
        return Search.matching(toolEntries, "tools", item => item.text, tokens);
    }

    // made again only when the player or its state changes, with their text
    // folded, so a keystroke only matches them
    readonly property var mediaList: player ? [[player.isPlaying ? "Pause" : "Play", "toggle"], ["Next Track", "next"], ["Previous Track", "previous"]]
        .map(([title, action]) => ({ key: "media:" + action, kind: "media", store: root, title, hint: player.identity, icon: "multimedia-player", action, text: Search.fold(title + " media music " + player.identity) })) : []

    function mediaItems(tokens) {
        return Search.matching(mediaList, "media", item => item.text, tokens);
    }

    function describe(item) {
        switch (item.kind) {
        case "mode": {
            const view = host.viewByMode[item.mode];
            return { icon: item.icon, glyph: item.glyph, title: item.title, subtitle: view.placeholder ?? view.title, metadata: [["Alias", item.hint ? item.hint + "␣" : ""]], actions: [["Enter", "Open view"]] };
        }
        case "media":
            return { image: player?.trackArtUrl ?? "", icon: item.icon, title: player?.trackTitle || item.title, subtitle: player?.trackArtist ?? "", metadata: [["Player", player?.identity ?? ""]], actions: [["Enter", item.title]] };
        default:
            return { icon: item.icon, title: item.title, subtitle: "Command", actions: [["Enter", "Run"]] };
        }
    }

    function activate(item, keys) {
        switch (item.kind) {
        case "mode":
            host.openView(item.mode);
            return false;
        case "media":
            if (item.action === "toggle")
                player.togglePlaying();
            else if (item.action === "next")
                player.next();
            else
                player.previous();
            return true;
        default:
            // what captures the screen waits for Spotlight to leave it
            if (item.offScreen)
                Spot.whenHidden(item.command);
            else
                Quickshell.execDetached(item.command);
            return true;
        }
    }
}
