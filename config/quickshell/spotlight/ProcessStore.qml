import Quickshell
import Quickshell.Io
import QtQuick
import "js/search.js" as Search

// Your processes, busiest first. Enter ends the selected one (SIGTERM),
// Ctrl+Enter kills it (SIGKILL); both ask for a second press.
Scope {
    id: root
    property var host

    function refresh() {
        list.reload();
    }

    // made once a listing, with the text they are found by folded, and the icon
    // looked up once per name (zsh, python… repeat)
    readonly property var entries: {
        const icons = Object.create(null);
        return list.items.map(process => ({ key: "process:" + process.pid, kind: "process", store: root, process, title: process.name, hint: `${process.cpu}% · ${Spot.formatSize(process.memory)}`, icon: icons[process.name] ?? (icons[process.name] = Spot.iconFor(process.name)), confirm: true, text: Search.fold(process.args) }));
    }

    function items(tokens) {
        return Search.matching(entries, "processes", item => item.text, tokens, false).slice(0, 150);
    }

    function describe(item) {
        const process = item.process;
        return { icon: item.icon, title: process.name, metadata: [["PID", process.pid], ["CPU", process.cpu + "%"], ["Memory", Spot.formatSize(process.memory)]], body: process.args, mono: true, actions: [["Enter", "End (SIGTERM)"], ["Ctrl+Enter", "Kill (SIGKILL)"], ["Ctrl+C", "Copy PID"]] };
    }

    function activate(item, keys) {
        killer.exec(["kill", keys.ctrl ? "-KILL" : "-TERM", item.process.pid]);
        return false;
    }

    function copy(item) {
        Spot.copy(item.process.pid);
    }

    Source {
        id: list
        // the first line is the pid ps runs as, so the listing leaves itself out
        command: ["sh", "-c", 'echo $$; exec ps -u "$(id -u)" -o pid=,pcpu=,rss=,args= --sort=-pcpu']
        parse: output => {
            const lines = output.split("\n");
            const self = lines[0].trim();
            const found = [];
            for (let index = 1; index < lines.length; index++) {
                const line = lines[index].trim();
                if (!line)
                    continue;
                const fields = line.split(/\s+/);
                if (fields[0] !== self)
                    found.push({ pid: fields[0], cpu: fields[1], memory: Number(fields[2]) * 1024, args: fields.slice(3).join(" "), name: fields[3].split("/").pop() });
            }
            return found;
        }
    }

    Process {
        id: killer
        stderr: StdioCollector {
            id: killerErrors
        }
        onExited: exitCode => {
            if (exitCode !== 0)
                root.host.notify(killerErrors.text.trim());
            list.reload();
        }
    }
}
