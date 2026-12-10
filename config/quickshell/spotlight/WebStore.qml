import Quickshell
import QtQuick
import "js/search.js" as Search

// Pages for the browser: whatever looks like a URL, quicklinks from
// spotlight.json ("yt lofi" fills YouTube's {query}; a group opens every page),
// your GitHub repositories (gh, listed once the query has two characters) and
// a web search.
Scope {
    id: root
    property var host

    function load() {
        repos.load();
    }

    function urlItems(text) {
        let url = "";
        if (/^https?:\/\/\S+$/.test(text))
            url = text;
        else if (/^(www\.)?[\w-]+(\.[\w-]+)*\.(com|org|net|io|dev|app|ai|co|mx|edu|gov|me|xyz)(\/\S*)?$/i.test(text))
            url = "https://" + text;
        return url ? [{ key: "url", kind: "url", store: root, title: url, icon: "web-browser", urls: [url] }] : [];
    }

    // each quicklink, whether it searches, and the text it is found by folded:
    // made once a config, so a keystroke only filters them
    readonly property var quicklinks: host.userConfig.quicklinks.map(link => ({ link, searchable: (link.url ?? "").includes("{query}"), text: Search.fold(link.name + " " + link.keyword) }))
    // keyword → the first quicklink with it that searches
    readonly property var searchByKeyword: {
        const found = Object.create(null);
        for (let index = 0; index < quicklinks.length; index++)
            if (quicklinks[index].searchable && !(quicklinks[index].link.keyword in found))
                found[quicklinks[index].link.keyword] = quicklinks[index].link;
        return found;
    }

    // a keyword and text fill the link's {query}; a name match opens the link,
    // its home page, or every page of a group
    function quicklinkItems(tokens, raw) {
        const words = raw.split(/\s+/);
        const keyword = words[0].toLowerCase();
        const rest = words.slice(1).join(" ");
        const hits = [];
        for (let index = 0; index < quicklinks.length; index++) {
            const link = quicklinks[index].link;
            const opener = link.open ?? host.userConfig.browser;
            const searchable = quicklinks[index].searchable;
            if (rest && searchable && link.keyword === keyword)
                hits.unshift({ key: "link:" + link.name, kind: "quicklink", store: root, lead: true, title: `${link.name}: “${rest}”`, hint: link.keyword, icon: "web-browser", urls: [link.url.replace("{query}", encodeURIComponent(rest))], opener });
            else if (Spot.matchesFolded(quicklinks[index].text, tokens))
                hits.push({ key: "link:" + link.name, kind: "quicklink", store: root, title: link.name, hint: link.urls ? `${link.urls.length} links` : link.keyword, icon: "web-browser", urls: link.urls ?? [searchable ? link.home ?? link.url.replace("{query}", "") : link.url], opener });
        }
        return hits;
    }

    // made once a load, not for every match at every keystroke
    readonly property var repoList: repos.items.map(repo => ({ key: "repo:" + repo.nameWithOwner, kind: "repo", store: root, repo, title: repo.nameWithOwner, hint: repo.isPrivate ? "Private" : "", icon: "github", urls: [repo.url] }))

    function repoItems(tokens) {
        return Search.matching(repoList, "repos", item => item.repo.text, tokens);
    }

    // a search of `text` with a quicklink that searches
    function searchWith(link, text) {
        return { key: "fallback:" + link.keyword, kind: "quicklink", store: root, title: `Search ${link.name} for “${text}”`, hint: link.keyword, icon: "web-browser", urls: [link.url.replace("{query}", encodeURIComponent(text))], opener: link.open ?? host.userConfig.browser };
    }

    // a fallback that searches the quicklink with this keyword
    function fallbackItems(keyword, text) {
        const link = searchByKeyword[keyword];
        return link ? [searchWith(link, text)] : [];
    }

    // a search of every quicklink that searches, for a text; a keyword two of
    // them share searches the first, as fallbackItems does
    function queryItems(text) {
        const found = [];
        for (let index = 0; index < quicklinks.length; index++)
            if (quicklinks[index].searchable)
                found.push(searchWith(searchByKeyword[quicklinks[index].link.keyword], text));
        return found;
    }

    function searchItems(text) {
        return [{ key: "web", kind: "web", store: root, title: `Search the web for “${text}”`, icon: "web-browser", value: text, urls: [host.userConfig.webSearch.replace("{query}", encodeURIComponent(text))] }];
    }

    function describe(item) {
        switch (item.kind) {
        case "quicklink":
            return { icon: item.icon, title: item.title, subtitle: item.urls.length > 1 ? `${item.urls.length} links` : item.urls[0], body: item.urls.length > 1 ? item.urls.join("\n") : "", actions: [["Enter", item.urls.length > 1 ? "Open all" : "Open"], ["Ctrl+C", "Copy URLs"]] };
        case "repo":
            return { icon: item.icon, title: item.title, subtitle: item.repo.description ?? "", metadata: [["Stars", item.repo.stargazerCount], ["Visibility", item.repo.isPrivate ? "Private" : "Public"], ["Updated", new Date(item.repo.updatedAt).toLocaleDateString(Qt.locale(), Locale.ShortFormat)]], actions: [["Enter", "Open on GitHub"], ["Ctrl+C", "Copy URL"]] };
        case "url":
            return { icon: item.icon, title: item.title, subtitle: "Open in your browser", actions: [["Enter", "Open"], ["Ctrl+C", "Copy URL"]] };
        default:
            return { icon: item.icon, title: item.title, subtitle: "Search the web", actions: [["Enter", "Search"]] };
        }
    }

    function activate(item, keys) {
        Quickshell.execDetached([...(item.opener ?? host.userConfig.browser), ...item.urls]);
        return true;
    }

    function copy(item) {
        Spot.copy(item.value ?? item.urls.join("\n"));
    }

    Source {
        id: repos
        maxAge: 600000
        command: ["gh", "repo", "list", "--limit", "300", "--json", "nameWithOwner,description,url,isPrivate,stargazerCount,updatedAt"]
        parse: output => output.trim() ? JSON.parse(output).map(repo => Object.assign(repo, { text: Search.fold(repo.nameWithOwner + " " + (repo.description ?? "")) })) : []
    }
}
