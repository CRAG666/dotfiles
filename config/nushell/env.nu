# gpg: the agent needs the current terminal for pinentry (pass, git sign…).
if (is-terminal --stdin) { $env.GPG_TTY = ('/proc/self/fd/0' | path expand) }

$env.PROMPT_INDICATOR_VI_INSERT = ""
$env.PROMPT_INDICATOR_VI_NORMAL = ""

# PATH as a list (nushell): prepend custom directories.
let zsh_paths = [
    $"($env.HOME)/.local/bin",
    $"($env.HOME)/.dotnet/tools",
    $"($env.HOME)/.local/share/bob/nvim-bin",
    $"($env.HOME)/.local/share/mise/shims",
    $"($env.HOME)/.local/share/nvim/mason/bin",
]
$env.PATH = ($zsh_paths | append $env.PATH)
$env.CARAPACE_BRIDGES = 'zsh,fish,bash,inshellisense'
$env.CARAPACE_MATCH = 1

# >>> load-shared-env >>>
def --env load-shared-env [file: path] {
    open --raw $file
    | lines
    | where {|l| not ($l | str trim | str starts-with '#') and ($l | str contains '=') }
    | parse --regex '^\s*(?<key>[^=]+?)\s*=\s*(?<value>.*)$'
    | reduce --fold {} {|row, acc|
        let v = ($row.value
            | str trim --char '"'
            | str replace --all '${HOME}' $env.HOME
            | str replace --all '${USER}' $env.USER)
        $acc | upsert ($row.key | str trim) $v
    }
    | load-env
}
$env.DOT_DIR = ($nu.env-path | path expand | path dirname | path dirname | path dirname)
try { load-shared-env $"($env.DOT_DIR)/config/shell/vars.env" }
try { load-shared-env $"($env.DOT_DIR)/config/shell/colors.env" }
# <<< load-shared-env <<<

# Caches are rebuilt when a source is newer. The tools come from pacman, whose local database
# directory changes on every install or upgrade, so one `ls` over the files replaces a stat per tool.
let pacman_db = '/var/lib/pacman/local'
let starship_config = ($env.STARSHIP_CONFIG? | default $"($env.HOME)/.config/starship.toml" | path expand)
let zoxide_cache = $"($env.HOME)/.zoxide.nu"
let starship_cache = ($nu.data-dir | path join vendor autoload starship.nu)
let atuin_cache = $"($env.HOME)/.local/share/atuin/init.nu"
let present = (
    [$pacman_db $nu.env-path $nu.config-path $starship_config $zoxide_cache $starship_cache $atuin_cache]
    | where {|file| $file | path exists }
)
let mtimes = (ls -D ...$present | select name modified)

def is-stale [target: path, sources: list<path>] {
    let built = ($mtimes | where name == $target | get 0?.modified?)
    $built == null or ($mtimes | where name in $sources | any {|row| $row.modified > $built })
}

# Written to a temp file and moved into place
def refresh-cache [target: path, sources: list<path>, build: closure] {
    if not (is-stale $target $sources) { return }
    let text = try { do $build } catch { return }
    let tmp = $"($target).($nu.pid)"
    mkdir ($target | path dirname)
    $text | save --force $tmp
    mv --force $tmp $target
}

# --no-cmd because z and zi are defined in config.nu with completion
refresh-cache $zoxide_cache [$pacman_db $nu.env-path] { ^zoxide init nushell --no-cmd }

# starship's init, loaded from the vendor autoload dir after config.nu, with the continuation
# prompt baked in and, while starship.toml sets no right_format, without the right prompt: each
# is a starship run, ~18 ms per shell and ~7 ms per prompt. The jobs module skips the atuin
# history jobs and the prompt the untracked-file scan (~6 ms, no `?`; `git status` still shows
# them). Rebuilt when starship or its config (rewritten by eyes-theme) is newer.
refresh-cache $starship_cache [$pacman_db $starship_config $nu.env-path] {
    let continuation = (STARSHIP_SHELL=nu ^starship prompt --continuation | to nuon)
    let no_right = if (^starship prompt --right | is-empty) { "\nexport-env { $env.PROMPT_COMMAND_RIGHT = '' }\n" } else { "" }
    (
        ^starship init nu
        | str replace '^/usr/bin/starship prompt --continuation' $continuation
        | str replace --all '(job list | length)' '(job list | where description? != atuin | length)'
        | str replace --all '^/usr/bin/starship prompt' 'GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=status.showUntrackedFiles GIT_CONFIG_VALUE_0=no ^/usr/bin/starship prompt'
    ) + $no_right
}

# atuin#3929: its init.nu registers two keybindings named "atuin" and nu >=0.115
# merges them by name (ctrl-r stops working). Its pre_execution hook waits for `atuin
# history start` (40-80 ms) to print the entry id. We regenerate the script without its
# hooks and keybindings; config.nu adds our own: unique keybinding names, and a job that starts
# the entry and ends it with the exit code and duration pre_prompt sends it. Drops the OSC
# marks for atuin's pty proxy, which is not used here.
refresh-cache $atuin_cache [$pacman_db $nu.env-path $nu.config-path] {
    ^atuin init nu
    | lines
    | take while {|line| $line != '$env.config = ($env | default {} config).config'}
    | str join "\n"
}
