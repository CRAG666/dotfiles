import Quickshell
import Quickshell.Io
import QtQuick
import "js/search.js" as Search

// Scroll spaces (a workspace's windows and their layout, saved under a name):
// Enter loads one into the current workspace, Ctrl+Enter also hides the
// windows that are not part of it, typing a name that isn't a space yet saves
// the current workspace under it, Ctrl+X deletes one (press twice).
Scope {
    id: root
    readonly property var list: saved.items
    readonly property var taken: {
        const names = Object.create(null);
        for (let index = 0; index < list.length; index++)
            names[list[index].name] = true;
        return names;
    }

    function load() {
        saved.reload();
    }

    // scroll takes what is between double quotes as it is, with no escapes, so a
    // name holding a double quote or a backslash cannot be passed whole: it is
    // neither offered nor listed. Unquoted, scroll keeps only the first word
    // and a ";" starts a second command
    readonly property var unquotable: /["\\]/

    function command(verb, name) {
        return ["scrollmsg", `space ${verb} "${name}"`];
    }

    // the windows under a space's container are pushed onto `open`; one closed
    // since the space was saved has no con_id, app or title left
    function windowsIn(container, open) {
        let closed = 0;
        if (container.view) {
            if (container.view.con_id === null)
                closed++;
            else
                open.push({ appId: container.view.app_id ?? "", title: container.view.title ?? "" });
        }
        const children = container.children ?? [];
        for (let index = 0; index < children.length; index++)
            closed += windowsIn(children[index], open);
        return closed;
    }

    // with the text it is found by folded, once a load
    function spaceOf(space) {
        const windows = [];
        const closed = windowsIn({ children: space.tiling.concat(space.floating) }, windows);
        return {
            name: space.name,
            layout: space.layout,
            windows,
            hint: (windows.length === 1 ? "1 window" : `${windows.length} windows`) + (closed ? `, ${closed} closed` : ""),
            text: Search.fold(space.name + " " + windows.map(window => window.appId + " " + window.title).join(" "))
        };
    }

    function items(tokens, raw) {
        const found = [];
        if (raw && !unquotable.test(raw) && !(raw in taken))
            found.push({ key: "space:save", kind: "spaceSave", store: root, section: "Save", title: `Save this workspace as “${raw}”`, icon: "document-save", name: raw });
        for (let index = 0; index < list.length; index++) {
            const space = list[index];
            if (Spot.matchesFolded(space.text, tokens))
                found.push({ key: "space:" + space.name, kind: "space", store: root, section: "Spaces", title: space.name, hint: space.hint, icon: space.windows.length ? Spot.iconFor(space.windows[0].appId) : "view-grid", name: space.name, space });
        }
        return found;
    }

    function describe(item) {
        if (item.kind === "spaceSave")
            return { icon: item.icon, title: item.title, subtitle: "The focused workspace's windows and their layout", actions: [["Enter", "Save space"]] };
        const space = item.space;
        return { icon: item.icon, title: space.name, subtitle: space.hint, body: space.windows.map(window => window.appId + "  " + window.title).join("\n"), metadata: [["Layout", space.layout]], actions: [["Enter", "Load here"], ["Ctrl+Enter", "Load and hide the other windows"], ["", "Load and close the other windows", "restore"], ["", "Save this workspace over it", "save"], ["Ctrl+X", "Delete space"]] };
    }

    function activate(item, keys) {
        Quickshell.execDetached(command(item.kind === "spaceSave" ? "save" : keys.ctrl ? "restore_hide" : "load", item.name));
        return true;
    }

    function act(item, action) {
        if (item.kind !== "space")
            return false;
        if (action === "restore") {
            Quickshell.execDetached(command("restore", item.name));
            return true;
        }
        if (action === "save" || action === "delete")
            job.exec(command(action, item.name));
        return false;
    }

    Source {
        id: saved
        command: ["scrollmsg", "-t", "get_spaces"]
        parse: output => output.trim() ? JSON.parse(output).filter(space => !root.unquotable.test(space.name)).map(root.spaceOf) : []
    }

    Process {
        id: job
        onExited: saved.reload()
    }
}
