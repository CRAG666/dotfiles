import Quickshell
import QtQuick
import "js/search.js" as Search

// Zen history of every profile, read by the helper from a copy of
// places.sqlite, and the open tabs of every running profile, listed through
// tabctl's extension. Enter opens a visited page in its profile, or switches
// to a tab and focuses its Zen window.
Scope {
    id: root
    property var host
    property var windows

    function loadHistory() {
        history.load();
    }

    function loadTabs() {
        tabs.reload();
    }

    function domain(url) {
        return url.replace(/^[a-z]+:\/\/(www\.)?/, "").split("/")[0];
    }

    function historyItems(tokens) {
        return Search.matching(history.items, "history", visit => visit.folded, tokens, false).slice(0, 200)
            .map(visit => ({ key: `visit:${visit.profile}:${visit.url}`, kind: "visit", store: root, page: visit, title: visit.title, hint: domain(visit.url), icon: "web-browser" }));
    }

    function tabSections(tokens) {
        const byProfile = Object.create(null);
        const found = Search.matching(tabs.items, "tabs", tab => tab.folded, tokens);
        for (let index = 0; index < found.length; index++) {
            const tab = found[index];
            if (!(tab.profile in byProfile))
                byProfile[tab.profile] = [];
            byProfile[tab.profile].push({ key: `tab:${tab.id}`, kind: "tab", store: root, page: tab, title: tab.title, hint: domain(tab.url), icon: "web-browser" });
        }
        return Object.keys(byProfile).map(profile => [profile, byProfile[profile]]);
    }

    function describe(item) {
        const page = item.page;
        const where = item.kind === "visit"
            ? [["Visits", page.visits], ["Last visit", Spot.dateTime(page.last * 1000)]]
            : [["Window", page.window]];
        return { icon: item.icon, title: item.title, subtitle: page.url, metadata: [["Profile", page.profile], ...where], actions: [["Enter", item.kind === "visit" ? "Open in Zen" : "Switch to tab"], ["Ctrl+C", "Copy URL"]] };
    }

    function activate(item, keys) {
        if (item.kind === "visit")
            Quickshell.execDetached([...host.userConfig.browser, "-P", item.page.profile, item.page.url]);
        else {
            const window = windows.list.find(window => window.pid === item.page.pid);
            Quickshell.execDetached(["sh", "-c", 'tabctl activate --focused "$1" && shift && "$@"', "sh", item.page.id, ...(window ? Spot.windowCommand("focus", window.id) : ["true"])]);
        }
        return true;
    }

    function copy(item) {
        Spot.copy(item.page.url);
    }

    Source {
        id: history
        maxAge: 60000
        request: ["zen-history"]
        // folded once as it loads, not on every keystroke
        parse: output => output.trim() ? JSON.parse(output).map(visit => Object.assign(visit, { folded: Search.fold(visit.title + " " + visit.url) })) : []
    }

    Source {
        id: tabs
        request: ["zen-tabs"]
        parse: output => output.trim() ? JSON.parse(output).map(tab => Object.assign(tab, { folded: Search.fold(tab.title + " " + tab.url) })) : []
    }
}
