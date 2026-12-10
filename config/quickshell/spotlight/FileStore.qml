import Quickshell
import QtQuick
import qs
import "js/search.js" as Search

// Files and folders under ~. With nothing typed: recent files (spotlight-recent,
// from recent/: opened from Spotlight or GTK apps, or saved lately), the home
// folders, then zoxide's frequent folders; typing: recent and frequent matches
// first, then fd over ~ (other file systems, like rclone mounts, are skipped;
// accents are ignored). Documents are also searched
// by their text, through an SQLite index of ~/Documents, ~/Desktop and
// ~/Downloads that the helper brings up to date at most once an hour. The
// preview, as yazi's, lists a folder or an archive, shows the head of a text
// file or what `file` says of a binary one, or a thumbnail: an image, a PDF's
// or Typst document's first page, an EPUB's or song's cover, a video's frame
// or a font's sample. Spotlight's filters narrow the
// search: "kind:pdf" (image, video, audio, archive, folder or any extension),
// "modified:today|week|month|year" or "modified:3d", "in:~/Documents". The
// newest file in ~/Downloads leads the view. Ctrl+K moves a file. A typed path
// ("~/Doc", "/etc/") browses its folder: → enters a folder, ← goes up. Ctrl+B
// gathers files in a buffer, whose actions lead the view while it holds any.
Scope {
    id: root
    property var host
    property string query: ""   // fd runs on it, debounced; "" clears the hits
    property string contentQuery: ""   // the index is searched for it, debounced
    property var found: []
    property var contentHits: []
    property double indexedAt: 0
    readonly property var frequentPaths: frequent.items.map(entry => entry.path)
    property string peekKey: ""
    property string peekText: ""
    property bool peekStyled: false   // peekText is bat's colours as StyledText
    property string peekThumb: ""
    property var peekFacts: []
    property var buffer: []   // paths gathered with Ctrl+B, acted on together
    readonly property var buffered: {
        const index = Object.create(null);
        for (const path of buffer)
            index[path] = true;
        return index;
    }
    property var listing: ({ dir: "", entries: [] })   // the folder a typed path browses
    readonly property string browseDir: isPath(query) ? expand(query.slice(0, query.lastIndexOf("/") + 1)) : ""
    readonly property var imageTypes: ["png", "jpg", "jpeg", "gif", "webp", "bmp", "svg", "avif", "heic", "heif", "jxl", "tif", "tiff"]
    // the images Qt has plugins for here, drawn from the file itself
    readonly property var drawnTypes: ["png", "jpg", "jpeg", "gif", "bmp", "svg"]
    readonly property var videoTypes: ["mp4", "mkv", "webm", "mov", "avi"]
    readonly property var audioTypes: ["mp3", "flac", "ogg", "wav", "m4a", "opus"]
    readonly property var archiveTypes: ["zip", "tar", "gz", "tgz", "bz2", "xz", "zst", "7z", "rar", "iso", "deb", "rpm"]
    readonly property var fontTypes: ["ttf", "otf", "woff", "woff2"]
    readonly property var kinds: ({ image: imageTypes, video: videoTypes, audio: audioTypes, archive: archiveTypes })
    // what the helper previews of each extension (helper/peek.py); any other
    // file is "file", text or not by its bytes
    readonly property var peekKinds: {
        const peekKinds = Object.assign(Object.create(null), { pdf: "pdf", epub: "epub", typ: "typst" });
        for (const [kind, types] of [["image", imageTypes], ["video", videoTypes], ["audio", audioTypes], ["archive", archiveTypes], ["font", fontTypes], ["", drawnTypes]])
            for (const type of types)
                peekKinds[type] = kind;
        return peekKinds;
    }


    // zoxide's folders alone, for the views that only offer them (Herdr's forms)
    function loadFrequent() {
        frequent.load();
    }

    function load() {
        frequent.load();
        homeDirs.load();
        recent.load();
        latestDownload.load();
        indexContents();
    }

    // the contents view needs the index alone, not the folders and downloads load() lists
    function indexContents() {
        if (Date.now() - indexedAt > 3600000) {
            indexedAt = Date.now();
            Quickshell.execDetached(["flock", "-n", Spot.cacheDir + "/index.lock", "nice", "-n", "19", "sh", "-c", 'out=$(python3 "$@" 2>&1) || notify-send -u critical "Spotlight index" "$out"', "sh", Spot.helper, "index-contents"]);
        }
    }

    function isPath(text) {
        return /^(~\/|\/)/.test(text);
    }

    function expand(path) {
        return path.replace(/^~(?=\/)/, Spot.home);
    }

    // the folder of a typed path, filtered by what follows its last "/" (hidden
    // entries only for a filter starting with "."), folders first; the listing
    // is sorted once as it arrives, so each keystroke only filters it. The rows
    // in sight and more are listed (host.depth, grown as the list scrolls), as
    // the apps view lists them, each made once a listing
    function browseSections(raw) {
        const filter = raw.slice(raw.lastIndexOf("/") + 1);
        const tokens = Search.tokens(filter);
        const dir = expand(raw.slice(0, raw.lastIndexOf("/") + 1));
        const entries = listing.dir === dir ? listing.entries : [];
        const hidden = filter.startsWith(".");
        const limit = host.depth;
        const kept = Spot.take(Search.matching(entries, "browse", entry => entry.folded, tokens), entry => hidden || !entry.hidden, limit + 1);
        const shown = [];
        for (let index = 0; index < kept.length && index < limit; index++) {
            const entry = kept[index];
            shown.push(browseMade[entry.path] ?? (browseMade[entry.path] = fileItem(entry.path, entry.isDir, "")));
        }
        shown.more = kept.length > limit;
        return [["Buffer", bufferItems(tokens)], [Spot.tilde(dir), shown]];
    }

    // the browsed folder's rows by path, made again with each listing and
    // buffer change (a buffered file's hint says so)
    readonly property var browseMade: {
        void listing;
        void buffered;
        return Object.create(null);
    }

    // ← at the end of a browsed path: its parent folder
    function parentPath(text) {
        const dir = expand(text).replace(/\/$/, "");
        return Spot.tilde(dir.slice(0, dir.lastIndexOf("/") + 1) || "/");
    }

    function bufferItems(tokens) {
        if (!buffer.length)
            return [];
        const count = buffer.length === 1 ? "1 file" : `${buffer.length} files`;
        return [["move", `Move ${count} to…`, "folder-move"], ["copy", `Copy ${count} to…`, "edit-copy"], ["open", `Open ${count}`, "document-open"], ["trash", `Move ${count} to Trash`, "user-trash"], ["paths", buffer.length === 1 ? "Copy Path" : "Copy Paths", "edit-paste"], ["clear", "Clear Buffer", "edit-clear"]]
            .filter(([, title]) => Spot.matches(title + " buffer", tokens))
            .map(([action, title, icon]) => ({ key: "buffer:" + action, kind: "buffer", store: root, action, title, hint: count, icon, confirm: action === "trash" }));
    }

    function sections(tokens, everything) {
        return everything ? searchSections(tokens, true) : [["Buffer", bufferItems(tokens)], ...searchSections(tokens, false)];
    }

    function searchSections(tokens, everything) {
        const words = tokens.filter(token => !/^(kind|modified|in):/.test(token));
        if (words.length < tokens.length)
            return [["Files", found.slice(0, everything ? 6 : 60)]];
        const download = Spot.matches("latest download downloads", tokens) ? downloadItems() : [];
        if (!tokens.length)
            return everything ? [] : [["Latest Download", downloadItems()], ["Recent", recentItems([], 9).filter(item => item.path !== latestDownload.items?.path).slice(0, 8)], ["Home", homeDirs.items.map(path => fileItem(path, true, ""))], ["Frequent", frequentItems([], 12)]];
        const shown = Object.create(null);
        const unseen = items => items.filter(item => !(item.path in shown) && (shown[item.path] = true));
        const recentHits = unseen(recentItems(tokens, everything ? 3 : 6));
        const frequentHits = unseen(frequentItems(tokens, everything ? 3 : 6));
        const fileHits = Spot.take(Search.matching(found, "found", file => file.folded, tokens, false), file => !(file.path in shown) && (shown[file.path] = true), everything ? 6 : 60);
        return [["Latest Download", download], ["Recent", recentHits], ["Frequent", frequentHits], ["Files", fileHits]];
    }

    function downloadItems() {
        const latest = latestDownload.items;
        return latest?.path ? [Object.assign(fileItem(latest.path, false, Spot.ago(latest.modified)), { key: "latest-download" })] : [];
    }

    // the words to match, and fd's arguments and folder for the filters among them
    function search(query) {
        const words = [];
        const args = [];
        let folder = Spot.home;
        for (const word of query.split(/\s+/).filter(word => word)) {
            const filter = word.match(/^(kind|modified|in):(\S+)$/i);
            if (!filter) {
                words.push(word);
                continue;
            }
            const value = filter[2].toLowerCase();
            switch (filter[1].toLowerCase()) {
            case "kind":
                if (value === "folder")
                    args.push("--type", "d");
                else
                    for (const type of kinds[value] ?? [value])
                        args.push("--extension", type);
                break;
            case "modified":
                args.push("--changed-within", value === "today" ? Qt.formatDate(new Date(), "yyyy-MM-dd") + " 00:00:00" : ({ week: "7d", month: "30d", year: "365d" })[value] ?? value);
                break;
            default:
                folder = filter[2].replace(/^~/, Spot.home);
            }
        }
        // a folder's time changes with whatever changes inside it, so dates look at files
        if (args.includes("--changed-within") && !args.includes("--type"))
            args.push("--type", "f");
        return { text: words.join(" "), args, folder, filtered: args.length > 0 || folder !== Spot.home };
    }

    // made once an answer, so the keystrokes before the next one remake no rows
    readonly property var contentList: contentHits.map(hit => Object.assign(fileItem(hit.path, false, hit.page ? "p. " + hit.page : ""), { key: "content:" + hit.path, page: hit.page, snippet: hit.snippet }))

    // the rows in sight and more (host.depth, grown as the list scrolls), as
    // the apps view lists them
    function contentItems() {
        const list = contentList.slice(0, host.depth);
        list.more = list.length < contentList.length;
        return list;
    }

    function recentItems(tokens, limit) {
        return Search.matching(recent.items, "recent", entry => entry.folded, tokens, false).slice(0, limit)
            .map(entry => fileItem(entry.path, entry.isDir, Spot.tilde(Spot.dirname(entry.path))));
    }

    // zoxide's most visited directories, best first
    function frequentItems(tokens, limit) {
        return Search.matching(frequent.items, "frequent", entry => entry.folded, tokens, false).slice(0, limit)
            .map(({ path }) => fileItem(path, true, Spot.tilde(Spot.dirname(path))));
    }

    function fileItem(path, isDir, hint) {
        const name = Spot.basename(path);
        return { key: "file:" + path, kind: "file", store: root, path, isDir, title: name, hint: path in buffered ? "● Buffer" : hint, icon: fileIcon(name, isDir) };
    }

    function extension(name) {
        const dot = name.lastIndexOf(".");
        return dot > 0 ? name.slice(dot + 1).toLowerCase() : "";
    }

    // extension → the icon of its files
    readonly property var typeIcons: {
        const icons = Object.assign(Object.create(null), { pdf: "application-pdf" });
        const groups = [[imageTypes, "image-x-generic"], [videoTypes, "video-x-generic"], [audioTypes, "audio-x-generic"], [archiveTypes, "package-x-generic"]];
        for (let group = 0; group < groups.length; group++)
            for (let index = 0; index < groups[group][0].length; index++)
                icons[groups[group][0][index]] = groups[group][1];
        return icons;
    }

    function fileIcon(name, isDir) {
        return isDir ? "folder" : typeIcons[extension(name)] ?? "text-x-generic";
    }

    // fd has no accent folding, so every vowel, n and c also match their accented
    // forms, whether precomposed or followed by combining marks (as macOS and
    // Google Drive write names): "cancion" finds "Canción"
    function accentPattern(token) {
        const variants = { a: "aáàâäã", e: "eéèêë", i: "iíìîï", o: "oóòôöõ", u: "uúùûü", n: "nñ", c: "cç" };
        return [...token].map(letter => (variants[letter] ? `[${variants[letter]}]` : letter.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")) + "\\p{M}*").join("");
    }

    // fd's matching lines, names starting with the first word first, then
    // names holding it, then the rest, each shortest path first: an item is
    // made only for a match, and the order is a counting sort on (rank,
    // length), so equal ones keep fd's order (V4's sort would shuffle them)
    function rank(output, query) {
        const tokens = Search.tokens(query);
        const first = tokens[0] ?? "";
        const lines = output.split("\n");
        const files = [];
        let longest = 0;
        for (let index = 0; index < lines.length; index++) {
            const line = lines[index];
            if (!line)
                continue;
            const isDir = line.endsWith("/");
            const path = isDir ? line.slice(0, -1) : line;
            const folded = Search.fold(path);
            if (!Spot.matchesFolded(folded, tokens, false))
                continue;
            const name = Search.fold(Spot.basename(path));
            const rank = name.startsWith(first) ? 0 : name.includes(first) ? 1 : 2;
            files.push(Object.assign(fileItem(path, isDir, ""), { folded, rank }));
            longest = Math.max(longest, path.length);
        }
        const buckets = [];
        for (let index = 0; index < files.length; index++) {
            const at = files[index].rank * (longest + 1) + files[index].path.length;
            (buckets[at] ?? (buckets[at] = [])).push(files[index]);
        }
        const ranked = [];
        for (let at = 0; at < buckets.length; at++)
            if (buckets[at])
                for (let index = 0; index < buckets[at].length; index++)
                    ranked.push(buckets[at][index]);
        return ranked;
    }

    function describe(item) {
        if (item.kind === "buffer")
            return { icon: item.icon, title: item.title, body: buffer.map(path => Spot.tilde(path)).join("\n"), mono: true, metadata: [["Files", buffer.length]], actions: [["Enter", item.title]] };
        const peeked = peekKey === item.key;
        const type = extension(item.title);
        const kind = item.isDir ? "Folder" : type ? type.toUpperCase() + " file" : "File";
        const image = drawnTypes.includes(type) ? "file://" + item.path : peeked && peekThumb ? "file://" + peekThumb : "";
        const body = item.snippet ? item.snippet : peeked ? peekText : "";
        // a text's head (or what `file` says) fills the pane instead of the icon, as in yazi
        const icon = item.isDir || type in peekKinds ? item.icon : "";
        return { image, icon, styled: !item.snippet && peeked && peekStyled, metadata: [["Name", item.title], ["Where", Spot.tilde(Spot.dirname(item.path))], ["Kind", kind], ["Page", item.page || ""], ...(peeked ? peekFacts : [])], body, mono: !item.snippet, actions: [["Enter", "Open"], ["Ctrl+Enter", "Show in folder"], ["Ctrl+C", "Copy path"], ["Ctrl+B", item.path in buffered ? "Remove from buffer" : "Add to buffer"], ["", "Move to…", "move"]] };
    }

    // the size and modification time, the thumbnail (made once into the cache),
    // a PDF's page count or a video's or song's duration and tags, and a
    // folder's or archive's first entries or a file's head (highlighted by bat
    // in the eyes theme Spotlight wears), from the resident helper (helper/peek.py)
    function peek(item) {
        peekKey = item.key;
        peekText = "";
        peekStyled = false;
        peekThumb = "";
        peekFacts = [];
        const kind = item.isDir ? "" : peekKinds[extension(item.title)] ?? "file";
        Spot.call(["peek", item.path, kind, Spot.cacheDir + "/thumbs", Theme.eyesDark ? "eyes-dark" : "eyes"], (output, error) => {
            // a later selection's, or a file gone since it was listed
            if (error || peekKey !== item.key)
                return;
            const peeked = JSON.parse(output);
            // a folder's content is its first entries, counted
            const entries = item.isDir ? peeked.content.split("\n").filter(line => line).length : 0;
            const size = item.isDir ? `${entries}${entries === 40 ? "+" : ""} ${entries === 1 ? "item" : "items"}` : Spot.formatSize(peeked.bytes);
            const facts = peeked.facts.map(([label, value]) => [label, label === "Duration" && value ? duration(Number(value)) : value]);
            peekFacts = [[item.isDir ? "Contents" : "Size", size], ["Modified", Spot.dateTime(peeked.modified * 1000)]].concat(facts);
            peekThumb = peeked.thumb;
            peekText = peeked.content;
            peekStyled = peeked.styled;
        });
    }

    function duration(seconds) {
        const whole = Math.round(seconds);
        const clock = [Math.floor(whole / 60) % 60, whole % 60].map(part => String(part).padStart(2, "0")).join(":");
        return whole >= 3600 ? Math.floor(whole / 3600) + ":" + clock : clock.replace(/^0/, "");
    }

    function activate(item, keys) {
        if (item.kind === "buffer")
            return runBuffer(item.action);
        Spot.open(keys.ctrl ? Spot.dirname(item.path) : item.path);
        return true;
    }

    function runBuffer(action) {
        const paths = buffer;
        switch (action) {
        case "move":
        case "copy":
            transferForm(paths, action === "copy");
            return false;
        case "open":
            paths.forEach(path => Spot.open(path));
            break;
        case "trash":
            Quickshell.execDetached(["gio", "trash", "--", ...paths]);
            break;
        case "paths":
            Spot.copy(paths.join("\n"));
            break;
        }
        buffer = [];
        return action !== "clear";
    }

    // asks the folder, then moves (or copies) the files there, never over one
    function transferForm(paths, copy) {
        host.openForm({
            title: `${copy ? "Copy" : "Move"} ${paths.length === 1 ? Spot.basename(paths[0]) : paths.length + " files"}`,
            fields: [{ key: "folder", label: "Folder", value: "", options: homeDirs.items.map(path => Spot.tilde(path)) }],
            submit: values => {
                Quickshell.execDetached(["sh", "-c", `verb=$1 dest=$2
shift 2
mkdir -p "$dest" || exit
moved=0
for file; do
    if [ -e "$dest/\${file##*/}" ]; then
        notify-send -u critical Spotlight "\${dest##*/} already has \${file##*/}"
    elif ${copy ? "cp -r" : "mv"} -- "$file" "$dest"/; then
        moved=$((moved + 1))
    fi
done
notify-send -t 3000 -i folder "$verb to \${dest##*/}" "$moved of $# files"`, "sh", copy ? "Copied" : "Moved", values.folder.trim().replace(/^~/, Spot.home), ...paths]);
                const moved = Object.create(null);
                for (let index = 0; index < paths.length; index++)
                    moved[paths[index]] = true;
                buffer = buffer.filter(path => !(path in moved));
                recent.reload();
                latestDownload.reload();
                return true;
            }
        });
    }

    function copy(item) {
        Spot.copy(item.path);
    }

    function act(item, action) {
        if (item.kind !== "file")
            return false;
        if (action === "move") {
            transferForm([item.path], false);
        } else if (action === "buffer") {
            const had = item.path in buffered;
            buffer = had ? buffer.filter(path => path !== item.path) : buffer.concat(item.path);
            host.notify(`${had ? "Removed from" : "Added to"} the buffer (${buffer.length})`);
        }
        return false;
    }

    Source {
        id: frequent
        maxAge: 60000
        command: ["zoxide", "query", "--list"]
        parse: output => output.split("\n").filter(path => path && path !== Spot.home).map(path => ({ path, folded: Search.fold(path) }))
    }

    Source {
        id: homeDirs
        maxAge: 300000
        command: ["find", Spot.home, "-mindepth", "1", "-maxdepth", "1", "-type", "d", "-not", "-name", ".*"]
        parse: output => output.split("\n").filter(path => path).sort((a, b) => a.localeCompare(b))
    }

    Source {
        id: recent
        maxAge: 60000
        command: ["spotlight-recent"]
        parse: output => JSON.parse(output).map(entry => Object.assign(entry, { folded: Search.fold(entry.path) }))
    }

    // the newest finished download, { modified (ms), path } or null, from the
    // resident helper (helper/system_state.py); browsers' partial files are
    // left out
    Source {
        id: latestDownload
        maxAge: 5000
        request: ["latest-download"]
    }

    Lookup {
        query: root.query
        // fd answers in 15-45 ms and a newer query stops it
        interval: 50
        command: query => {
            if (root.isPath(query))
                return null;
            const wanted = root.search(query);
            return !wanted.filtered && query.length < 2 ? null : ["fd", "--one-file-system", "--ignore-case", "--absolute-path", "--max-results", "200", ...wanted.args, "--", root.accentPattern(Search.tokens(wanted.text)[0] ?? ""), wanted.folder];
        }
        onDone: output => root.found = root.rank(output, root.search(root.query).text)
    }

    Lookup {
        query: root.browseDir
        interval: 0
        command: dir => dir ? ["find", dir, "-mindepth", "1", "-maxdepth", "1", "-printf", "%Y\t%p\n"] : null
        onDone: output => root.listing = { dir: root.browseDir, entries: output.split("\n").filter(line => line).map(line => {
            const name = Spot.basename(line.slice(2));
            return { isDir: line[0] === "d", path: line.slice(2), name, folded: Search.fold(name), hidden: name.startsWith(".") };
        }).sort((a, b) => b.isDir - a.isDir || a.name.localeCompare(b.name)) }
    }

    Lookup {
        query: root.contentQuery
        interval: 50
        helper: true
        command: query => query.length < 3 ? null : ["contents", query]
        onDone: output => root.contentHits = output.trim() ? JSON.parse(output) : []
    }
}
