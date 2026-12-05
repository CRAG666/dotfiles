# AI harness configs

Configs for the AI coding harnesses, installed with `just harness`
(also pulled in by `just init`).

| Directory  | Install target       | Method                          |
| ---------- | -------------------- | ------------------------------- |
| `pi/`      | `~/.pi/agent/`       | symlinks (per file) + copy of `settings.json` |
| `claude/`  | `~/.claude/`         | symlinks (per file) + copy of `settings.json` |
| `opencode/`| `~/.config/opencode/`| per-file symlinks (config only)     |

Plus `skills/` (repo root) linked into `~/.agents/skills`, the Agent Skills
directory pi reads; `~/.claude/skills` links to it for claude and opencode.
`just harness` runs `agents-skills add` with the `shared_skills` of the
justfile; `agents-skills` alone opens a fuzzy picker (Tab marks, Enter adds,
Ctrl-R removes) and `-l` works on the project's `.agents/skills` instead.
Each harness also carries
its `themes/` (eyes light/dark variants); `just harness` links them into the
live theme dirs and `local/bin/eyes-theme` flips the active one.

`just harness` also installs Herdr: herdr-core through mise
(`config/mise/config.toml`) and, when missing, herdr-app with its official
installer, which then finds the mise core and skips its own. The app updates
itself; `mise upgrade` updates the core. `hc` is `local/bin/hc`, linked by
`just link`.

## One system prompt

`pi/APPEND_SYSTEM.md` is the system prompt of every harness: `claude/CLAUDE.md`
and `opencode/AGENTS.md` are symlinks to it, so `just harness` installs the
same file as `~/.pi/agent/APPEND_SYSTEM.md`, `~/.claude/CLAUDE.md` and
`~/.config/opencode/AGENTS.md`.

## Why copies instead of symlinks for settings.json

Both pi and `eyes-theme` rewrite `settings.json` in place: pi updates
`lastChangelogVersion`, and `local/bin/eyes-theme` sets the fixed `theme` key
(atomic replace) whenever it differs. A symlink would be replaced by those
writes, so these two files install as **copies** (first existing copy is kept
as `settings.json.bak`). Edit them here and re-run `just harness`: it merges
the repo file over the installed one, so the repo wins and the keys only the
installed file has stay. To drop a key, remove it from both.

## What stays untracked (machine-local)

- pi: `auth.json`, `models-store.json`, `trust.json`, `sessions/`, `npm/`,
  `extensions/`
- claude: `settings.local.json` (secrets – copy it from
  `settings.local.json.example`), `.credentials.json`, `history.jsonl`,
  `sessions/`, `projects/`
- opencode (runtime, lives only in the real `~/.config/opencode`):
  `node_modules/`, `package*.json` (npm deps for its plugins), `plugins/`,
  `tui.json`, `tui.jsonc`, `.claude/`
