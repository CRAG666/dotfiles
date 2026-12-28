import Quickshell
import Quickshell.Io
import QtQuick
import "js/search.js" as Search

// Clipboard history (cliphist) plus pinned entries kept by the helper, with
// image thumbnails decoded once into the cache and a text / image / link
// filter. Enter pastes into the focused window, Ctrl+P pins or unpins, Ctrl+X
// deletes.
Scope {
    id: root
    property var host
    readonly property var filters: ["all", "text", "image", "link"]
    property string filter: "all"
    property int thumbsReady: 0
    property string peekKey: ""
    property string peekText: ""
    readonly property string thumbDir: Spot.cacheDir + "/clip"

    function load() {
        history.load();
        pins.load();
    }

    function cycleFilter() {
        filter = filters[(filters.indexOf(filter) + 1) % filters.length];
    }

    function typeOf(text) {
        if (/^\[\[ binary data .*(png|jpe?g|webp|gif|bmp)/i.test(text))
            return "image";
        return /^https?:\/\/\S+$/.test(text.trim()) ? "link" : "text";
    }

    // the entries of the last cliphist list by line (deleted ones drop out at
    // the next), held in a plain object so a parse changes no property
    readonly property var parsed: ({ lines: Object.create(null) })

    function entryOf(line) {
        const tab = line.indexOf("\t");
        const preview = line.slice(tab + 1);
        const type = typeOf(preview);
        const image = type === "image" ? preview.match(/binary data (.+?) (\w+) (\d+x\d+)/) : null;
        const title = image ? `Image ${image[3]}` : preview;
        const hint = image ? `${image[2]} · ${image[1]}` : type === "link" ? "Link" : "";
        return { id: line.slice(0, tab), line, preview, type, image: !!image, format: image?.[2], title, hint, haystack: Search.fold(title + " " + hint) };
    }

    // the pinned rows, made once a load
    readonly property var pinList: pins.items.map(pin => {
        const type = pin.image ? "image" : typeOf(pin.text);
        return { key: "pin:" + pin.name, kind: "pin", store: root, section: "Pinned", pin, type, title: pin.image ? "Pinned image" : pin.text.split("\n")[0], hint: "Pinned", icon: pin.image ? "image-x-generic" : "edit-paste", thumb: pin.image ? "file://" + pin.path : "" };
    })

    // one row per history entry, made again when the history or its thumbs
    // change, so a keystroke hands the list the same rows
    readonly property var made: {
        void history.items;
        void thumbsReady;
        return Object.create(null);
    }

    // at most the 200 newest matches, of which the rows in sight and more
    // (host.depth, grown as the list scrolls), as the apps view lists them
    function items(tokens) {
        const shown = entry => (filter === "all" || entry.type === filter) && Spot.matches(entry.title + " " + (entry.hint ?? ""), tokens, false);
        const limit = Math.min(200, host.depth);
        const recent = Spot.take(Search.matching(history.items, "clipboard", entry => entry.haystack, tokens, false), entry => filter === "all" || entry.type === filter, limit + 1);
        const rows = [];
        for (let index = 0; index < recent.length && index < limit; index++) {
            const entry = recent[index];
            rows.push(made[entry.id] ?? (made[entry.id] = { key: "clip:" + entry.id, kind: "clip", store: root, section: "History", entry, type: entry.type, title: entry.title, hint: entry.hint, icon: entry.type === "image" ? "image-x-generic" : entry.type === "link" ? "web-browser" : "edit-paste", thumb: entry.image && thumbsReady ? `file://${thumbDir}/${entry.id}` : "" }));
        }
        const list = pinList.filter(shown).concat(rows);
        list.more = limit < 200 && recent.length > limit;
        return list;
    }

    function describe(item) {
        const actions = [["Enter", "Paste"], ["Ctrl+C", "Copy"], ["Ctrl+P", item.kind === "pin" ? "Unpin" : "Pin"], ["Ctrl+X", "Delete"]];
        if (item.type === "image")
            return { image: item.thumb, title: item.title, subtitle: item.hint, actions };
        const text = item.kind === "pin" ? item.pin.text : peekKey === item.key ? peekText : item.entry.preview;
        return { body: text, metadata: [["Type", item.type === "link" ? "Link" : "Text"], ["Pinned", item.kind === "pin" ? "Yes" : "No"]], actions };
    }

    function peek(item) {
        if (item.kind !== "clip" || item.type === "image")
            return;
        peekKey = item.key;
        peekText = "";
        Spot.call(["clip-peek", item.entry.id], (output, error) => {
            // a later selection's, or an entry deleted since
            if (!error && peekKey === item.key)
                peekText = JSON.parse(output);
        });
    }

    // `paste` sends the paste shortcut once the content is on the clipboard.
    // wl-copy is told the type: guessing takes it up to 350 ms, and code it takes
    // for something else is not offered as text
    function toClipboard(item, paste) {
        const type = item.type !== "image" ? "text/plain" : item.entry?.format ? "image/" + item.entry.format : "";
        const target = type && ` --type ${type}`;
        const source = item.kind === "pin" ? `wl-copy${target} < "$1"` : `cliphist decode "$1" | wl-copy${target}`;
        const argument = item.kind === "pin" ? item.pin.path : item.entry.id;
        if (paste)
            Spot.whenHidden(() => ["sh", "-c", source + "\n" + Spot.pasteKeys(), "sh", argument]);
        else
            Quickshell.execDetached(["sh", "-c", source, "sh", argument]);
    }

    function activate(item) {
        toClipboard(item, true);
        return true;
    }

    function copy(item) {
        toClipboard(item, false);
    }

    function pin(args) {
        Spot.call(args, (output, error) => {
            if (error)
                root.host.notify(error);
            pins.reload();
        });
    }

    function act(item, action) {
        if (action === "pin")
            pin(item.kind === "pin" ? ["pin-remove", item.pin.name] : ["pin-add", item.entry.id]);
        else if (action === "delete" && item.kind === "pin")
            pin(["pin-remove", item.pin.name]);
        else if (action === "delete")
            job.run(["sh", "-c", 'printf "%s\\n" "$1" | cliphist delete', "sh", item.entry.line], () => history.reload());
        return false;
    }

    Source {
        id: history
        maxAge: 0
        command: ["cliphist", "list"]
        // a line never changes (cliphist's ids only grow), so the entries of the
        // last list are kept by line and only what was copied since is parsed
        parse: output => {
            const known = root.parsed.lines;
            const kept = Object.create(null);
            const entries = [];
            const lines = output.split("\n");
            for (let index = 0; index < lines.length; index++) {
                const line = lines[index];
                if (!line.includes("\t"))
                    continue;
                const entry = known[line] ?? root.entryOf(line);
                kept[line] = entry;
                entries.push(entry);
            }
            root.parsed.lines = kept;
            return entries;
        }
        // not for the empty list it starts with: that would delete every thumb
        onItemsChanged: if (loadedAt) thumbs.refresh()
    }

    Source {
        id: pins
        request: ["pins"]
    }

    // decodes every image entry not cached yet and drops thumbs of deleted ones
    Process {
        id: thumbs
        function refresh() {
            exec(["sh", "-c", `dir=$1; shift; mkdir -p "$dir"
ls "$dir" | grep -Fxv "$(printf '%s\\n' "$@")" | while read -r file; do rm -f "$dir/$file"; done
for id in "$@"; do [ -s "$dir/$id" ] || cliphist decode "$id" > "$dir/$id"; done`, "sh", root.thumbDir, ...history.items.filter(entry => entry.type === "image").map(entry => entry.id)]);
        }
        onExited: root.thumbsReady++
    }

    Process {
        id: job
        property var afterwards: () => {}
        function run(command, after) {
            afterwards = after;
            exec(command);
        }
        stderr: StdioCollector {
            id: jobErrors
        }
        onExited: exitCode => {
            if (exitCode !== 0)
                root.host.notify(jobErrors.text.trim() || `Failed with code ${exitCode}`);
            afterwards();
        }
    }
}
