import Quickshell
import Quickshell.Io
import QtQuick
import "js/search.js" as Search

// Bookmarks and notes, the sqlite databases in ~/.local/share/spotlight-data
// (synced through `just spotlight-export`/`spotlight-import`), read and written through the helper. Bookmarks
// open on Enter, notes are copied; Ctrl+E edits (notes open in nvim), Ctrl+R
// renames a note, Ctrl+X deletes. The Frequent tab lists the bookmarks picked
// most, the Categories tab their categories, and Enter opens all of a
// category's bookmarks. Forms run inside
// Spotlight's search field.
Scope {
    id: root
    property var host
    readonly property var filters: ["all", "frequent", "categories"]
    property string filter: "all"

    function cycleFilter() {
        filter = filters[(filters.indexOf(filter) + 1) % filters.length];
    }

    function load() {
        bookmarks.load();
        notes.load();
    }

    // the bookmarks' are categoryList's titles, sorted once a load already
    function categories(source) {
        if (source === bookmarks)
            return categoryList.map(item => item.title);
        return Spot.unique(source.items.map(entry => entry.category)).sort((a, b) => a.localeCompare(b));
    }

    // made once a load, not for every match at every keystroke; `order` is the
    // place in the list, by which matching() merges its two halves
    readonly property var bookmarkList: bookmarks.items.map((entry, order) => ({ key: "bookmark:" + entry.id, kind: "bookmark", store: root, entry, order, title: entry.title, hint: entry.category + " · " + entry.body.replace(/^https?:\/\/(www\.)?/, "").replace(/\/$/, ""), icon: "web-browser" }))
    readonly property var noteList: notes.items.map((entry, order) => ({ key: "note:" + entry.id, kind: "note", store: root, entry, order, title: entry.title, hint: entry.category, icon: "accessories-text-editor" }))

    // grouped in one pass over the bookmarks, not one per category
    readonly property var categoryList: {
        const urlsOf = Object.create(null);
        for (let index = 0; index < bookmarks.items.length; index++) {
            const entry = bookmarks.items[index];
            (urlsOf[entry.category] ?? (urlsOf[entry.category] = [])).push(entry.body);
        }
        return Object.keys(urlsOf).sort((a, b) => a.localeCompare(b)).map(category => {
            const urls = urlsOf[category];
            return { key: "bookmarkCategory:" + category, kind: "bookmarkCategory", store: root, urls, title: category, hint: urls.length + (urls.length === 1 ? " bookmark" : " bookmarks"), icon: "folder" };
        });
    }

    function categoryItems(tokens) {
        return categoryList.filter(item => Spot.matches(item.title, tokens));
    }

    function bookmarkItems(tokens) {
        return matching(bookmarkList, tokens);
    }

    function noteItems(tokens) {
        return matching(noteList, tokens);
    }

    // the items whose title and category match loosely or whose URL or note
    // text match exactly, in their order; each half keeps its answers (Search.matching).
    // Both halves follow the items' order, so their `order` merges them in
    // one walk over the matches alone
    function matching(items, tokens) {
        const named = Search.matching(items, "name", item => item.entry.name, tokens);
        const written = Search.matching(items, "haystack", item => item.entry.haystack, tokens, false);
        if (!written.length || !named.length)
            return named.length ? named : written;
        const merged = [];
        let fromNamed = 0, fromWritten = 0;
        while (fromNamed < named.length || fromWritten < written.length) {
            const next = named[fromNamed], other = written[fromWritten];
            if (!other || next && next.order < other.order) {
                merged.push(next);
                fromNamed++;
            } else {
                merged.push(other);
                if (next === other)
                    fromNamed++;
                fromWritten++;
            }
        }
        return merged;
    }

    // with the text each is found by folded once, so a keystroke only matches them
    readonly property var commandList: [
        { action: "add-bookmark", title: "Add Bookmark", icon: "bookmark-new" },
        { action: "create-note", title: "Create Note", icon: "document-new" },
        { action: "rename-bookmarks", title: "Rename Bookmark Category", icon: "folder" },
        { action: "rename-notes", title: "Rename Note Category", icon: "folder" }
    ].map(command => Object.assign({ key: "library:" + command.action, kind: "libraryCommand", store: root, text: Search.fold(command.title) }, command))

    function commandItems(tokens) {
        return Search.matching(commandList, "commands", item => item.text, tokens);
    }

    function describe(item) {
        if (item.kind === "bookmark")
            return { icon: item.icon, title: item.title, subtitle: item.entry.body, metadata: [["Category", item.entry.category]], actions: [["Enter", "Open"], ["Ctrl+C", "Copy URL"], ["Ctrl+E", "Edit"], ["Ctrl+X", "Delete"]] };
        if (item.kind === "bookmarkCategory")
            return { icon: item.icon, title: item.title, subtitle: item.hint, actions: [["Enter", "Open all"], ["Ctrl+C", "Copy URLs"]] };
        if (item.kind === "note")
            return { document: true, title: item.title, body: item.entry.body, markdown: true, metadata: [["Category", item.entry.category], ["Words", item.entry.words]], actions: [["Enter", "Copy"], ["Ctrl+E", "Edit text"], ["Ctrl+R", "Rename"], ["Ctrl+X", "Delete"]] };
        return { icon: item.icon, title: item.title, subtitle: item.action.includes("note") ? "Notes" : "Bookmarks", actions: [["Enter", "Run"]] };
    }

    // asks title and category, then opens the note, starting with `body`, in nvim
    function noteForm(body) {
        host.openForm({
            title: "Create Note",
            fields: [
                { key: "title", label: "Title", value: "" },
                { key: "category", label: "Category", value: "", options: categories(notes) }
            ],
            submit: values => {
                Spot.helperDetached(["note-add", values.title, values.category, body]);
                return true;
            }
        });
    }

    // `entry` without an id only prefills a new bookmark
    function bookmarkForm(title, entry) {
        host.openForm({
            title,
            fields: [
                { key: "url", label: "URL", value: entry?.body ?? (/^https?:\/\//.test(host.clipboardText) ? host.clipboardText : "") },
                { key: "title", label: "Title", value: entry?.title ?? "" },
                { key: "category", label: "Category", value: entry?.category ?? "", options: categories(bookmarks) }
            ],
            submit: values => {
                run(["bookmark-save", entry?.id ? String(entry.id) : "", values.url, values.title, values.category]);
                return false;
            }
        });
    }

    function renameCategoryForm(database, source) {
        host.openForm({
            title: "Rename Category",
            fields: [
                { key: "old", label: "Category", value: "", options: categories(source) },
                { key: "new", label: "New name", value: "" }
            ],
            submit: values => {
                run(["category-rename", database, values.old, values.new]);
                return false;
            }
        });
    }

    function activate(item, keys) {
        switch (item.kind) {
        case "bookmark":
            Spot.open(item.entry.body);
            return true;
        case "bookmarkCategory":
            item.urls.forEach(url => Spot.open(url));
            return true;
        case "note":
            Spot.copy(item.entry.body);
            return true;
        }
        switch (item.action) {
        case "add-bookmark":
            bookmarkForm("Add Bookmark", null);
            break;
        case "create-note":
            noteForm("");
            break;
        case "rename-bookmarks":
            renameCategoryForm("bookmarks", bookmarks);
            break;
        case "rename-notes":
            renameCategoryForm("notes", notes);
            break;
        }
        return false;
    }

    function copy(item) {
        Spot.copy(item.entry ? item.entry.body : item.urls ? item.urls.join("\n") : item.title);
    }

    function act(item, action) {
        if (item.kind === "bookmark" && (action === "edit" || action === "rename")) {
            bookmarkForm("Edit Bookmark", item.entry);
        } else if (item.kind === "note" && action === "edit") {
            Spot.helperDetached(["note-edit", String(item.entry.id)]);
            return true;
        } else if (item.kind === "note" && action === "rename") {
            host.openForm({
                title: "Rename Note",
                fields: [
                    { key: "title", label: "Title", value: item.entry.title },
                    { key: "category", label: "Category", value: item.entry.category, options: categories(notes) }
                ],
                submit: values => {
                    run(["note-rename", String(item.entry.id), values.title, values.category]);
                    return false;
                }
            });
        } else if (action === "delete") {
            run(["delete", item.kind === "bookmark" ? "bookmarks" : "notes", String(item.entry.id)]);
        }
        return false;
    }

    function indexed(output) {
        return JSON.parse(output).map(entry => Object.assign(entry, { name: Search.fold(`${entry.title} ${entry.category}`), haystack: Search.fold(`${entry.title} ${entry.category} ${entry.body}`) }));
    }

    function run(args) {
        Spot.call(args, (output, error) => {
            if (error)
                root.host.notify(error);
            bookmarks.reload();
            notes.reload();
        });
    }

    // listed again at every opening (~1 ms of Python, off this thread): an edit
    // in Ctrl+E's terminal or a new note must show at once
    Source {
        id: bookmarks
        maxAge: 0
        request: ["list", "bookmarks"]
        parse: output => root.indexed(output)
    }

    Source {
        id: notes
        maxAge: 0
        request: ["list", "notes"]
        parse: output => root.indexed(output)
    }
}
