import Quickshell
import QtQuick

// Herdr (the desktop app for terminals and coding agents) through the helper,
// which asks herdr-app for its spaces, tabs and panes and the core (hc) for
// each terminal's program and folder. Agents are listed most urgent first
// (needs input, done, working, idle), then spaces, tabs and the panes that run
// no agent; agents and panes preview their screen. Enter shows any of them in
// Herdr and raises its window, Ctrl+R renames, Ctrl+X closes (twice, since it
// ends their programs), Ctrl+E prompts an agent or runs a command in a pane;
// keys, zoom, splits, new tabs and starting agents live in the Ctrl+K panel.
// The view refreshes every 2 s while it and Herdr's window are open.
Scope {
    id: root
    property var host
    property var windows
    property var files
    readonly property var snapshot: snapshotSource.items[0] ?? null
    readonly property bool open: snapshot?.open ?? false
    readonly property var kinds: ["claude", "pi", "opencode", "codex"]
    readonly property var statusRank: ({ blocked: 0, done: 1, working: 2, idle: 3 })
    readonly property var statusLabels: ({ blocked: "Needs input", done: "Done", working: "Working", idle: "Idle" })
    readonly property var statusColors: ({ blocked: "#e5a03a", done: "#4caf72", working: "#4a8fe0", idle: "#9a9a9a" })
    // key names as `hc keys` takes them
    readonly property var commonKeys: ["esc", "enter", "ctrl+c", "y", "n", "1", "2", "3"]
    readonly property var paneActions: [["", "Send keys…", "keys"], ["", "Zoom pane", "zoom"], ["", "Split right", "split-right"], ["", "Split down", "split-down"]]
    property string peekKey: ""
    property string peekText: ""

    function load() {
        snapshotSource.load();
    }

    // one pass over the snapshot: every tab and pane with its space, each
    // space's most urgent agent, and the lines the tab and space previews list
    readonly property var model: flatten(snapshot)

    function flatten(found) {
        const tabs = [];
        const panes = [];
        const tabLines = Object.create(null);
        const spaceLines = Object.create(null);
        const spaceStatus = Object.create(null);
        for (const space of found?.spaces ?? []) {
            spaceLines[space.id] = [];
            for (const tab of space.tabs) {
                tabs.push({ tab, space });
                tabLines[tab.id] = [];
                for (const entry of tab.terminals) {
                    const place = { entry, info: found.terminals[entry.terminal] ?? {}, tab, space };
                    panes.push(place);
                    tabLines[tab.id].push(paneName(place));
                    if (!entry.status)
                        continue;
                    spaceLines[space.id].push(`${programName(place)} — ${statusLabels[entry.status] ?? entry.status}`);
                    if ((statusRank[entry.status] ?? 9) < (statusRank[spaceStatus[space.id]] ?? 9))
                        spaceStatus[space.id] = entry.status;
                }
            }
        }
        return { tabs, panes, tabLines, spaceLines, spaceStatus };
    }

    function spaceName(space) {
        return space.name || Spot.basename(space.folder);
    }

    function tabName(tab) {
        return tab.name || "Tab";
    }

    function programName(place) {
        return place.info.agent ?? place.entry.name ?? "agent";
    }

    function paneName(place) {
        return place.entry.name || Spot.tilde(place.info.cwd ?? place.entry.terminal);
    }

    function plural(count, noun) {
        return `${count} ${noun}${count === 1 ? "" : "s"}`;
    }

    function agentItems(tokens) {
        if (!open)
            return [];
        return model.panes
            .filter(place => place.entry.status && Spot.matches(`herdr agent ${programName(place)} ${statusLabels[place.entry.status] ?? ""} ${spaceName(place.space)} ${tabName(place.tab)} ${place.info.cwd ?? ""}`, tokens))
            .sort((a, b) => (statusRank[a.entry.status] ?? 9) - (statusRank[b.entry.status] ?? 9))
            .map(place => ({ key: "herdr-agent:" + place.entry.terminal, kind: "herdrAgent", store: root, place, terminal: place.entry.terminal, title: `${programName(place)} · ${spaceName(place.space)}`, hint: statusLabels[place.entry.status] ?? place.entry.status, swatch: statusColors[place.entry.status] }));
    }

    function workspaceItems(tokens) {
        if (!open)
            return [];
        return snapshot.spaces
            .filter(space => Spot.matches(`herdr space ${spaceName(space)}`, tokens))
            .map(space => ({ key: "herdr-space:" + space.id, kind: "herdrWorkspace", store: root, space, title: spaceName(space), hint: statusLabels[model.spaceStatus[space.id]] ?? plural(space.tabs.length, "tab"), icon: "utilities-terminal" }));
    }

    function tabItems(tokens) {
        if (!open)
            return [];
        return model.tabs
            .filter(({ tab, space }) => Spot.matches(`herdr tab ${tabName(tab)} ${spaceName(space)}`, tokens))
            .map(({ tab, space }) => ({ key: "herdr-tab:" + tab.id, kind: "herdrTab", store: root, tab, space, title: `${tabName(tab)} · ${spaceName(space)}`, hint: plural(tab.terminals.length, "pane"), icon: "tab-new" }));
    }

    function paneItems(tokens) {
        if (!open)
            return [];
        return model.panes
            .filter(place => !place.entry.status && Spot.matches(`herdr pane ${paneName(place)} ${place.info.cwd ?? ""} ${spaceName(place.space)} ${tabName(place.tab)}`, tokens))
            .map(place => ({ key: "herdr-pane:" + place.entry.terminal, kind: "herdrPane", store: root, place, terminal: place.entry.terminal, title: paneName(place), hint: `${spaceName(place.space)} › ${tabName(place.tab)}`, icon: "utilities-terminal" }));
    }

    function commandItems(tokens) {
        return [
            { action: "open", title: "Open Herdr", icon: "utilities-terminal" },
            { action: "new-space", title: "New Herdr Space", icon: "folder-new" },
            { action: "new-agent", title: "New Herdr Agent", icon: "utilities-terminal" }
        ]
            .filter(command => Spot.matches(command.title, tokens))
            .map(command => Object.assign({ key: "herdr:" + command.action, kind: "herdrCommand", store: root }, command));
    }

    function describe(item) {
        switch (item.kind) {
        case "herdrAgent": {
            const place = item.place;
            const blocked = place.entry.status === "blocked";
            return { icon: "utilities-terminal", title: programName(place), subtitle: `${item.hint} · ${spaceName(place.space)} › ${tabName(place.tab)}`, metadata: [["Folder", Spot.tilde(place.info.cwd ?? "")], ["Terminal", item.terminal]], body: peekKey === item.key ? peekText : "", mono: true, actions: [["Enter", blocked ? "Answer in Herdr" : "Show in Herdr"], ...(blocked ? [] : [["Ctrl+E", "Send prompt"]]), ["Ctrl+R", "Rename pane"], ["Ctrl+X", "Close pane"], ["Ctrl+C", "Copy terminal address"], ...paneActions] };
        }
        case "herdrPane":
            return { icon: item.icon, title: item.title, subtitle: item.hint, metadata: [["Folder", Spot.tilde(item.place.info.cwd ?? "")], ["Program", item.place.info.agent ?? ""], ["Terminal", item.terminal]], body: peekKey === item.key ? peekText : "", mono: true, actions: [["Enter", "Show in Herdr"], ["Ctrl+E", "Run command"], ["Ctrl+R", "Rename pane"], ["Ctrl+X", "Close pane"], ["Ctrl+C", "Copy terminal address"], ["", "Start agent here…", "start"], ...paneActions] };
        case "herdrTab":
            return { icon: item.icon, title: tabName(item.tab), subtitle: `${spaceName(item.space)} · ${item.hint}`, body: model.tabLines[item.tab.id].join("\n"), actions: [["Enter", "Show in Herdr"], ["Ctrl+R", "Rename tab"], ["Ctrl+X", "Close tab"], ["Ctrl+C", "Copy tab id"]] };
        case "herdrWorkspace":
            return { icon: item.icon, title: item.title, subtitle: `${plural(item.space.tabs.length, "tab")} · ${Spot.tilde(item.space.folder)}`, body: model.spaceLines[item.space.id].join("\n"), actions: [["Enter", "Show in Herdr"], ["Ctrl+R", "Rename space"], ["Ctrl+X", "Close space"], ["Ctrl+C", "Copy space id"], ["", "New tab", "new-tab"]] };
        }
        switch (item.action) {
        case "open":
            return { icon: item.icon, title: item.title, subtitle: open ? "Raise Herdr's window" : "Herdr is closed; Enter opens it", actions: [["Enter", "Open"]] };
        case "new-space":
            return { icon: item.icon, title: item.title, subtitle: "Pick a folder; frequent ones are suggested", actions: [["Enter", "Create"]] };
        }
        return { icon: item.icon, title: item.title, subtitle: "Pick a folder and an agent; it starts in a new space", actions: [["Enter", "Start"]] };
    }

    function peek(item) {
        if (!item.terminal)
            return;
        peekKey = item.key;
        peekText = "";
        Spot.call(["herdr-read", item.terminal], output => {
            if (peekKey === item.key)
                peekText = output.trim() ? JSON.parse(output) : "";
        });
    }

    function raiseApp() {
        const window = windows.list.find(window => window.appId === "herdr-app");
        if (window)
            Quickshell.execDetached(["scrollmsg", `[con_id=${window.id}] focus`]);
        else
            Quickshell.execDetached([Spot.home + "/.local/bin/herdr-app"]);
    }

    function call(command, args) {
        Spot.call(["herdr-do", command, JSON.stringify(args)], (output, error) => {
            if (error)
                root.host.notify(error);
            snapshotSource.reload();
        });
    }

    function show(command, args) {
        Spot.send(["herdr-do", command, JSON.stringify(args)]);
        raiseApp();
        return true;
    }

    function tell(helper, terminal, text) {
        Spot.call([helper, terminal, text], (output, error) => root.host.notify(error || "Sent"));
    }

    function folderOptions() {
        return files.frequentPaths.map(path => Spot.tilde(path));
    }

    function expandHome(path) {
        return path.replace(/^~/, Spot.home);
    }

    function askKind(title, start) {
        host.openForm({
            title,
            fields: [{ key: "kind", label: "Agent", value: "", options: kinds }],
            submit: values => start(values.kind)
        });
    }

    function activate(item, keys) {
        switch (item.kind) {
        case "herdrAgent":
        case "herdrPane":
            return show("terminal.show", { terminal: item.terminal });
        case "herdrTab":
            return show("tab.select", { id: item.tab.id });
        case "herdrWorkspace":
            return show("space.select", { id: item.space.id });
        }
        switch (item.action) {
        case "open":
            raiseApp();
            return true;
        case "new-agent":
            host.openForm({
                title: "New Herdr Agent",
                fields: [{ key: "cwd", label: "Folder", value: "", options: folderOptions() }, { key: "kind", label: "Agent", value: "", options: kinds }],
                submit: values => show("space.new", { folder: expandHome(values.cwd), argv: [values.kind], focus: true })
            });
            return false;
        }
        host.openForm({
            title: "New Herdr Space",
            fields: [{ key: "cwd", label: "Folder", value: "", options: folderOptions() }],
            submit: values => show("space.new", { folder: expandHome(values.cwd), focus: true })
        });
        return false;
    }

    function copy(item) {
        Spot.copy(item.terminal ?? item.tab?.id ?? item.space?.id ?? item.title);
    }

    function rename(title, value, apply) {
        host.openForm({
            title,
            fields: [{ key: "value", label: "Name", value }],
            submit: values => {
                apply(values.value);
                return false;
            }
        });
    }

    function act(item, action) {
        const pane = item.place?.entry.pane;
        switch (`${item.kind} ${action}`) {
        // a blocked agent needs its own interactive answer, so it can't be prompted
        case "herdrAgent edit":
            if (item.place.entry.status === "blocked")
                return false;
            host.openForm({
                title: "Prompt " + programName(item.place),
                fields: [{ key: "text", label: "Prompt", value: "" }],
                submit: values => {
                    tell("herdr-send", item.terminal, values.text);
                    return false;
                }
            });
            return false;
        case "herdrPane edit":
            host.openForm({
                title: "Run in " + item.title,
                fields: [{ key: "text", label: "Command", value: "" }],
                submit: values => {
                    tell("herdr-send", item.terminal, values.text);
                    return false;
                }
            });
            return false;
        case "herdrAgent rename":
        case "herdrPane rename":
            rename("Rename Pane", item.place.entry.name ?? "", name => call("pane.rename", { pane, name }));
            return false;
        case "herdrTab rename":
            rename("Rename Tab", item.tab.name, name => call("tab.rename", { id: item.tab.id, name }));
            return false;
        case "herdrWorkspace rename":
            rename("Rename Space", item.space.name, name => call("space.rename", { id: item.space.id, name }));
            return false;
        case "herdrAgent delete":
        case "herdrPane delete":
            call("pane.close", { pane });
            return false;
        case "herdrTab delete":
            call("tab.close", { id: item.tab.id, confirmed: true });
            return false;
        case "herdrWorkspace delete":
            call("space.close", { id: item.space.id, confirmed: true });
            return false;
        case "herdrWorkspace new-tab":
            return show("tab.new", { space: item.space.id, focus: true });
        case "herdrPane start":
            askKind("Start Agent", kind => show("tab.new", { space: item.place.space.id, folder: item.place.info.cwd ?? item.place.space.folder, argv: [kind], focus: true }));
            return false;
        }
        switch (action) {
        case "keys":
            host.openForm({
                title: "Send Keys to " + item.title,
                fields: [{ key: "keys", label: "Keys (space-separated)", value: "", options: commonKeys }],
                submit: values => {
                    tell("herdr-keys", item.terminal, values.keys);
                    return false;
                }
            });
            return false;
        case "zoom":
            return show("pane.zoom", { pane });
        case "split-right":
        case "split-down":
            return show("pane.split", { direction: action.slice(6), pane });
        }
        return false;
    }

    Source {
        id: snapshotSource
        maxAge: 2000
        request: ["herdr"]
        parse: output => output.trim() ? [JSON.parse(output)] : []
    }

    Timer {
        interval: 2000
        running: root.host.shown && root.host.mode === "herdr" && root.open
        repeat: true
        onTriggered: snapshotSource.reload()
    }
}
