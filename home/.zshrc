# Start configuration added by Zim install {{{
#
# User configuration sourced by interactive shells
#

# -----------------
# Zsh configuration
# -----------------

#
# History
#

# Remove older command from the history if a duplicate is to be added.
setopt HIST_IGNORE_ALL_DUPS

#
# Input/output
#

# Set editor default keymap to emacs (`-e`) or vi (`-v`)
bindkey -v

# Prompt for spelling correction of commands.
#setopt CORRECT

# Customize spelling correction prompt.
#SPROMPT='zsh: correct %F{red}%R%f to %F{green}%r%f [nyae]? '

# Remove path separator from WORDCHARS.
WORDCHARS=${WORDCHARS//[\/]}

# -----------------
# Zim configuration
# -----------------

# Use degit instead of git as the default tool to install and update modules.
#zstyle ':zim:zmodule' use 'degit'

# --------------------
# Module configuration
# --------------------

#
# git
#

# Set a custom prefix for the generated aliases. The default prefix is 'G'.
#zstyle ':zim:git' aliases-prefix 'g'

#
# input
#

# Append `../` to your input for each `.` you type after an initial `..`
zstyle ':zim:input' double-dot-expand yes

#
# termtitle
#

# Set a custom terminal title format using prompt expansion escape sequences.
# See http://zsh.sourceforge.net/Doc/Release/Prompt-Expansion.html#Simple-Prompt-Escapes
# If none is provided, the default '%n@%m: %~' is used.
#zstyle ':zim:termtitle' format '%1~'

#
# zsh-autosuggestions
#

# Disable automatic widget re-binding on each precmd. This can be set when
# zsh-users/zsh-autosuggestions is the last module in your ~/.zimrc.
ZSH_AUTOSUGGEST_MANUAL_REBIND=1

# Customize the style that the suggestions are shown with.
# See https://github.com/zsh-users/zsh-autosuggestions/blob/master/README.md#suggestion-highlight-style
#ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=242'

#
# zsh-syntax-highlighting
#

# Set what highlighters will be used.
# See https://github.com/zsh-users/zsh-syntax-highlighting/blob/master/docs/highlighters.md
ZSH_HIGHLIGHT_HIGHLIGHTERS=(main brackets)

# Customize the main highlighter styles.
# See https://github.com/zsh-users/zsh-syntax-highlighting/blob/master/docs/highlighters/main.md#how-to-tweak-it
#typeset -A ZSH_HIGHLIGHT_STYLES
#ZSH_HIGHLIGHT_STYLES[comment]='fg=242'

# ------------------
# Initialize modules
# ------------------

ZIM_HOME=${ZDOTDIR:-${HOME}}/.zim
# Download zimfw plugin manager if missing.
if [[ ! -e ${ZIM_HOME}/zimfw.zsh ]]; then
  if (( ${+commands[curl]} )); then
    curl -fsSL --create-dirs -o ${ZIM_HOME}/zimfw.zsh \
        https://github.com/zimfw/zimfw/releases/latest/download/zimfw.zsh
  else
    mkdir -p ${ZIM_HOME} && wget -nv -O ${ZIM_HOME}/zimfw.zsh \
        https://github.com/zimfw/zimfw/releases/latest/download/zimfw.zsh
  fi
fi
# Install missing modules, and update ${ZIM_HOME}/init.zsh if missing or outdated.
if [[ ! ${ZIM_HOME}/init.zsh -nt ${ZDOTDIR:-${HOME}}/.zimrc ]]; then
  source ${ZIM_HOME}/zimfw.zsh init -q
fi

# mise without its per-prompt hook (~20 ms) or shims (~85 ms per call): the global tools come
# from the cache mise-shell-env writes, which a prompt rebuilds once a reshim, a change in a tool's
# install dir (an upgrade that keeps the binary names moves the versioned paths) or the global
# config is newer and reloads when another shell rebuilt
# it, and `mise env` runs only when entering, leaving or switching projects, or under `mise shell`. Not
# `mise hook-env`: its diff breaks with `typeset -U path`, and in projects it puts the shims
# ahead of every tool. Before init.zsh, whose compinit needs _mise on fpath.
if (( ${+commands[mise]} )); then
  zmodload -F zsh/stat b:zstat
  typeset -gU path
  export MISE_SHELL=zsh
  _mise_env=${XDG_CACHE_HOME:-$HOME/.cache}/mise-shell/env.zsh
  _mise_data=${MISE_DATA_DIR:-$HOME/.local/share/mise}
  _mise_sources=($_mise_data/shims ${MISE_CONFIG_DIR:-$HOME/.config/mise}/config.toml)
  _mise_project=refresh
  _mise_stamp=0
  # What the last apply added: PATH entries, variables, and the values those replaced
  typeset -ga _mise_paths _mise_vars _mise_global_paths
  typeset -gA _mise_prev _mise_global_env

  # Modification time in nanoseconds (0 if missing): whole seconds miss a rebuild in the same one
  _mise_mtime() {
    local -a m
    zstat -F %s%9. -A m +mtime -- $1 2>/dev/null && REPLY=$m || REPLY=0
  }

  # Undo the last apply and drop mise's directories but the shims (a parent shell may have added
  # them), then add the global tools where the shims are, or the project's environment
  _mise_apply() {
    setopt local_options extended_glob
    local name out
    local -a names before
    path=(${${path:|_mise_paths}:#$_mise_data/^shims})
    for name in $_mise_vars; do
      if (( ${+_mise_prev[$name]} )); then export $name=$_mise_prev[$name]; else unset $name; fi
    done
    # A project mise cannot load (an untrusted config) gets the global tools
    if [[ -n $_mise_project ]] && out=$(command mise env -s zsh); then
      names=(${${${(M)${(f)out}:#export *}#export }%%=*})
      names=(${names:#PATH})
    else
      out=
      names=(${(k)_mise_global_env})
    fi
    _mise_vars=($names) _mise_prev=()
    for name in $names; do
      (( ${+parameters[$name]} )) && _mise_prev[$name]=${(P)name}
    done
    before=($path)
    if [[ -n $out ]]; then
      eval "$out"
    else
      for name in $names; do export $name=$_mise_global_env[$name]; done
      local -i at=${path[(i)$_mise_data/shims]}
      (( at > $#path )) && at=1
      path[at,at-1]=($_mise_global_paths)
    fi
    _mise_paths=(${path:|before})
  }

  _mise_chpwd() {
    local dir=$PWD file project=
    while [[ -z $project && $dir != / && $dir != $HOME ]]; do
      for file in mise.toml .mise.toml mise.local.toml .mise.local.toml .tool-versions \
          mise/config.toml .mise/config.toml .config/mise.toml .config/mise/config.toml; do
        [[ -e $dir/$file ]] && project=$dir && break
      done
      dir=${dir:h}
    done
    # `mise shell` overrides apply in every directory, like a project
    [[ -n ${(k)parameters[(I)MISE_*_VERSION]} ]] && project+=:shell
    [[ $project == $_mise_project ]] && return
    _mise_project=$project
    _mise_apply
  }

  # Every rebuild follows a newer source, so the cache needs a look only then (or before any load)
  _mise_precmd() {
    local REPLY src
    local -i newest
    local -a installs
    for src in $_mise_sources; do
      _mise_mtime $src; (( REPLY > newest )) && newest=$REPLY
    done
    zstat -F %s%9. -A installs +mtime -- $_mise_data/installs $_mise_data/installs/*(N/) 2>/dev/null
    for REPLY in $installs; do (( REPLY > newest )) && newest=$REPLY; done
    (( newest > _mise_stamp || ! _mise_stamp )) || return
    _mise_mtime $_mise_env
    if (( REPLY < newest || ! REPLY )); then
      $HOME/.local/bin/mise-shell-env || return
      _mise_mtime $_mise_env
    fi
    source $_mise_env
    _mise_stamp=$REPLY
    _mise_project=refresh
    _mise_chpwd
  }

  # `mise shell` prints the variables to apply, and runs only with the state `mise hook-env`
  # leaves, which an empty one stands in for; `mise use` may create a project in this directory
  mise() {
    case $1 in
      shell|sh)
        if [[ " $* " != *" -h "* && " $* " != *" --help "* ]]; then
          eval "$(__MISE_DIFF= command mise "$@" 2> >(command grep -v __MISE_DIFF >&2))" || return
          _mise_project=refresh
          _mise_chpwd
          return
        fi ;;
    esac
    command mise "$@" || return
    case $1 in
      use|u|unuse|rm)
        _mise_project=refresh
        _mise_chpwd ;;
    esac
  }

  _mise_zfunc=${_mise_env:h}/zfunc
  typeset -a _mise_bin_ctime _mise_comp_mtime
  zstat -A _mise_bin_ctime +ctime -- ${commands[mise]:A}
  zstat -A _mise_comp_mtime +mtime -- $_mise_zfunc/_mise 2>/dev/null
  if [[ ! -s $_mise_zfunc/_mise ]] || (( _mise_bin_ctime > _mise_comp_mtime )); then
    mkdir -p $_mise_zfunc
    command mise complete --shell zsh >| $_mise_zfunc/_mise.$$ && mv -f $_mise_zfunc/_mise.$$ $_mise_zfunc/_mise
  fi
  unset _mise_bin_ctime _mise_comp_mtime
  fpath=($_mise_zfunc $fpath)
  unset _mise_zfunc
  autoload -Uz add-zsh-hook
  add-zsh-hook chpwd _mise_chpwd
  add-zsh-hook precmd _mise_precmd
  _mise_precmd
fi

# Initialize modules.
# zim's utility module forks `ls --version` (~2 ms): a function answers it
functions[ls]=:
source ${ZIM_HOME}/init.zsh
unset 'functions[ls]'

# ------------------------------
# Post-init module configuration
# ------------------------------

#
# fzf-tab preview
#

zstyle ':completion:*:descriptions' format '[%d]'
zstyle ':fzf-tab:complete:(-command-|-parameter-|-brace-parameter-|export|unset|expand):*' \
	fzf-preview 'echo ${(P)word}'
zstyle ':fzf-tab:complete:systemctl-*:*' fzf-preview 'SYSTEMD_COLORS=1 systemctl status $word'
zstyle ':fzf-tab:complete:git-(add|diff|restore):*' fzf-preview \
	'git diff --color=always $word'
zstyle ':fzf-tab:complete:git-log:*' fzf-preview \
	'git log --color=always $word'
zstyle ':fzf-tab:complete:git-help:*' fzf-preview \
	'git help $word | bat -plman --color=always'
zstyle ':fzf-tab:complete:git-show:*' fzf-preview \
	'case "$group" in
	"commit tag") git show --color=always $word ;;
	*) git show --color=always $word ;;
	esac'
zstyle ':fzf-tab:complete:git-checkout:*' fzf-preview \
	'case "$group" in
	"modified file") git diff --color=always $word ;;
	"recent commit object name") git show --color=always $word ;;
	*) git log --color=always $word ;;
	esac'
zstyle ':fzf-tab:complete:*:options' fzf-preview
zstyle ':fzf-tab:complete:*:argument-1' fzf-preview
zstyle ':fzf-tab:complete:-command-:*' fzf-preview \
   '(out=$(MANWIDTH=$FZF_PREVIEW_COLUMNS man "$word") 2>/dev/null && echo $out) || (out=$(cht.sh "$word") 2>/dev/null && echo $out) || (out=$(which "$word") && echo $out) || echo "${(P)word}"'
zstyle ':fzf-tab:complete:*:*' fzf-preview '~/.scripts/preview $realpath'

# fzf-tab (~12 ms) loads on the first Tab: its enable step records the key's default widget
# and rebinds Tab, so put the default back first and the custom widget after
_fzf_tab_lazy() {
  bindkey '^I' expand-or-complete
  source ${ZIM_HOME}/modules/fzf-tab/fzf-tab.zsh
  bindkey '^I' custom_autocomplete
  zle fzf-tab-complete
}
zle -N fzf-tab-complete _fzf_tab_lazy

# export CARAPACE_BRIDGES='zsh,fish,bash,inshellisense' # optional
# zstyle ':completion:*' format $'\e[2;37mCompleting %d\e[m'
# source <(carapace _carapace)

# -< Evals >-
# Source the init script of command $1, cached and rebuilt with "${@:3}" when $1 was installed
# (ctime: pacman keeps the build date as mtime), or the file $2 (if any) or this file changed
zmodload -F zsh/stat b:zstat
_zshrc=${${(%):-%x}:A}
_init_cache() {
  local out="${XDG_CACHE_HOME:-$HOME/.cache}/zsh-init/$1.zsh" bin="${commands[$1]}"
  local -a deps=($_zshrc) bin_ctime dep_mtime out_mtime all
  local -i newest
  [[ -e $2 ]] && deps+=$2
  if [[ -n $bin || -e $2 ]]; then
    [[ -n $bin ]] && zstat -A bin_ctime +ctime -- ${bin:A}
    zstat -A dep_mtime +mtime -- $deps
    zstat -A out_mtime +mtime -- $out 2>/dev/null
    all=($bin_ctime $dep_mtime)
    newest=${${(On)all}[1]}
    if [[ ! -s $out ]] || (( newest > out_mtime[1] )); then
      mkdir -p "${out:h}" && if "${@:3}" >| "$out.$$" 2>/dev/null; then
        mv -f "$out.$$" "$out" && zcompile "$out" 2>/dev/null
      else
        rm -f "$out.$$"
      fi
    fi
  fi
  [[ -s $out ]] && source "$out"
}

# starship's init with the continuation prompt baked in and, while starship.toml sets no
# right_format, no right prompt: each is a starship run, ~18 ms per shell and ~7 ms per prompt.
# The prompt skips the untracked-file scan (~6 ms, no `?`); `git status` still shows them.
_starship_init() {
  local -a drop=(-e '^PROMPT2=')
  [[ -z $(starship prompt --right) ]] && drop+=(-e '^RPROMPT=')
  starship init zsh | command grep -v $drop \
    | command sed "s|^PROMPT='\$(|&GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=status.showUntrackedFiles GIT_CONFIG_VALUE_0=no |"
  print -r -- "PROMPT2=${(q)$(STARSHIP_SHELL=zsh starship prompt --continuation)}"
}

# atuin's init runs `atuin uuid` (~10 ms) unless the session has an id: build the same UUIDv7
# (32 hex digits, millisecond timestamp first) from the kernel's random one
if [[ -z ${ATUIN_SESSION:-} || ${ATUIN_SHLVL:-} != $SHLVL ]]; then
  zmodload zsh/datetime
  () {
    local r=$(</proc/sys/kernel/random/uuid)
    local -i ms
    (( ms = EPOCHREALTIME * 1000 ))
    export ATUIN_SESSION=${(l:12::0:)${(L)$(( [##16] ms ))}}7${r[16,18]}${r[20,23]}${r[25,36]}
    export ATUIN_SHLVL=$SHLVL
  }
fi

_init_cache zoxide '' zoxide init zsh

# atuin's preexec waits for `atuin history start` (40-80 ms) to print the entry id: a
# background job starts the entry instead and ends it with the exit code and duration precmd
# writes to its pipe. Drops the OSC marks for atuin's pty proxy, which is not used here.
# Runs after `atuin init` has defined its own versions.
_atuin_tune() {
  _atuin_preexec() {
    exec {_atuin_fd}> >({
      local id=$(ATUIN_SHELL=zsh atuin history start --hook -- "$1") exit duration
      read -r exit duration
      [[ -n $id && -n $exit ]] && atuin history end --hook --exit $exit --duration=$duration -- $id
    } &>/dev/null)
    _atuin_start=$EPOCHREALTIME
  }
  _atuin_precmd() {
    local exit=$?
    [[ -n ${_atuin_fd-} ]] || return 0
    # A dead job would close the pipe, and SIGPIPE kills the shell
    setopt local_options local_traps
    trap '' PIPE
    printf '%s %.0f\n' $exit $(( (EPOCHREALTIME - _atuin_start) * 1e9 )) >&$_atuin_fd 2>/dev/null
    exec {_atuin_fd}>&-
    unset _atuin_fd
  }
}
_init_cache starship ${STARSHIP_CONFIG:-$HOME/.config/starship.toml} _starship_init

# -< Aliases >-
_nu_aliases_to_zsh() {
  local line name cmd
  while IFS= read -r line; do
    [[ $line == alias\ * && $line != *'$('* && $line != *'$"'* ]] || continue
    line=${line#alias }
    name=${line%% = *} cmd=${line#* = }
    print -r -- "alias -- ${(q)name}=${(q)cmd}"
  done < $1
}
_init_cache nushell-aliases ~/.config/nushell/aliases.nu _nu_aliases_to_zsh ~/.config/nushell/aliases.nu
# logo-ls, cpx and zsh-patina come from mise: until `mise install` the plain commands stay
(( ${+commands[cpx]} )) || unalias cp 2>/dev/null
# HACK: Command alternatives
alias vi="NVIM_APPNAME=nvim-minimal nvim"
alias bob='CFLAGS="-march=native" bob'
(( ${+commands[logo-ls]} )) && alias ls='logo-ls'
alias grep='grep --color=auto'
autoload -Uz add-zsh-hook
# Looked up when it runs: zcompile would bake in whichever ls alias existed when it compiled
_ls_on_chpwd() { [[ -t 1 ]] && ${commands[logo-ls]:-ls} }
add-zsh-hook chpwd _ls_on_chpwd
alias rm='rm -i'
alias du1='du -h -d 1 2>/dev/null | sort -hr'
alias freq="watch -n1 'grep Hz /proc/cpuinfo'"
# HACK: Jump alias
alias Applications="cd /usr/share/applications"
alias Desktop="cd /$HOME/Escritorio"
alias Download="cd /$HOME/Descargas"
alias Document="cd /$HOME/Documentos"
alias Images="cd /$HOME/Imágenes"
alias Music="cd /$HOME/Música"
alias Videos="cd /$HOME/Vídeos"
alias Git="cd /$HOME/Git"
alias Usb="cd /run/media/$USER"
# HACK: fzf alias
alias paci="pacman -Slq | fzf --multi --preview 'pacman -Si {1}' | xargs -ro sudo pacman -S"
alias pacr="pacman -Qq | fzf --multi --preview 'pacman -Qi {1}' | xargs -ro sudo pacman -Rns"

ys() {
  pacman -Slq | fzf --multi --preview 'pacman -Si {1}' | xargs -ro sudo pacman -S
}

yclean() {
  local orphans=$(pacman -Qtdq)
  [ -n "$orphans" ] && sudo pacman -Rns $orphans
  sudo pacman -Scc
}

h() {
    hour=$(date +%H)
    if [ "$hour" -ge 7 ] && [ "$hour" -lt 19 ]; then
        style="?style=emacs"
    else
        style=""
    fi
    curl -s "cheat.sh/$*$style"
}

q(){ pi --model zai/glm-4.7 --tools bash,read -p "Read the man page (or --help if none exists) for the following Linux command and output ONLY a cheat.sh-style reference in plain shell-script format: a one-line comment summarizing the command at the top, then 4-8 realistic example invocations from basic to advanced, each preceded by a one-line comment starting with # explaining what it does. Every line must be either a comment starting with # or an actual runnable shell command exactly as it would appear in a .sh file - no markdown code fences, no headers, no bullet points, no bold text, no prose paragraphs. End with one comment starting with # gotcha: describing a common mistake. Keep it under 25 lines total. The command is: $*" | bat -l bash --style=plain --paging=never --color=always; }

norg() {
    local workspace="${1:-life}"  # Neorg workspace: life, work, phd or lectures
    nvim -c "Neorg workspace ${workspace}"
}

alias ci="{ find . -xdev -printf '%h\n' | sort | uniq -c | sort -k 1 -n; } 2>/dev/null"
alias fontl="fc-list | cut -d ':' -f2 | sort | uniq"

# -< Environ variable >-
set -a
DOT_DIR=${${(%):-%x}:A:h:h}
for _f in vars colors; do [[ -r $DOT_DIR/config/shell/$_f.env ]] && source "$DOT_DIR/config/shell/$_f.env"; done
unset _f
set +a
path=($HOME/.local/bin $HOME/.dotnet/tools $HOME/.local/share/bob/nvim-bin $path)

export GPG_TTY=$TTY

# zstat -A instead of $(zstat …): no subshell on every prompt
zmodload -F zsh/stat b:zstat 2>/dev/null
typeset -ga _eyes_mode_mtime
zstat -A _eyes_mode_mtime +mtime -- "${XDG_CONFIG_HOME:-$HOME/.config}/eyes/mode" 2>/dev/null
_eyes_hotreload() {
  local -a m
  zstat -A m +mtime -- "${XDG_CONFIG_HOME:-$HOME/.config}/eyes/mode" 2>/dev/null || return 0
  [[ $m == $_eyes_mode_mtime ]] && return 0
  _eyes_mode_mtime=($m)
  set -a
  source "$DOT_DIR/config/shell/colors.env"
  set +a
}
autoload -Uz add-zsh-hook
add-zsh-hook precmd _eyes_hotreload

# BEGIN_KITTY_SHELL_INTEGRATION
custom_autocomplete() {
    zle fzf-tab-complete
    printf "\x1b_Ga=d,d=A\x1b\\"
}

zle -N custom_autocomplete
bindkey '^I' custom_autocomplete
# END_KITTY_SHELL_INTEGRATION

source ~/.zshfunc
# source ~/.env
# Everything the line editor needs but a prompt does not runs once zle is idle after the first
# prompt is drawn, in the order the precmd hooks had: atuin, zsh-patina (its `activate` prints
# the same script every time and starts the daemon), zsh-vi-mode (~35 ms to initialize), then
# autosuggestions, whose binding of ~280 widgets is ~57 ms. Typed-ahead keys wait for it.
# Never runs under `zsh -c`.
_defer_zle_init() {
  zle -F $_defer_fd
  exec {_defer_fd}<&-
  unset _defer_fd
  _init_cache atuin '' atuin init zsh
  _atuin_tune
  # atuin's strategy runs `atuin search` per keystroke (35-65 ms); zsh's history answers in <1 ms
  ZSH_AUTOSUGGEST_STRATEGY=(history)
  if (( ${+commands[zsh-patina]} )); then
    _init_cache zsh-patina '' zsh-patina activate
    [[ -S ${XDG_RUNTIME_DIR:-/run/user/$UID}/zsh-patina/daemon.sock ]] || zsh-patina start >/dev/null
  fi
  ZVM_INIT_MODE=sourcing
  source ${ZIM_HOME}/modules/zsh-vi-mode/zsh-vi-mode.zsh
  bindkey -M viins '^R' atuin-search-viins
  source ${ZIM_HOME}/modules/zsh-autosuggestions/zsh-autosuggestions.zsh
  _zsh_autosuggest_start
}
exec {_defer_fd}</dev/null
zle -F $_defer_fd _defer_zle_init

for _f in ~/.zshrc ~/.zshfunc ${ZIM_HOME}/init.zsh; do
  [[ -s $_f && ( ! -s $_f.zwc || $_f -nt $_f.zwc ) ]] && zcompile "$_f" 2>/dev/null
done
unset _f

## [Completion]
## Completion scripts setup. Remove the following line to uninstall
[[ -f /home/think-crag/.dart-cli-completion/zsh-config.zsh ]] && . /home/think-crag/.dart-cli-completion/zsh-config.zsh || true
## [/Completion]

