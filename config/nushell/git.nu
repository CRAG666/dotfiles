def get_commit_info [] {
    let TYPE = (gum choose "fix" "feat" "docs" "style" "refactor" "test" "chore" "revert")
    let SCOPE_INPUT = (gum input --placeholder "scope")
    let SCOPE = if not ($SCOPE_INPUT | is-empty) { $"\(($SCOPE_INPUT)\)" } else { "" }
    let SUMMARY = (gum input --value $"($TYPE)($SCOPE): " --placeholder "Resumen de este cambio")
    let DESCRIPTION = (gum write --placeholder "Detalles de este cambio")
    { summary: $SUMMARY, description: $DESCRIPTION }
}

def gum-confirm [prompt: string] {
    try { ^gum confirm $prompt; true } catch { false }
}

def acp [] {
    let commit_info = (get_commit_info)
    if (gum-confirm "Hacer commit de los cambios?") {
        git add .
        git commit -m $commit_info.summary -m $commit_info.description
        git push
    }
}

def dhg [commit_message: string] {
    if not (gum-confirm "Reescribir la historia de main y hacer push --force?") { return }
    git checkout --orphan latest_branch
    git add -A
    git commit -am $commit_message
    git branch -D main
    git branch -m main
    git push -f origin main
}

def gitignore [framework: string] {
    try {
        http get $"https://www.gitignore.io/api/($framework)" | save .gitignore
    } catch {
        print "Error: No se pudo obtener el gitignore. Uso: gitignore <framework>"
    }
}

def gb [] {
  git for-each-ref --sort=-committerdate refs/heads/ --format="%(HEAD)|%(refname:short)|%(committerdate:relative)|%(authorname)|%(contents:subject)"
  | lines
  | parse "{current}|{branch}|{date}|{author}|{message}"
  | update current { |row| if $row.current == "*" { $"(ansi green)✓(ansi reset)" } else { "" } }
  | update branch { |row| $"(ansi yellow)($row.branch)(ansi reset)" }
  | update date { |row| $"(ansi green)($row.date)(ansi reset)" }
  | update author { |row| $"(ansi magenta)($row.author)(ansi reset)" }
}

def gbs [] {
    let branch = (gb | gum filter --no-limit --height=25 --placeholder 'switch branch <choose branch>' | split row ' ' | get 3)
    if ($branch | is-not-empty) {
        ^git switch $branch
    }
}

def glog [commit?: int] {
    let count = if ($commit == null) { 10 } else { $commit }
    git log --pretty=%h»¦«%aN»¦«%s»¦«%aD | lines | split column "»¦«" sha1 committer desc merged_at | first $count
}

def ghgram [] {
    git log --pretty=%h»¦«%aN»¦«%s»¦«%aD | lines | split column "»¦«" sha1 committer desc merged_at | histogram committer merger | sort-by merger | reverse
}

def gdiff [commit1: string, commit2: string = "HEAD", --full(-f)] {
  if $full {
    git diff --color=always $commit1 $commit2
  } else {
    git diff --stat $commit1 $commit2
    | lines
    | where ($it | str contains "|")
    | parse "{file} | {changes}"
    | update changes { |row| $row.changes | str trim }
  }
}

def gstash [] {
  git stash list
  | lines
  | parse "stash@{{index}}: {branch}: {message}"
  | update index { |row| $row.index | into int }
}

def gconflicts [] {
  git diff --name-only --diff-filter=U
  | lines
  | wrap file
  | insert status { "Conflict" }
}

def gunpushed [] {
  let branch = (git branch --show-current)
  git log --pretty=format:"%h|%an|%ar|%s" $"origin/($branch)..HEAD"
  | lines
  | parse "{hash}|{author}|{date}|{message}"
}

def gstats [] {
  {
    total_commits: (git rev-list --all --count | into int),
    contributors: (git shortlog -sn --all --no-merges | lines | length),
    branches: (git branch -a | lines | length),
    tags: (git tag | lines | length),
    repo_size: (git count-objects -vH | lines | parse "{key}: {value}" | transpose -r | into record)
  }
}

def gtags [] {
  git tag -l --format="%(refname:short)|%(creatordate:short)|%(subject)|%(taggername)"
  | lines
  | parse "{tag}|{date}|{message}|{author}"
  | sort-by date -r
  | update tag { |row| $"(ansi yellow)($row.tag)(ansi reset)" }
  | update date { |row| $"(ansi green)($row.date)(ansi reset)" }
}

def gac [] {
    let commit_info = (get_commit_info)
    if (gum-confirm "Hacer commit de los cambios?") {
        git add .
        git commit -m $commit_info.summary -m $commit_info.description
    }
}

