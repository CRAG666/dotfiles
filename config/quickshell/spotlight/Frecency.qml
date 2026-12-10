import Quickshell
import Quickshell.Io
import QtQuick

// How often and how recently each result was picked, by item key, so that what
// a search keeps choosing rises in it (apps keep their launch counts in Apps).
// A pick counts half after `halfLife`; only the 500 heaviest keys are kept.
Scope {
    id: root
    readonly property double halfLife: 30 * 24 * 3600 * 1000
    property var picks: ({})   // key → [count, last pick in ms]

    function weight(key) {
        const pick = picks[key];
        return pick ? pick[0] * Math.pow(0.5, (Date.now() - pick[1]) / halfLife) : 0;
    }

    // weight() for a loop over many keys: the picks, the time and the half-life
    // are read once, where each read of a QML property is a lookup of its own
    function weigher() {
        const known = picks;
        const now = Date.now();
        const life = halfLife;
        return key => {
            const pick = known[key];
            return pick ? pick[0] * Math.pow(0.5, (now - pick[1]) / life) : 0;
        };
    }

    // at most one key over 500 after a pick, so dropping the lightest is one pass
    function bump(key) {
        picks[key] = [(picks[key]?.[0] ?? 0) + 1, Date.now()];
        const kept = Object.assign({}, picks);
        const names = Object.keys(kept);
        if (names.length > 500) {
            const weightOf = weigher();
            let lightest = names[0];
            let least = weightOf(lightest);
            for (let index = 1; index < names.length; index++) {
                const name = names[index];
                const current = weightOf(name);
                if (current < least) {
                    lightest = name;
                    least = current;
                }
            }
            delete kept[lightest];
        }
        picks = kept;
        file.setText(JSON.stringify(kept));
    }

    FileView {
        id: file
        path: Spot.stateDir + "/picks.json"
        blockLoading: true
        printErrors: false
        onLoaded: root.picks = JSON.parse(text())
    }
}
