import Quickshell
import QtQuick
import "js/search.js" as Search

// pass entries, listed by name and decrypted only when used: Enter copies the
// password for 30 s, Ctrl+Enter types it into the focused window.
Scope {
    id: root

    // the password only ever lives in shell variables and pipes, never in argv
    readonly property string passCopy: `
pw=$(pass show -- "$1") || { notify-send -u critical "pass" "Could not decrypt $1"; exit 1; }
pw=$(printf '%s\\n' "$pw" | head -n1)
printf %s "$pw" | wl-copy --sensitive --type text/plain
notify-send -i passwordsafe "Password copied for 30 seconds"
sleep 30
[ "$(wl-paste -n 2>/dev/null)" = "$pw" ] && wl-copy --clear && notify-send -i passwordsafe "Password cleared from the clipboard"`
    readonly property string passType: `
pw=$(pass show -- "$1") || { notify-send -u critical "pass" "Could not decrypt $1"; exit 1; }
printf '%s\\n' "$pw" | head -n1 | tr -d '\\n' | ${Spot.typing.text}`

    function load() {
        entries.load();
    }

    function items(tokens) {
        return Search.matching(entries.items, "passwords", item => item.text, tokens);
    }

    function describe(item) {
        return { icon: item.icon, title: item.title, subtitle: item.value, details: ["Stored in pass, decrypted only when used"], actions: [["Enter", "Copy password for 30 s"], ["Ctrl+Enter", "Type password"]] };
    }

    function activate(item, keys) {
        if (keys.ctrl)
            Spot.whenHidden(["sh", "-c", passType, "sh", item.value]);
        else
            Quickshell.execDetached(["sh", "-c", passCopy, "sh", item.value]);
        return true;
    }

    function copy(item) {
        Quickshell.execDetached(["sh", "-c", passCopy, "sh", item.value]);
    }

    Source {
        id: entries
        maxAge: 300000
        command: ["sh", "-c", 'cd "${PASSWORD_STORE_DIR:-$HOME/.password-store}" && find . -name "*.gpg" -printf "%P\\n" | sed "s/\\.gpg$//" | LC_ALL=C sort']
        // the items made once a listing
        parse: output => output.split("\n").filter(line => line)
            .map(entry => ({ key: "pass:" + entry, kind: "password", store: root, title: Spot.basename(entry), hint: Spot.dirname(entry), icon: "dialog-password", value: entry, text: Search.fold(entry) }))
    }
}
