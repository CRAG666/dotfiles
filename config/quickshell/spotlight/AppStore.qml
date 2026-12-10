import Quickshell
import QtQuick
import qs
import "js/search.js" as Search

// Desktop apps, most launched first (Apps.search), and the actions their
// desktop entries declare ("New Private Window"), which Commands lists.
Scope {
    id: root

    function itemOf(app) {
        return { key: "app:" + app.id, kind: "app", store: root, app, title: app.name, icon: app.icon, uses: Apps.launches[app.id + ".desktop"] ?? 0 };
    }

    // the best `limit`, best first, and whether there are more
    function items(query, limit) {
        const apps = Apps.search(query, limit);
        const list = apps.map(itemOf);
        list.more = apps.more;
        return list;
    }

    // all it finds, in no order, for a caller that ranks them itself; `tie`
    // (Apps' score) breaks its ties as Apps' order would
    function matches(query) {
        const found = Apps.matching(query);
        const list = [];
        for (let index = 0; index < found.length; index++) {
            const item = itemOf(found[index].app);
            item.tie = found[index].score;
            list.push(item);
        }
        return list;
    }

    // every app's actions, their text folded once per list of apps, so a
    // keystroke only matches them (and the same query again, nothing)
    readonly property var actions: {
        const list = [];
        const indexed = Apps.indexed;
        for (let index = 0; index < indexed.length; index++) {
            const app = indexed[index].app;
            const actions = app.actions;
            for (let at = 0; at < actions.length; at++) {
                const action = actions[at];
                list.push({ key: "act:" + app.id + ":" + action.id, kind: "appAction", store: root, action, app, title: action.name, hint: app.name, icon: action.icon || app.icon, text: Search.fold(action.name + " " + app.name) });
            }
        }
        return list;
    }

    function actionItems(tokens) {
        return Search.matching(actions, "actions", item => item.text, tokens);
    }

    function describe(item) {
        if (item.kind === "appAction")
            return { icon: item.icon, title: item.title, subtitle: "Action of " + item.app.name, actions: [["Enter", "Run action"]] };
        const uses = Apps.launches[item.app.id + ".desktop"] ?? 0;
        return { icon: item.icon, title: item.title, subtitle: item.app.genericName, details: [item.app.comment], metadata: [["Opened", uses ? `${uses} ${uses === 1 ? "time" : "times"}` : "Never from the launcher"]], actions: [["Enter", "Open"]] };
    }

    function activate(item, keys) {
        if (item.kind === "appAction")
            item.action.execute();
        else
            Apps.launch(item.app);
        return true;
    }
}
