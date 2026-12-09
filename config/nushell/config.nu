# Before lsi.nu, so mise.nu runs the builtin ls instead of the slower wrapper
use ~/.config/nushell/mise.nu
$env.LSI_THEME_PATH = $"($env.HOME)/.config/yazi/flavors/eyes.yazi/flavor.toml"
# Outside lsi.nu: the theme hook sources that file again, when `ls` is already the wrapper.
alias core-ls = ls
source ~/.config/nushell/lsi.nu
$env.config.hooks.env_change.PWD = (
    $env.config.hooks.env_change.PWD? | default [] | append {|before, after|
        # The hook also fires at startup, with no previous directory
        if $before != null { print (ls -t | table) }
    }
)

$env.config.buffer_editor = "nvim"
$env.config.edit_mode = "vi"
$env.config.cursor_shape = {
    vi_insert: line
    vi_normal: block
    emacs: line
}
$env.config.use_kitty_protocol = true
$env.config.show_banner = false
$env.config.status_line.type = false
$env.config.history.file_format = "sqlite"
$env.config.history.sync_on_enter = true
$env.config.table = {
    mode: rounded
    index_mode: auto
    show_empty: true
    trim: {
        methodology: wrapping
        wrapping_try_keep_words: true
        truncating_suffix: "..."
    }
}

alias rm = rm -ti

def vi [...args] {
    $env.NVIM_APPNAME = "nvim-minimal"
    nvim ...$args
}

alias Applications = cd /usr/share/applications
alias Desktop = cd $"($env.HOME)/Escritorio"
alias Download = cd $"($env.HOME)/Descargas"
alias Document = cd $"($env.HOME)/Documentos"
alias Images = cd $"($env.HOME)/Imágenes"
alias Music = cd $"($env.HOME)/Música"
alias Videos = cd $"($env.HOME)/Vídeos"
alias Git = cd $"($env.HOME)/Git"
alias Usb = cd $env.USB
alias q = do {|x|
  pi --model zai/glm-4.7 --tools bash,read -p $"Read the man page \(or --help if none exists\) for the following Linux command and output ONLY a cheat.sh-style reference in plain shell-script format: a one-line comment summarizing the command at the top, then 4-8 realistic example invocations from basic to advanced, each preceded by a one-line comment starting with # explaining what it does. Every line must be either a comment starting with # or an actual runnable shell command exactly as it would appear in a .sh file - no markdown code fences, no headers, no bullet points, no bold text, no prose paragraphs. End with one comment starting with # gotcha: describing a common mistake. Keep it under 25 lines total. The command is: ($x)"
  | bat -l bash --style=plain --paging=never --color=always
}
def h [...args: string] {
    let hour = (date now | format date "%H" | into int)
    let style = if $hour >= 7 and $hour < 19 { "?style=emacs" } else { "" }
    let query = ($args | str join " ")
    curl -s $"cheat.sh/($query)($style)"
}

def sar [find_text: string, replace_text: string] {
    let files_to_change = (rg -l $find_text | lines)

    if ($files_to_change | is-empty) {
        print "No se encontraron archivos."
        return
    }

    for $file in $files_to_change {
        let content = (open $file | str replace -a $find_text $replace_text)
        $content | save -f $file
    }

    print $"Cambiado en ($files_to_change | length) archivos."
}

def encrypt [infile: path, outfile: path] {
    openssl enc -aes-256-cbc -md sha512 -pbkdf2 -iter 100000 -salt -in $infile -out $outfile
}

def decrypt [infile: path, outfile: path] {
    openssl enc -d -aes-256-cbc -md sha512 -pbkdf2 -iter 100000 -salt -in $infile -out $outfile
}

def vims [pattern: string] {
    let files = (rg $pattern -l | lines)
    if not ($files | is-empty) {
        nvim -p $files
    } else {
        print "No se encontraron archivos para el patrón."
    }
}

def uuid [count: int = 1] {
    for i in 1..$count {
        python -c "import uuid; print(uuid.uuid4())"
    }
}

def fkill [signal: int = 9] {
    let processes = (
        ps
        | where pid != 1
        | select pid name
    )

    let selection = (
        $processes
        | each { |p| $p.name }
        | uniq
        | str join "\n"
        | ^gum filter --no-limit --height 25
    )

    if ($selection | is-empty) {
        return
    }

    $processes
    | where name in ($selection | lines)
    | get pid
    | each { |pid|
        kill --signal $signal ($pid | into int)
    }
}

def fapp [] {
    let selected = (ls /usr/share/applications | get name | to text | gum filter --no-limit --height=25 --placeholder "Select an application")

    let filename = ($selected | str trim | path basename)

    let exec_line = (open $"/usr/share/applications/($filename)" | lines | find --regex '^Exec' | last)

    let command = ($exec_line | str replace '^Exec=' '' | str replace '%.' '')

    bash -c $"nohup ($command) >/dev/null 2>&1 &"
}

def dirsum [directory?: string] {
    if ($directory == null) {
        print 'usage: dirsum [directory]'
        return
    }

    let dir = ($directory | str trim --right --char '/')

    glob $"($dir)/**/*"
    | where ($it | path type) == "file"
    | each { |file| ^shasum $file | split row ' ' | get 0 }
    | sort
    | to text
    | ^shasum
    | split row ' '
    | get 0
}

def du1 [] { du ...(glob --no-file --no-symlink --depth 1 '*') | sort-by physical -r }
def paci [] { ^bash -c "pacman -Slq | fzf --multi --preview 'pacman -Si {1}' | xargs -ro sudo pacman -S" }
def pacr [] { ^bash -c "pacman -Qq | fzf --multi --preview 'pacman -Qi {1}' | xargs -ro sudo pacman -Rns" }
def ys [] {
    ^pacman -Slq
    | fzf --multi --preview 'pacman -Si {1}'
    | xargs -ro sudo pacman -S
}
def yclean [] {
    let orphans = (pacman -Qtdq | lines)
    if ($orphans | is-empty) {
        print "No hay paquetes huérfanos para limpiar."
    } else {
        sudo pacman -Rns $orphans
    }
    sudo pacman -Scc
}

def ci [] { ^bash -c "{ find . -xdev -printf '%h\n' | sort | uniq -c | sort -k 1 -n; } 2>/dev/null" }
def fontl [] { ^bash -c "fc-list | cut -d ':' -f2 | sort | uniq" }

def polars-open [file: path] {
    polars open $file | polars into-nu
}

def norg [
    workspace: string = "life"  # Neorg workspace: life, work, phd or lectures
] {
    nvim -c $"Neorg workspace ($workspace)"
}

def ddl [
    db_file: path,           # The database file (.db)
    table_name?: string      # Table name (optional)
] {
    if ($table_name == null) {
        open $db_file | query db "SELECT name, sql FROM sqlite_schema WHERE type = 'table'"
    } else {
        open $db_file | query db $"SELECT sql FROM sqlite_schema WHERE name = '($table_name)'"
    }
}

# SSH tunnel to the cluster's ollama (gpuserver02:11652 via login node).
def otun-up [] {
    if (^ss -Hltn 'sport = :11652' | str trim | is-not-empty) { print "túnel ya arriba → localhost:11652"; return }
    ^setsid ssh -fN ollama-tunnel; print "túnel arriba → localhost:11652 (sobrevive al cerrar la terminal)" }
def otun-down [] { do -i { ^pkill -f 'ssh -fN ollama-tunnel' }; print "túnel cerrado" }

$env.config.completions.persistent_menus = true
# The real binary: the mise shim adds ~90ms to every Tab.
const carapace_bin = ("~/.local/share/mise/installs/carapace/latest/carapace" | path expand)
$env.config.completions.external.completer = {|place|
    let alias_expansion = (scope aliases | where name == $place.command.0 | get 0?.expansion?)
    let spans = if $alias_expansion == null {
        $place.command
    } else {
        $place.command | skip 1 | prepend ($alias_expansion | split row ' ')
    }
    let suggestions = (^$carapace_bin $spans.0 nushell ...$spans | from json)
    if ($suggestions | default [] | any {|suggestion| $suggestion.value == ERR }) { null } else { $suggestions }
}
source ~/.zoxide.nu
def zoxide-dirs [token: record, place: record] {
    {
        options: { sort: false }
        completions: (
            ($token.text | commandline complete --type directory)
            ++ (^zoxide query --list --exclude $env.PWD ...($place.command | skip 1) | lines)
        )
    }
}
@complete zoxide-dirs
def --env --wrapped z [...rest: string] { __zoxide_z ...$rest }
@complete zoxide-dirs
def --env --wrapped zi [...rest: string] { __zoxide_zi ...$rest }

# ~/.zoxide.nu is sourced at parse time (z and zi above call into it), so a newer zoxide rebuilds it
# for the next shell; --no-cmd because z and zi are defined here with completion
let zoxide_bin = (which zoxide | get 0?.path?)
let zoxide_init = ($env.HOME | path join .zoxide.nu)
if $zoxide_bin != null and (
    (not ($zoxide_init | path exists)) or (core-ls $zoxide_bin).0.modified > (core-ls $zoxide_init).0.modified
) {
    ^zoxide init nushell --no-cmd | save --force $zoxide_init
}

# starship's init, loaded from the vendor autoload dir after this file, with the continuation
# prompt baked in and, while starship.toml sets no right_format, without the right prompt: each
# is a starship run, ~18 ms per shell and ~7 ms per prompt. The jobs module skips the atuin
# history jobs (below). Rebuilt when starship or its config (rewritten by eyes-theme) is newer.
let starship_bin = (which starship | get 0?.path?)
let starship_init = ($nu.data-dir | path join vendor autoload starship.nu)
let starship_config = ($env.STARSHIP_CONFIG? | default $"($env.HOME)/.config/starship.toml" | path expand)
if $starship_bin != null and (
    (not ($starship_init | path exists))
    or ([$starship_bin $starship_config] | any {|file| (core-ls $file).0.modified > (core-ls $starship_init).0.modified })
) {
    let continuation = (STARSHIP_SHELL=nu ^starship prompt --continuation | to nuon)
    let no_right = if (^starship prompt --right | is-empty) { "\nexport-env { $env.PROMPT_COMMAND_RIGHT = '' }\n" } else { "" }
    mkdir ($starship_init | path dirname)
    (
        ^starship init nu
        | str replace '^/usr/bin/starship prompt --continuation' $continuation
        | str replace --all '(job list | length)' '(job list | where description != atuin | length)'
    ) + $no_right
    | save -f $starship_init
}

# atuin#3929: its init.nu registers two keybindings named "atuin" and nu >=0.115
# merges them by name (ctrl-r stops working). Its pre_execution hook waits for `atuin
# history start` (40-80 ms) to print the entry id. We regenerate the script without its
# hooks and keybindings and add our own: unique keybinding names, and a job that starts
# the entry and ends it with the exit code and duration pre_prompt sends it. Drops the OSC
# marks for atuin's pty proxy, which is not used here.
let atuin_bin = (which atuin | get 0?.path?)
let atuin_init = $"($env.HOME)/.local/share/atuin/init.nu"
if $atuin_bin != null and (
    (not ($atuin_init | path exists))
    or ((ls $atuin_bin).0.modified > (ls $atuin_init).0.modified)
) {
    ^atuin init nu
    | lines
    | take while {|line| $line != '$env.config = ($env | default {} config).config'}
    | str join "\n"
    | save -f $atuin_init
}
source ~/.local/share/atuin/init.nu
$env.config.hooks.pre_execution = (
    $env.config.hooks.pre_execution? | default [] | append {||
        let cmd = (commandline)
        if ($nu | get history-enabled?) == false or ($cmd | is-empty) or ($cmd | str starts-with $ATUIN_KEYBINDING_TOKEN) {
            return
        }
        $env.ATUIN_JOB = (job spawn --auto-kill --description atuin {
            let id = (with-env { ATUIN_SHELL: nu } { ^atuin history start --hook -- $cmd | complete | get stdout | str trim })
            let end = (job recv)
            if ($id | is-not-empty) {
                ^atuin history end --hook $'--exit=($end.exit)' $'--duration=($end.duration)' -- $id | complete | ignore
            }
        })
    }
)
$env.config.hooks.pre_prompt = (
    $env.config.hooks.pre_prompt? | default [] | append {||
        if 'ATUIN_JOB' not-in $env {
            return
        }
        try { {exit: $env.LAST_EXIT_CODE, duration: (($env.CMD_DURATION_MS | into int) * 1_000_000)} | job send $env.ATUIN_JOB }
        hide-env ATUIN_JOB
    }
)
$env.config.keybindings = (
    $env.config.keybindings
    | append {
        name: atuin_ctrl_r
        modifier: control
        keycode: char_r
        mode: [emacs, vi_normal, vi_insert]
        event: { send: executehostcommand cmd: (_atuin_search_cmd) }
    }
    | append {
        name: atuin_up
        modifier: none
        keycode: up
        mode: [emacs, vi_normal, vi_insert]
        event: {
            until: [
                {send: menuup}
                {send: executehostcommand cmd: (_atuin_search_cmd '--shell-up-key-binding')}
            ]
        }
    }
)

$env.config = (
    $env.config | upsert keybindings (
        $env.config.keybindings
        | append {
            name: atuin_vi_normal_k
            modifier: none
            keycode: char_k
            mode: [vi_normal]
            event: { send: executehostcommand cmd: (_atuin_search_cmd) }
        }
        # Ctrl+T: fzf with ~/.scripts/preview and insert the path (equivalent to fzf-tab's preview in zsh).
        | append {
            name: fzf_file_preview
            modifier: control
            keycode: char_t
            mode: [emacs, vi_insert]
            event: {
                send: executehostcommand
                cmd: "let _sel = (try { fd --hidden --exclude .git --color never | fzf --height 90% --preview '~/.scripts/preview {}' | str trim } catch { '' }); if ($_sel | is-not-empty) { commandline edit --insert ($_sel | str replace -a ' ' '\\ ') }"
            }
        }
    )
)

source ~/.config/nushell/theme.nu
source ~/.config/nushell/theme-base.nu
source ~/.config/nushell/podman.nu
source ~/.config/nushell/git.nu
source ~/.config/nushell/aliases.nu

$env._EYES_MODE_MTIME = (try { core-ls $"($env.HOME)/.config/eyes/mode" | get 0.modified | into int } catch { -1 })
$env.config.hooks.pre_prompt = (
    $env.config.hooks.pre_prompt? | default [] | append {
        condition: {||
            (try { core-ls $"($env.HOME)/.config/eyes/mode" | get 0.modified | into int } catch { -1 }) != $env._EYES_MODE_MTIME
        }
        code: '
            $env._EYES_MODE_MTIME = (try { core-ls $"($env.HOME)/.config/eyes/mode" | get 0.modified | into int } catch { -1 })
            try { load-shared-env $"($env.DOT_DIR)/config/shell/colors.env" }
            source ~/.config/nushell/theme.nu
            source ~/.config/nushell/theme-base.nu
            source ~/.config/nushell/lsi.nu
        '
    }
)
