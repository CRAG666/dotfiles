# AI harness configs

Configs for the AI coding harnesses, installed with `just harness`
(also pulled in by `just init`).

| Directory  | Install target       | Method                          |
| ---------- | -------------------- | ------------------------------- |
| `pi/`      | `~/.pi/agent/`       | symlinks (per file)             |
| `claude/`  | `~/.claude/`         | symlinks (per file) + copy of `settings.json` |
| `opencode/`| `~/.config/opencode/`| per-file symlinks (config only)     |

Plus `skills/` (repo root) linked into `~/.agents/skills`, the Agent Skills
directory pi and opencode read. Claude only reads `~/.claude/skills`, so that
directory holds one link per skill into `~/.agents/skills`.
`just harness` runs `agents-skills add` with the `shared_skills` of the
justfile; `agents-skills` alone opens a fuzzy picker (Tab marks, Enter adds,
Ctrl-R removes) and `-l` works on the project's `.agents/skills` and
`.claude/skills` instead.
Each harness also carries
its `themes/` (eyes light/dark variants); `just harness` links them into the
live theme dirs and `local/bin/eyes-theme` flips the active one.

`just harness` also installs Herdr: herdr-core through mise
(`config/mise/config.toml`) and, when missing, herdr-app with its official
installer, which then finds the mise core and skips its own. The app updates
itself; `mise upgrade` updates the core. `hc` is `local/bin/hc`, linked by
`just link`.

It also adds the Inciteful MCP server (citation-network search, no key) to
Claude (`~/.claude.json`) and pi (`~/.pi/agent/mcp.json`) with their own `mcp
add`, since both files hold machine-local state; opencode reads it from
`opencode.json`.

OpenAlex (paper search by topic) needs a free account, so sign in once per
machine: `pi mcp login openalex` and `opencode mcp auth openalex`. In Claude it
is a connector of the claude.ai account, added from its directory, not by the
recipe.

## One system prompt

`pi/APPEND_SYSTEM.md` is the system prompt of every harness: `claude/CLAUDE.md`
and `opencode/AGENTS.md` are symlinks to it, so `just harness` installs the
same file as `~/.pi/agent/APPEND_SYSTEM.md`, `~/.claude/CLAUDE.md` and
`~/.config/opencode/AGENTS.md`.

## settings.json

pi's is a symlink like the rest: pi and `eyes-theme` both write through it, so
what you change inside pi (model, `pi install`) shows up in `git diff`. So do
`lastChangelogVersion` and `extensionChangelogVersions` when pi or a package
updates.

Claude's is a **copy**, because Claude Code saves `/model` and `/effort` there
(the first existing copy is kept as `settings.json.bak`). Edit it here and
re-run `just harness`: it merges the repo file over the installed one, so the
repo wins and the keys only the installed file has stay. To drop a key, remove
it from both. The effort (`effortLevel`, `modelSettings`) stays out of the repo:
each machine keeps its own.

## What stays untracked (machine-local)

- pi: `auth.json`, `mcp.json`, `models-store.json`, `trust.json`, `sessions/`, `npm/`,
  `extensions/`
- claude: `settings.local.json`, `.credentials.json`, `history.jsonl`,
  `sessions/`, `projects/`
- opencode (runtime, lives only in the real `~/.config/opencode`):
  `node_modules/`, `package*.json` (npm deps for its plugins), `plugins/`,
  `tui.json`, `tui.jsonc`, `.claude/`
