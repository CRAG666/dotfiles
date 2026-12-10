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

# Install time: pacman sets a binary's mtime to the package build date
def install-time [file: path] {
    let row = (ls -l -D ($file | path expand) | get 0)
    [$row.created? $row.modified] | compact | math max
}

# Rebuilds target when a source is newer; written to a temp file and moved into place
def refresh-cache [target: path, sources: list<path>, build: closure] {
    let present = ($sources | where {|source| $source | path exists })
    if ($target | path exists) and ($present | all {|source| (install-time $source) <= (ls -D $target | get 0.modified) }) {
        return
    }
    let text = (do $build)
    let tmp = $"($target).($nu.pid)"
    mkdir ($target | path dirname)
    $text | save --force $tmp
    mv --force $tmp $target
}

# --no-cmd because z and zi are defined in config.nu with completion
let zoxide_bin = (which zoxide | get 0?.path?)
if $zoxide_bin != null {
    refresh-cache $"($env.HOME)/.zoxide.nu" [$zoxide_bin $nu.env-path] { ^zoxide init nushell --no-cmd }
}

# starship's init, loaded from the vendor autoload dir after config.nu, with the continuation
# prompt baked in and, while starship.toml sets no right_format, without the right prompt: each
# is a starship run, ~18 ms per shell and ~7 ms per prompt. The jobs module skips the atuin
# history jobs. Rebuilt when starship or its config (rewritten by eyes-theme) is newer.
let starship_bin = (which starship | get 0?.path?)
if $starship_bin != null {
    let starship_config = ($env.STARSHIP_CONFIG? | default $"($env.HOME)/.config/starship.toml" | path expand)
    refresh-cache ($nu.data-dir | path join vendor autoload starship.nu) [$starship_bin $starship_config $nu.env-path] {
        let continuation = (STARSHIP_SHELL=nu ^starship prompt --continuation | to nuon)
        let no_right = if (^starship prompt --right | is-empty) { "\nexport-env { $env.PROMPT_COMMAND_RIGHT = '' }\n" } else { "" }
        (
            ^starship init nu
            | str replace '^/usr/bin/starship prompt --continuation' $continuation
            | str replace --all '(job list | length)' '(job list | where description? != atuin | length)'
        ) + $no_right
    }
}

# atuin#3929: its init.nu registers two keybindings named "atuin" and nu >=0.115
# merges them by name (ctrl-r stops working). Its pre_execution hook waits for `atuin
# history start` (40-80 ms) to print the entry id. We regenerate the script without its
# hooks and keybindings; config.nu adds our own: unique keybinding names, and a job that starts
# the entry and ends it with the exit code and duration pre_prompt sends it. Drops the OSC
# marks for atuin's pty proxy, which is not used here.
let atuin_bin = (which atuin | get 0?.path?)
if $atuin_bin != null {
    refresh-cache $"($env.HOME)/.local/share/atuin/init.nu" [$atuin_bin $nu.env-path $nu.config-path] {
        ^atuin init nu
        | lines
        | take while {|line| $line != '$env.config = ($env | default {} config).config'}
        | str join "\n"
    }
}
