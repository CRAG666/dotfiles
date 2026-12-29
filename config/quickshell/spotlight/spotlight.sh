#!/bin/sh
# Toggle Spotlight, opening it in an optional mode (clipboard, windows, commands,
# passwords, bookmarks, notes, quicklinks, marks, run, ...) or the fullscreen
# app launcher ("launcher"). Both live in the shell's process (shell.qml),
# resident and hidden between uses: a toggle is one line written to Spotlight's
# fifo (qs ipc when nothing reads the fifo), and the first one starts the shell
# ("start" only starts it, at login). "mark-add" asks for a mark for the focused
# window (scroll's lua/toggle_mark.lua, on $mod+i), "block-name" for a name for
# its block (newm, on $mod+r).
# Compositor keybindings run with a bare PATH, so pi, jq and eyes-theme are put
# back on it for the resident instance, and nvim for the terminals it opens.
# mise's shims go after the system's: python3 through its shim starts in 53 ms,
# /usr/bin/python3 in 13.
# It runs as `quickshell`, not `qs`: CachyOS's ananicy rules renice `qs` to 10
# like a background service, and every key press would wait behind real work.
fifo="${XDG_RUNTIME_DIR:-/tmp}/spotlight.fifo"
mode="${1:-}"

if [ "$mode" != start ]; then
    # only shell builtins: Spotlight's pid must still be a quickshell process,
    # which keeps the fifo open, so the write cannot block
    if read -r pid 2>/dev/null < "$fifo.pid" && read -r name 2>/dev/null < "/proc/$pid/comm" && [ "$name" = quickshell ] && [ -p "$fifo" ]; then
        printf 'toggle %s\n' "$mode" > "$fifo"
        exit 0
    fi
    qs ipc call spotlight toggle "$mode" > /dev/null 2>&1 && exit 0
fi

mkdir -p "${XDG_STATE_HOME:-$HOME/.local/state}/spotlight"
export PATH="$HOME/.local/bin:$HOME/.local/share/bob/nvim-bin:$PATH:$HOME/.local/share/mise/shims"
quickshell -n -d > /dev/null 2>&1
[ "$mode" = start ] && exit 0
for _ in $(seq 50); do
    qs ipc call spotlight toggle "$mode" > /dev/null 2>&1 && exit 0
    sleep 0.05
done
echo "spotlight.sh: Spotlight did not start within 5s" >&2
exit 1
