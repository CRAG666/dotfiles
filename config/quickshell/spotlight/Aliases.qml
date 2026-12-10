import Quickshell
import Quickshell.Io
import QtQuick

// Aliases you gave results from the Ctrl+K panel ("ov" → Overleaf). Typing an
// alias alone puts its result first; Spotlight finds it again by searching its
// title and picking the same key, or the same kind and title when the key
// changed (Herdr gives a recreated pane a new terminal address).
Scope {
    id: root
    property var entries: ({})   // alias → { key, kind, title }
    readonly property var aliasesByKey: {
        const index = Object.create(null);
        const known = entries;
        const names = Object.keys(known);
        for (let at = 0; at < names.length; at++)
            if (!(known[names[at]].key in index))
                index[known[names[at]].key] = names[at];
        return index;
    }

    function get(alias) {
        // own keys only: "constructor" is not an alias
        return Object.prototype.hasOwnProperty.call(entries, alias.toLowerCase()) ? entries[alias.toLowerCase()] : null;
    }

    function aliasOf(key) {
        return aliasesByKey[key] ?? "";
    }

    function set(alias, item) {
        const kept = without(item.key);
        kept[alias.toLowerCase()] = { key: item.key, kind: item.kind, title: item.title };
        save(kept);
    }

    function remove(key) {
        save(without(key));
    }

    // Qt's JavaScript has no Object.fromEntries
    function without(key) {
        const kept = {};
        const known = entries;
        const names = Object.keys(known);
        for (let at = 0; at < names.length; at++)
            if (known[names[at]].key !== key)
                kept[names[at]] = known[names[at]];
        return kept;
    }

    function save(kept) {
        entries = kept;
        file.setText(JSON.stringify(kept, null, 2));
    }

    FileView {
        id: file
        path: Spot.stateDir + "/aliases.json"
        blockLoading: true
        printErrors: false
        onLoaded: root.entries = JSON.parse(text())
    }
}
