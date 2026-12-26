# With det

`det` (the `determinist` skill, Determinist repo) wraps a project that has a `det.toml` in a fixed cycle: spec, red, green, refactor. Hooks reject edits that do not belong to the phase. Each phase ends on a gate that is a command: model checker, tests, conformance of the code with the spec, static checks, seeded bugs.

That is already an orchestrator for work inside the project. Use it instead of building the cycle out of workers.

## Who does what

| Contract field | In a det project |
| --- | --- |
| Outcome | the task file given to `det run` |
| Writes | set by the phase: spec in spec, tests in red, code in green, code and tests in refactor |
| Budget | `[limits]` in `det.toml`: failed checks per session, changed lines of code per green, disputes per cycle |
| Acceptance | the phase gate: `det test` exits 0 |
| Model and effort | `[agent]` in `det.toml`: the launch command and the effort ladder, per phase if needed |
| Handoff | `.det/log.jsonl`: checks, denied edits, surviving bugs, disputes, and each session with turns, tokens and cost |

## Launching

- Write the task file: the behaviour wanted and its contract, sized so that one green phase fits the changed-line limit. One task per run.
- From the project root, in the background: `det run path/to/task.md`. Exit 0 means complete. Any other exit names the phase that needs a person. Running it again resumes at that phase.
- Code that already exists: `det trust` once before the first run, or the first cycle verifies the whole code base.

## Rules that change

- **One writer per det project at a time.** `det` keeps one phase per `det.toml` and seeds bugs in the working files. Parallelize across det projects (directories with their own `det.toml`), never inside one.
- **Tests come first.** Red does not advance without a test file, and a worker in green cannot write tests. Never assign "implement X with tests" as one green task: use `det run`, or a red assignment followed by a green one.
- **A wrong test is disputed, not worked around.** A green worker that cannot satisfy a test because the test contradicts the task or the spec runs `det dispute "<test>: <why>"` and stops; the cycle returns to red. Put this in the contract of any worker you place in green yourself.
- **Start red higher than green.** A wrong test fails at every effort level in green and burns the whole ladder. Give red a ladder that starts one level above green (`[agent.phase_efforts]`).
- **No extra checks, no rule edits.** Add no acceptance check on top of the gate. No worker edits `det.toml`, `.det/`, or the spec outside the spec phase.
- **Interactive workers need their limits stated.** A worker that runs under the hooks without `det run` gets its numbers from you: read `det status` and put them in the contract.

## Accepting a run

1. The exit code of `det run`.
2. `det test` in the project yourself: the red gate should report that nothing fails.
3. `.det/log.jsonl`: the effort each phase reached, denied edits, surviving bugs, disputes. A ladder that reached the top or a dispute is a finding to report even when the run passed.
4. If test files that were already accepted changed, `det mutate` re-verifies all the code.

What `det` does not check is still yours to check: behaviour that neither the spec nor the tests mention.

## Cost seen so far

One small Python task, Claude Haiku, one run each, all judged by the same reference tests:

| Setup | Output tokens | Outcome |
| --- | --- | --- |
| One session, maximum effort, no det | 104k | correct |
| One session, low effort, no det | 6k | correct |
| `det run`, code first, low effort | 11k in 3 sessions | correct and verified |
| `det run`, tests first, red at low effort | 20k in 4 sessions | stopped for a person: red wrote a wrong test |
| `det run`, tests first, red at medium effort | 15k in 3 sessions | correct and verified, every gate passed first time |

`det` did not save tokens on a task the model gets right at low effort. It made the low-effort result verified, and it stopped instead of shipping when a wrong test and the spec disagreed.
