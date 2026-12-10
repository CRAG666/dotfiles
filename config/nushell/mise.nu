# mise without its per-prompt hook (~20 ms) or shims (~85 ms per call): the global tools come
# from the cache mise-shell-env writes, which a prompt rebuilds once a reshim (every install,
# upgrade and uninstall) or the global config is newer and reloads when another shell rebuilt
# it, and `mise env` runs only when entering, leaving or switching projects, or under `mise shell`. Not
# `mise hook-env`: in projects it puts the shims ahead of every tool.

const project_files = [
    mise.toml .mise.toml mise.local.toml .mise.local.toml .tool-versions
    mise/config.toml .mise/config.toml .config/mise.toml .config/mise/config.toml
]

def mise-bin [] {
    which --all mise | where type == external | get 0?.path? | default /usr/bin/mise
}

def data-dir [] {
    $env.MISE_DATA_DIR? | default ($nu.home-dir | path join .local/share/mise)
}

def cache-file [] {
    $env.XDG_CACHE_HOME? | default ($nu.home-dir | path join .cache) | path join mise-shell env.json
}

# Modification time in nanoseconds, 0 if missing
def mtime [file: path] {
    try { ls -D $file | get 0.modified | into int } catch { 0 }
}

# A new version dir in installs/ also counts. Every rebuild follows a newer source, so the cache needs a look only then (or before any load).
# One ls for the sources (~0.4 ms each) and one for installs/; if one is missing, the cache still loads once.
def --env sync [] {
    let sources = [
        (data-dir | path join shims)
        ($env.MISE_CONFIG_DIR? | default ($nu.home-dir | path join .config/mise) | path join config.toml)
    ]
    let newest = try { ls -D ...$sources | append (ls (data-dir | path join installs)) | get modified | math max | into int } catch { 1 }
    if $newest <= ($env._MISE_MTIME? | default 0) { return }
    mut cache = mtime (cache-file)
    if $cache < $newest or $cache == 0 {
        ^($nu.home-dir | path join .local/bin/mise-shell-env)
        $cache = mtime (cache-file)
    }
    $env._MISE_MTIME = $cache
    $env._MISE_PROJECT = "refresh"
    mise-chpwd
}

# Undo the last apply and drop mise's directories but the shims (a parent shell may have added
# them), then add the global tools where the shims are, or the project's environment
def --env apply [] {
    let data = data-dir
    let shims = $data | path join shims
    let added = $env._MISE_PATHS? | default []
    $env.PATH = $env.PATH | where {|dir|
        $dir not-in $added and ($dir == $shims or not ($dir | str starts-with $"($data)/"))
    }
    for prev in ($env._MISE_PREV? | default {} | transpose name value) {
        if $prev.value == null { hide-env -i $prev.name } else { load-env {$prev.name: $prev.value} }
    }
    let before = $env.PATH
    # A project mise cannot load (an untrusted config) gets the global tools
    let project = if $env._MISE_PROJECT != "" { ^(mise-bin) env --json | complete } else { {exit_code: 1} }
    let vars = if $project.exit_code == 0 {
        let parsed = $project.stdout | from json
        $env.PATH = $parsed.PATH | split row (char esep)
        $parsed | reject PATH
    } else {
        let cached = open (cache-file)
        let at = $env.PATH | enumerate | where item == $shims | get 0?.index | default 0
        $env.PATH = ($env.PATH | take $at) ++ $cached.path ++ ($env.PATH | skip $at)
        $cached.env
    }
    $env._MISE_PREV = $vars | columns | each {|name| {$name: ($env | get -o $name)} } | into record
    load-env $vars
    $env.PATH = $env.PATH | uniq
    $env._MISE_PATHS = $env.PATH | where $it not-in $before
}

def --env mise-chpwd [] {
    mut dir = $env.PWD
    mut project = ""
    while $project == "" and $dir != "/" and $dir != $nu.home-dir {
        let candidate = $dir
        if ($project_files | any {|file| $candidate | path join $file | path exists }) {
            $project = $dir
        }
        $dir = $dir | path dirname
    }
    # `mise shell` overrides apply in every directory, like a project
    if ($env | columns | any {|name| $name =~ '^MISE_.+_VERSION$' }) {
        $project = $project + ":shell"
    }
    if $project == $env._MISE_PROJECT { return }
    $env._MISE_PROJECT = $project
    apply
}

export-env {
    if not (mise-bin | path exists) { return }
    $env.MISE_SHELL = "nu"
    # A parent nushell exports these as strings: this shell has loaded nothing yet
    $env._MISE_MTIME = 0
    $env._MISE_PROJECT = "refresh"
    sync
    $env.config.hooks.env_change.PWD = (
        $env.config.hooks.env_change.PWD? | default [] | append {|before, after| mise-chpwd }
    )
    $env.config.hooks.pre_prompt = (
        $env.config.hooks.pre_prompt? | default [] | append {|| sync }
    )
}

# `mise shell` prints the variables to apply, and runs only with the state `mise hook-env`
# leaves, which an empty one stands in for; `mise use` may create a project in this directory
export def --env --wrapped main [command?: string, ...rest: string] {
    if $command == null {
        ^mise
    } else if $command in [shell sh] and not ($rest | any {|arg| $arg in [-h --help] }) {
        let result = with-env { __MISE_DIFF: "" } { ^mise $command ...$rest | complete }
        $result.stderr | lines | where $it !~ __MISE_DIFF | each { print -e $in } | ignore
        if $result.exit_code != 0 { return }
        for var in ($result.stdout | from csv --noheaders --no-infer | rename op name value) {
            if $var.op == "set" { load-env {$var.name: $var.value} } else { hide-env -i $var.name }
        }
        $env._MISE_PROJECT = "refresh"
        mise-chpwd
    } else if $command in [use u unuse rm] {
        ^mise $command ...$rest
        $env._MISE_PROJECT = "refresh"
        mise-chpwd
    } else {
        ^mise $command ...$rest
    }
}
