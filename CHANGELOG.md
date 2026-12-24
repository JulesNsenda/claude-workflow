# Changelog

Notable changes to this repo, newest first. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

This is a configuration repo rather than a library, so "breaking" is read
against the **installed surface**, not an API: **major** is anything that
changes where the installer writes, removes or renames an agent, skill, or
hard rule that existing setups already depend on, or renames the plugin
namespace; **minor** adds an agent,
skill, script, or rule; **patch** is fixes and wording. The version here is the
same one declared in
[`.claude-plugin/plugin.json`](./.claude-plugin/plugin.json) — the git tag and
the plugin manifest are kept in step, since a plugin install reads the manifest
and a clone reads the tag.

## [Unreleased]

Minor: rules and report fields added for #42, `plan-gates` fix loops bounded,
for #48 two linter canaries and a weekly smoke run that files an issue when
it fails, for #35 an opt-in plan gate hook, and for part of #36 (with #43) an
opt-in computed review verdict: a new script, hook fragment, run-stats key and
table column; nothing renamed. The full-gear trigger, one `plan-gates` step and
the fix-loop acceptance rule are replaced (see Changed and Removed).

### Added

- **A plan gate a project can opt into** (#35), the first hook this repo ships.
  `skills/plan-gates/plan-gate.sh`, wired per project by merging
  `skills/plan-gates/plan-gate-hook.json` into the project's
  `.claude/settings.local.json`, denies the file tools (`Edit`, `Write`,
  `NotebookEdit`; the matcher also names `MultiEdit` in case it returns) on
  files in the project unless an approved plan is open under `docs/plans/`. The shipped `settings.json` is unchanged, so a project that has
  not opted in runs no hook. `CLAUDE_PLAN_GATE=off` overrides it, visibly. It
  needs `jq`, and Git Bash on Windows. The model writes the approval marker and
  `Bash` writes are not seen, so it catches drift and is no defence against
  intent. Its fixtures, `scripts/tests/plan-gate.sh`, run in a CI job of their
  own. Opting in and the limits: `guide/install.md`, *Plan gate*.
- **A computed review verdict a project can opt into** (#36, #43).
  `skills/plan-gates/review-verdict.sh`, with its capture hooks in
  `skills/plan-gates/review-capture-hook.json` (`SessionStart`, `SubagentStart`,
  `SubagentStop`), merged into the project's `.claude/settings.local.json`. The
  harness captures the report, model and effort of each `security-critic`,
  `architecture-critic` and `bug-hunter` run, outside the work tree, and the
  script answers `PASS` or `BLOCKED`: a report that is missing, below the effort
  floor, not reviewed or without its closing line blocks, as does anything the
  script cannot read. It does not judge findings, the model, task-fit critics,
  the built-in reviews or tests, and it catches drift, not intent. The shipped
  `settings.json` is unchanged, so a project that has not opted in runs as
  before. A plugin install has no `~/.claude/skills/plan-gates` link, so
  plugin-route runs are not opted in and run as before (unless the project's
  settings still name the capture script: then the run stops to ask). Needs `jq`, and Git Bash on Windows, where the three hooks are
  unmeasured. Fixtures, `scripts/tests/review-verdict.sh`, run in a CI job of
  their own. Opting in, taking a project out and cleaning up the records:
  `guide/install.md`, *Review verdict*.
- **A `verdicts` run-stats key** (#36): `none`, `unknown` or `P<n>/B<n>`, copied
  from `review-verdict.sh tally`, listed in a new `VERDICTS` column and never a
  ratio counter. A block without it reads as `none`, so older plans stay valid.
- **The two linters CI runs now prove they can still fail** (#48). shellcheck
  comes with the runner image, and so does PSScriptAnalyzer (1.25.0 on the
  ubuntu 26.04 image 20261214), which the job upgrades from PSGallery only when
  the gallery is newer. Both are unpinned, so either can change with no commit
  here, and one that stopped flagging looks the same as a clean tree.
  `scripts/tests/shellcheck-canary.sh` and
  `scripts/tests/psscriptanalyzer-canary.ps1` run before their job's lint: a
  known-bad file must be refused naming the rule, and a known-good one must
  pass. The PowerShell verdict moved from inline in `ci.yml` to
  `scripts/psscriptanalyzer-lint.ps1`, so the canary exercises the code the
  real lint runs. A `.ps1` file with a syntax error, which used to pass, now
  fails the lint: parse errors are a severity of their own and were filtered
  out. The lint also ignores a `PSScriptAnalyzerSettings.psd1` beside a linted
  file and reads a bracketed file name literally, and the shellcheck step unsets
  `SHELLCHECK_OPTS`. The PowerShell job also lints the two new `.ps1` files,
  prints the module version that loads and checks out without credentials.
- **Every CI check now runs weekly, with no commit** (#48).
  `.github/workflows/smoke.yml` calls `ci.yml`, which gains a `workflow_call`
  trigger, on Mondays, on dispatch, and on a pull request that touches a
  workflow. The run is red unless the called CI run succeeded and the leak job
  scanned (a pull request may report a skip): that job skips an empty
  `LEAK_BLOCKLIST` secret and passes, so `ci.yml` now returns a `leak_scanned`
  output. A scheduled or dispatched run that fails opens an issue titled
  `Scheduled smoke run failed` (with the ref, off `main`) or comments on it,
  and the next pass closes it; a pass whose ref has moved on closes nothing,
  and a failed issue call turns the run red. The verdict step, the issue step
  and the leak job's scan step have
  fixtures, `scripts/tests/smoke-verdict.sh`, in a CI job of their own.
  `guide/maintaining.md` says what an operator does, and the smoke run row of
  `guide/gate-audit.md` what it does not cover.

### Changed

- **A `plan-gates` plan now carries its approval in a fixed line** (#35), in
  every project, opted in or not. Step 5 opens the plan with a shipped header,
  `Status: draft`. Step 6 sets `Status: approved` and quotes the user's own
  approval, which a standing unattended instruction is not. A re-plan goes back
  to `draft`; step 12, an abort, a split or any earlier stop sets
  `Status: closed`. An early stop or a re-plan drops the quoted line, while
  step 12 keeps it as the record of who approved what shipped. A gate deny on a
  Skip or Light change needs only that header and a one-line Goal, with no panel.
  The escape list takes its definition of a plan file from the header of
  `plan-gate.sh`, so it now means `.md` files only.
- **`plan-gates` runs the computed verdict in an opted-in project** (#36): a
  pass is opened before reviewers are spawned and closed after they return, a
  waiver never turns a blocked pass into a passed one, and the ledger's
  `verdicts` is copied from the script and checked again at close.
- **A plan file's slug is restricted on every run**, opted in or not: letters,
  digits, `.`, `_` and `-`, at most 53 characters, so that the dated file name
  can name the verdict's passes.
- **The design note *Why no hooks?* is now *Why so few hooks?*** (#35, #36), with
  why the plan gate and the verdict's capture ship, and what they do not defend.
- **`plan-gates` fix loops now converge.** A run on one shell script went five
  review passes and six fix loops without finishing: every `scope: fix`
  finding blocked at any severity, the full panel re-read the whole change at
  `xhigh` each loop, and the third-loop stop was only an offer.
  - A fix-loop pass is a re-check: only the reviewers whose findings the fix
    actions (plus `bug-hunter` when the fix changed anything the project runs
    or loads as instructions), each at its own pin.
  - Only a `high`/`critical` `scope: fix` finding, or any finding that makes a
    Goal case worse than before the change, blocks; a medium/low one left open
    is counted as dropped and listed as a follow-up (outward text gives a count).
  - Two fix loops per plan-item, then commit with follow-ups or cut (either
    once Gates 3–5 pass), or re-plan as a new approval stop that does not reset
    the count; never "continue", unattended runs included.
  - The plan draft carries a threat model the panel can challenge, kept as a
    **Threat model and out of scope** section; a plan-item fixing more than
    about three Goal cases is split; a fix that replaces the approach is a
    re-plan.
  - Root `CLAUDE.md` full-gear test: a miss would be unrecoverable (auth,
    payments, data loss, a secret published with no backstop), replacing
    "security-sensitive". `xhigh` follows the same test, for the plan pass and
    each plan-item's first Gate 2 pass; `effort_diff` records those passes.

- **A check that did no work no longer counts as a pass** (#42, instruction
  level).
  - `security-critic`, `architecture-critic` and `bug-hunter` close every
    report with `end — <N> findings` and have three outcomes: findings,
    `n/a — <reason>`, or `not reviewed — <why>`; each agent file lists its own
    conditions. A `bug-hunter` `n/a` needs a run that reached a changed or new
    file; reading alone is not enough.
  - `plan-gates` gains *Report validity* (Phase 1 step 4) for the plan-stage
    panel and Gate 2: a report needs a `model:` line at the frontier tier (or
    the tier the user lowered that reviewer to), at least one outcome and a
    matching `end —` line. Anything else is re-run once, then the user is
    asked to waive or abort; any `not reviewed` asks at once. `/code-review`
    and `/security-review` with a missing result, an error, or "nothing to
    review" on a non-empty change count as invalid too.
  - `plan-gates` Gate 1 defines *the change* (the diff against `HEAD` plus new
    untracked files, plan files excluded), rebuilt and handed verbatim to every
    `Agent`-spawned reviewer and to the test pass; the built-in reviews take no
    brief, and Gate 2 records that they did not see new files. Gate 1 stops
    before review when the plan file is missing or unreadable, has no checklist
    items for the plan-item, or the change is empty. `test-runner` and the
    `test` skill map their change surface from it, falling back to `git diff`.
  - The root `CLAUDE.md` hard rule "Nothing is done until it is tested" now
    says, in every gear, that a reviewer report holding a `not reviewed`
    outcome, or one that errored, never came, or is empty or cut off, does
    not count as passing.
  - Run stats: `agents_spawned` now includes report-validity re-runs, so it is
    not comparable with earlier runs; a report-validity re-run or stop is not
    a fix loop and is not listed in `gates_failed`.
  - `guide/gate-audit.md` is regraded against what landed.

### Removed

- **`plan-gates` Gate 2 no longer cross-checks each `model:` line against the
  agent's own pin, or runs `/model` before re-running a critic that came back
  on a fallback model.** *Report validity*'s frontier-tier check replaces it;
  a fallback below the frontier tier now shows as an invalid report, and the
  waiver question says so.

### Fixed

- **`scripts/leak-check.sh` says what it covered, and no longer passes having
  searched less than intended.** Every run prints the repo it scanned, the
  number of tracked files and the number of patterns. Two quiet passes now
  exit 2: running from another project's folder (the search really ran there
  and really found nothing) and a repo with no tracked files. The scanned repo
  must be the one the script lives in; to scan another, run from it with
  `LEAK_CHECK_REPO=<path>` naming it. Every counted file is searched: the
  index as well as the work tree, so a tracked file deleted locally or left
  out of a sparse checkout is no longer skipped. A `git grep` match that names
  no file is an error too, and so is an index entry whose object cannot be read
  (it used to read as "no match"; a git warning on stderr is not an error). The
  repo is identified by its git common dir, not its work-tree path, so a run
  from a linked worktree of the same repo (and a pre-commit hook there) scans
  that worktree; a submodule or any other repo is refused. `LEAK_CHECK_REPO`
  names a tree on purpose, so the run must be from that very tree (and that
  tree's own repo): a sibling worktree is refused too, as is a repo whose
  `core.worktree` points at it. The caller's git environment (`GIT_DIR`,
  `GIT_WORK_TREE`, `GIT_LITERAL_PATHSPECS`, ...) has no effect on what is
  scanned, except as described next, and `git replace` objects are not
  followed; `GIT_CONFIG*` and the transport variables are kept, and trace
  output and a configured `core.fsmonitor` hook no longer count as errors. A
  `GIT_DIR` or `GIT_COMMON_DIR` that names another repo than the current
  directory's, or a `GIT_WORK_TREE` that names another tree, is refused. That
  also refuses layouts with no discoverable `.git` (vcsh, a bare
  `--git-dir`/`--work-tree` dotfiles setup): unsupported, with no workaround, and
  a narrowing against 2.4.0, which scanned them. To scan another repo, run from
  it with `LEAK_CHECK_REPO=<path>` naming it. A pre-commit hook's temporary
  index (`GIT_INDEX_FILE`, resolved as git resolves it, with
  `GIT_OBJECT_DIRECTORY` and the alternates) is read, as an extra pass. It must
  name a file; a relative one with `GIT_DIR` set is refused when the hook runs
  anywhere but the top of the work tree (git reads it from the current
  directory there, so the hook and the commit could read different files); a
  newline in either variable is refused; so is a hook that changes into a
  subdirectory when git gave it `GIT_WORK_TREE` (as `git --work-tree=<dir>
  commit` does) or a relative `GIT_DIR`. A tracked-file list that cannot be
  read is refused. Reached through a symlink (a hook, a `PATH` entry), the
  script now names the repo of its target, not of the link, which it used to
  refuse as "not inside a git work tree" (a link inside another project to
  this clone's guard is now refused as the wrong repo: copy the script there,
  or set `LEAK_CHECK_REPO`); a newline in the link's path or target, a symlink
  loop past 64 hops or an unreadable link is refused, and so is a run fed on
  stdin (`bash < leak-check.sh`), which used to stop on a bash "unbound
  variable" error. New fixtures for each, verified by mutation.
- **`scripts/leak-check.sh` reads a blocklist saved with a byte-order mark.**
  An editor's "UTF-8 with BOM" made the mark part of the first pattern, which
  then matched nothing: a one-pattern list reported clean over a matching
  file. Marks are now stripped from the start of every line (a list joined
  with `cat` can carry one mid-file), and a blocklist the filter fails to
  read in full is refused rather than scanned short. Also: with no argument,
  no `LEAK_BLOCKLIST_FILE` and `HOME` unset or empty, the guard refuses (exit
  2) instead of stopping on a bash error with exit 1, the BLOCKED code (an
  empty `HOME` used to skip); and an interrupted run (Ctrl-C, a cancelled CI
  job) exits 2 saying nothing was checked, and removes its temp files.
- **`scripts/leak-check.sh` reads names and symlink targets, and never prints a
  matching name.** `git grep` reads file content only, so a secret in a tracked
  file's name, or in a symlink's target (its blob, which `git grep` skips),
  passed as clean. Both are now matched, from every index the guard reads; a
  link's work-tree target too, and a path whose type changed in the work tree (a
  file swapped for a link or back), and a link checked out as a plain file under
  `core.symlinks=false` (Git for Windows' default), since `git commit -a`
  carries them. A name is matched whole and by each path component, so an
  anchored pattern (`^...$`) matches a name in a subdirectory. A matching name
  is now withheld from every list, including the content list (checked raw, not
  in git's quoted form): a file whose name and content both matched used to be
  printed by name, secret included, in the BLOCKED output (and so in a public CI
  log). A listed path holding a control character is printed in `%q` form, so it
  cannot start a line of its own. Known limits, unchanged: content stored as
  UTF-16 is not matched, and case-insensitive matching of non-ASCII letters
  follows the caller's locale (under a C locale `ä` does not match `Ä`).

## [2.4.0] - 2026-12-10

Minor: new fixture-suite scripts under `scripts/tests/` and a new CI job. They
run in CI and from the clone; nothing new is installed, and nothing is removed
or renamed.

### Added

- **The CI fixtures run from `scripts/tests/`, one file per step.** The
  ref-check, version-check and run-stats fixture steps moved out of
  `.github/workflows/ci.yml` into `scripts/tests/<suite>.d/`, byte-identical
  after a one-line guard, so shellcheck now lints them and one command runs a
  suite locally: `bash scripts/tests/<suite>.sh [<name>... | --list]`. A shared
  runner, `scripts/tests/steps.sh`, runs each step as CI does (`bash -e`, a
  shared `RUNNER_TEMP`, the repo root as cwd) with the caller's git
  configuration and shell start-up variables kept out; its own self-test runs
  as a new `step-runner` CI job. CI-only: nothing new is installed.

### Changed

- **CI lints every shell file in `scripts/` and `scripts/tests/`** with
  `shellcheck -x`, and the UTF-8 check covers every tracked shell script.
- **CI checkouts that run fixture suites use `persist-credentials: false`.**

### Fixed

- **Fixture 40 of the run-stats suite skips where `chmod 000` is ignored**
  (NTFS under Git Bash) instead of failing every local Windows run.

## [2.3.0] - 2026-12-10

Minor: `test-runner` gains a run-only mode and the `bug-hunter` tagging rule
changes, both on every installed machine. Nothing removed or renamed.

### Added

- **`ref-check.sh` checks agent and skill names in `guide/*.md`.** The same
  forward rule as `CLAUDE.md` and the skills applies (hyphenated tokens, and
  tokens followed by a role word), so renaming an agent or skill fails CI
  while the guide still names the old one. Fragments ending in `-` are skipped
  and a short guide-only exemption list covers settings values and plugin
  names. A guide mention never satisfies the reverse check, guide files are
  listed through git, and an empty guide extraction fails loudly.
- **`test-runner` has a run-only mode.** Gate 4's overlap relied on the brief
  alone to keep the test pass from writing; the agent file now defines the
  mode: run and report, change no file outside the suite's own ignored output.

### Changed

- **The `bug-hunter` removal threshold is countable.** A finding of medium or
  higher that only it raised can no longer be dropped without a reason, and is
  tagged once at its final disposition: `[bug-hunter only]` or
  `[bug-hunter only, rejected]`. The second test is now "rejected outnumber
  actioned", counted from 2.3.0, instead of a `/code-review` rejection rate
  nothing recorded.
- **Fenced examples are not escapes.** `scripts/run-stats.example.md` defines
  it once: an `escape:` line inside a fenced code block is neither counted nor
  harvested, and an unclosed fence is not a fence.

### Fixed

- **The escape-list listing uses `ls-files -z`**, so a file name git would
  quote is no longer missed.
- **The run-stats ledger is updated right after each Gate 2 triage**, before
  any other tool call, so a session that ends mid-run leaves real running
  totals rather than `unknown`.

## [2.2.1] - 2026-12-10

Patch: fixes to the leak guard and to how `bug-hunter` grades a refused call.
The added fixture suites are CI-only and install nothing.

### Fixed

- **`scripts/leak-check.sh` no longer reports a false "clean".** It used to
  when `git grep` failed (a bad regex, or outside a work tree), when run from
  a subdirectory (only that subtree was searched), for binary files or files
  marked binary, for a blocklist saved with CRLF, and for an empty blocklist.
  Each now fails or is scanned; errors exit 2, and patterns are still never
  echoed. Ten fixtures run in CI, before the secret check.

### Added

- **CI runs the `bug-hunter` copy-recipe fixtures** (`scripts/tests/`), against
  the block extracted from `agents/bug-hunter.md`: 19 cases (one is skipped
  on a case-sensitive filesystem). Every older version of the block fails at
  least two of them on Linux.

### Changed

- **`bug-hunter` grades a call the harness refuses `not runnable here`** (a
  permission denial or hook block, not command output), quoting the denial
  redacted, and never re-issues it in another form, split up or by another
  tool.

## [2.2.0] - 2026-12-10

Minor: the memory hard rule changes behaviour on every installed machine, and
the README splits into `guide/`. Nothing removed or renamed.

### Changed

- **Memory is saved when a lesson surfaces, not only "when a task ends".** The
  hard rule in `CLAUDE.md` now tells the main session to save durable decisions
  and gotchas unasked as they come up, to update an existing entry rather than
  add a near-duplicate, and never to save what git history holds. Subagents put
  lessons in their report instead. `plan-gates`' *Capture what you learned*
  becomes a final sweep. A long session never clearly "ends", and context
  compaction could drop what was never written.
- **The README is now a one-screen overview.** The long-form sections moved,
  word for word, into [`guide/`](./guide/): workflow diagram, models and
  effort, harness assumptions, `bug-hunter` design notes, run stats, memory,
  install, design notes, maintaining. The pointers in `CLAUDE.md`, the
  `plan-gates` skill, `agents/explore.md` and `scripts/plugin-validate.sh`
  name the new files. A *Releases* stub keeps the old `README.md#releases` link
  working. Where the old sections went, for links in earlier entries:
  *As a diagram* → `guide/workflow.md`; *Assumptions, and the knobs behind
  them* and *Model assumptions* → `guide/models-and-effort.md`; *Nesting* and
  *Harness assumptions* → `guide/harness.md`; the `bug-hunter` section →
  `guide/executing-critic.md`; *Measuring the workflow* → `guide/run-stats.md`;
  *Memory* → `guide/memory.md`; *Install*, *What the installer does*,
  *Uninstall*, *Alternative: load as a plugin*, *Local, private overrides* and
  *Making your own skill* → `guide/install.md`; *Why no hooks?* →
  `guide/design-notes.md`; *Repo hygiene* and *Releases* →
  `guide/maintaining.md`.
- **`ref-check.sh` check 4 covers `guide/*.md`.** Each guide file's relative
  links must exist, resolved from `guide/`; one leading `../` back to the repo
  root is allowed there and nothing else climbs. A fixture per new failure
  message, plus a zero-links floor.

## [2.1.0] - 2026-12-10

Minor: adds the `bug-hunter` agent and the escape list that feeds its brief.
Nothing removed or renamed.

### Added

- **`bug-hunter`, an executing diff-stage critic for Gate 2.** It runs at the
  frontier tier and hunts defects by reproducing them in a disposable copy of
  the tree (scrubbed environment, closed git command list) rather than reading
  code for a topic. Each finding carries an evidence field: `reproduced`,
  `not runnable here` or `tried, not reproduced`. The README's section on it
  records the injection residual, the removal threshold and what was declined.
  Before release it was checked against seeded historical escapes and an
  injection bait in a disposable copy.
- **An escape list for its brief.** A defect both reviewer passes missed is
  now noted in the plan as a fixed `escape: <category> — <one line>` line,
  defined in `scripts/run-stats.example.md`. The orchestrator extracts those lines from the project's other dated plan
  files and hands them over as data; with none,
  the brief says `history: none usable`. Old plans need no backfill.

### Changed

- **Gate 2 launches every reviewer in one message**, `/code-review` alongside,
  not only the plan panel.
- **One fix-loop acceptance rule for every reviewer.** Findings keep their true
  severity and carry `scope: fix | earlier`; only `fix` findings hold the loop
  open, and a blocking finding is actioned or rejected with a written reason,
  never dropped.
- **Gate 3 and Gate 4 may overlap, opt-in.** Only on the background
  `test-runner` route, only as a run-only re-run (in practice the *Re-verify after simplifying*
  re-run), and only
  when the two share no state. A content fingerprint of the working tree, taken
  before and after, checks that the overlap held and fails closed. Otherwise
  the gates run in sequence.
- **The agent budget in *Commit per plan-item* is about 7 per plan-item** (was
  about 6), for the extra Gate 2 reviewer.
- **`scripts/run-stats.example.md`** states cross-reviewer dedupe once for the
  `findings_*` keys, scopes the `effort_*` keys to the two predefined critics,
  and defines the `escape:` line. The parser and the example's yaml block are unchanged.

## [2.0.1] - 2026-12-09

Patch: re-checked against Claude Code 2.1.340. No agent, skill, rule or
setting changes.

### Changed

- **CI's plugin validation is pinned to Claude Code 2.1.340** (was 2.1.332),
  with the new tarball's integrity. Under 2.1.340 the committed tree still draws
  exactly the root `CLAUDE.md` warning and `ICON_MISSING`, so
  `plugin-validate.sh` needed no change.
- **README version stamps re-checked claim by claim.** Claims sourced from the
  docs, `--help`, the Agent tool description and the validator now say 2.1.340.
  Behaviour read out of the 2.1.332 binary was not re-derived and keeps its
  2.1.332 stamp.
- **`lockedEffortLevel` recorded among the effort caps**, as far as the 2.1.340
  CHANGELOG states it. Its precedence is marked unverified.

### Fixed

- **`opus` on Microsoft Foundry is Opus 5.5, not Opus 4.6.** The README's
  "watch this edge" note was stale against the current model-config docs. It is
  replaced by the risk that remains: when the default isn't available on
  Foundry, the docs say Claude Code switches to an older model with no
  documented notice, so pin `ANTHROPIC_DEFAULT_OPUS_MODEL` there.

## [2.0.0] - 2026-11-28

Major: the plugin namespace is renamed (`claude-workflow` → `gated-workflow`),
so every plugin-namespaced name, permission rule and hook matcher that spells
the old one needs updating. Alongside it, the model, effort and Explore facts
are re-checked against Claude Code 2.1.332, effort is now pinned or set at
spawn time, and a pinned-CLI plugin validation job joins CI.

### Changed

- **The plugin is now `gated-workflow`.** Claude Code 2.1.332's `claude plugin
  validate` reserves names starting with `claude-`, so the old manifest no
  longer validated. The repo, the clone path and the installers keep the
  `claude-workflow` name; only the plugin namespace moves, so
  `claude-workflow:<name>` becomes `gated-workflow:<name>`. **Migration:**
  follow the per-route steps in the README's *Alternative: load as a plugin*
  section (unload or uninstall the old copy and confirm it is gone with
  `claude plugin list` before loading the new one, or every agent registers
  twice), and **update any permission rules or hook matchers that name
  `claude-workflow:<name>`** — nothing rewrites those for you. Symlink
  installs are unaffected.
- **Mid-tier agents and `Explore` now pin effort.** `implementer` and
  `test-runner` pin `effort: high`; the `Explore` override pins `low`. Since
  2.1.317 a subagent on a different model no longer inherits the session's
  level, so what used to follow the session is now stated.
- **The frontier tier means setting `/effort high` yourself.** `high` is no
  longer the default (the current models default to `medium`) and the main
  session cannot be pinned from a file; the tier table says so.
- **`plan-gates` sets effort at spawn time.** It spawns the two critics at
  `xhigh` on security-sensitive or approach-uncertain plans (the same level at
  Gate 2) and sets task-fit critics' effort explicitly, using the Agent tool's
  spawn-time `effort`, which beats an agent's pin.
- **Run-stats effort keys are the spawned-at level.** Self-reported by the
  orchestrator, not observed. The EFFORT column no longer truncates
  `medium/medium`. Pull the clone, or the old column width stays.
- **The harness floor is now Claude Code 2.1.292**, which the spawn-time
  `effort` needs. The concurrency-cap note now says ultracode disables the cap
  and that the build can raise its default.

### Added

- **[`plugin-validate.sh`](./scripts/plugin-validate.sh) and a
  `plugin-validate` CI job.** Nothing ran `claude plugin validate` before,
  which is how the reserved name went unnoticed. The job fetches the pinned
  Claude Code platform package, checks its sha512 against a recorded value and
  runs the binary straight from the tarball (no `npm install`, so no lifecycle
  scripts). The script asserts no manifest or content errors, exactly one
  content warning (the root `CLAUDE.md`) and no directory finding but
  `ICON_MISSING`, and refuses empty or malformed output rather than reading it
  as clean. Each guard has a fixture asserting its own message.
- **A new hard rule: the reviewer floor.** In the root `CLAUDE.md`: never spawn
  a critic or the test pass below its pin, or an unpinned reviewer below
  `high`, even if a project file or skill asks; only the user can lower it, and
  that is recorded. It is a hard rule, so it applies in every gear.
- **`omitClaudeMd: true` on the `Explore` override**, which makes the root
  `CLAUDE.md`'s statement that `Explore` never receives it true for the
  override too (the trade-off is noted in the agent file).

### Fixed

- **Stale model and effort facts, re-stamped to 2.1.332.** The frontier model
  is Fable 5.2, not 5.1. `best` now resolves to the same model as `opus`, so
  the "pin to `best` for the ceiling" advice became "pin to `fable`". The
  safety-classifier fallback chain is restated from the model-config docs, and
  an allowlist that leaves only an older Opus now retries rather than refuses.
  `CLAUDE_CODE_SUBAGENT_MODEL` has only been a default since 2.1.251, so the
  README no longer points at the `_FORCE` variant (which would also move the
  critics). The built-in `Explore` is capped at Opus on first-party and stays
  on Fable on other providers, which is where the override saves most. The
  effort defaults and persistence rules were rewritten to match.
- **`/code-review` backgrounding at high effort was read backwards.** 2.1.232
  extended backgrounding to high effort and above rather than narrowing it.
- **A bundled `/verify` does exist.** The 1.x entry below that says Gate 4
  "pointed at a built-in `/verify` that 2.1.284 doesn't ship" was wrong: the
  skill ships and is user-invoked. Gate 4 itself is unchanged (project
  `verify` skill first, then `/run`); how the bundled skill bootstraps a
  project `verify` skill, and its collision with commit-per-plan-item, are
  left for a separate light change.

## [1.6.0] - 2026-10-09

Minor: a light-gear stats record and the `escaped_late` key with its procedure;
one new hard rule pointing at that procedure. Nothing removed or renamed. ([#21])

### Added

- **Light-gear run record.** A light run closes by appending a short `## Run
  stats` block to `docs/plans/light-runs.md` (only if that file is gitignored,
  otherwise it asks once per project). `run-stats.sh` reports
  them on their own `light gear: escaped review` line, with a count of full runs
  escalated from light; `gear` now accepts `full` or `light` and lists anything
  else by file:line.
- **Late escapes.** A fix traced to a commit named in a closed, gitignored
  full-gear plan can be recorded against that run as `escaped_late`, after the
  user confirms, and `run-stats.sh` adds an `escaped incl. found after merge`
  line when the sum is above 0. The procedure is under *Late escapes* in
  `scripts/run-stats.example.md`. Pull the clone, or the new key reads as an
  unparsable line.

### Changed

- **Light records no longer carry a `Commit:` line.** Light runs are not
  eligible for late escapes.
- **The fix-loop tally skips runs with a bad `gear`.** They have no partition
  to be scored in, so they no longer feed the per-gate counts.
- **The `run-stats.sh` headline is computed over full-gear runs only.** Output
  is byte-identical on an all-full corpus. With no full run it prints `No
  full-gear run — headline ratios omitted.` and omits the rejection and
  "dropped" lines. When full runs exist but none is complete, the message is now
  `No full-gear run had a complete set of counters — no headline ratios
  computed.` Pull the clone, or a light block's missing plan keys read as
  unknown counters.

## [1.5.0] - 2026-10-09

Minor: two new `plan-gates` rules (project-aware critics, plan sizing); nothing
removed or renamed. ([#19])

### Changed

- **`plan-gates` prefers project-aware critics.** If a project-specific review
  agent is available it becomes a task-fit critic at the plan and the diff
  review (as-is only if read-only and severity-tagged); convention sources are
  named by path in every critic's brief, since subagents can't invoke skills.
  Rejection ran highest where critics didn't know the house conventions
  (observed, uncontrolled).
- **`plan-gates` sizes the plan.** A plan-item is defined as one independently
  committable unit. More than one independent concern means proposing a split
  (or a separate light-gear change); a third fix loop on one item, or agents
  spent at about twice the plan's own budget, stops the run to offer a re-plan
  or a split. Large runs are where review stops converging.

## [1.4.0] - 2026-10-09

Minor: a new run-stats sentinel and key, and a changed `plan-gates` procedure
(the stats block is seeded at plan time and kept as a running ledger); nothing
removed — `gates_failed_first_pass` still parses. ([#17])

### Added

- **`pending` sentinel for run stats.** An abandoned or in-flight run used to
  look finished, with structural zeros feeding the ratios. A key holding
  `pending` ("not reached yet", distinct from `unknown`, "not knowable") now
  keeps the run out of the ratios and lists it as still pending by `file:line`.
- **`gates_failed` list key.** Records *which* gates needed a fix loop (`none`,
  `pending`, `unknown`, or a list such as `2,4`), and the aggregator tallies it
  per gate, so the stats say where the loops happen rather than only how many.
- **A *Filled at* column** in `scripts/run-stats.example.md`, naming the
  checkpoint at which each key is written.
- **CI check that tracked Markdown is valid UTF-8**, with a broken fixture that
  asserts its own failure message. A Windows tool once wrote cp1252 dashes into
  the run-stats format doc, which render as garbage on GitHub; CI stayed green
  because nothing parses prose.

### Changed

- **`plan-gates` seeds Run stats at plan time and keeps it as a running
  ledger.** Writing the block only at the end meant an interrupted run left no
  trace. The block is now seeded when the plan file is written, updated at each
  checkpoint, and closed observably before the change summary, which now
  carries one composed Run stats line. `escaped` stays `pending` until close so
  an abandoned run cannot enter the ratios with a structural zero.

### Deprecated

- **`gates_failed_first_pass` is legacy-only.** Old blocks still parse (shown
  as `n=2` in the GATES column); new blocks write `gates_failed` instead.

## [1.3.1] - 2026-10-08

Patch: fixes to the run-stats aggregator, which is not part of the installed
surface. No agent, skill, rule or installer change. ([#15])

### Fixed

- **Unfinished runs were hidden.** A `## Run stats` heading followed by prose
  instead of a fenced block was folded into an anonymous "malformed" count, so
  runs that never reported were invisible. Such sections are now listed by
  `file:line` as "never filled in". A fence with no recognised key is listed
  separately as malformed.
- **Suffixed headings were dropped silently.** `## Run stats — <label>` (one
  block per run, so a later run on the same plan gets its own heading) is now
  parsed. Near-miss headings (another level or casing) get a warning on stderr.
- **An unclosed fence could swallow the rest of a file** and feed partial
  counters into the ratios. Fences now follow CommonMark: the length is
  tracked, and a block only closes on a bare closer. Only a `yaml` or bare
  fence under the heading counts as the stats block. An unclosed block is
  discarded and reported at its opening line.
- **The same directory passed twice** (for example `plans` and `plans/`)
  double-counted every run. Directories are now deduped on their canonical
  path. A path shaped like `name=value` is no longer read as an awk variable
  assignment.
- **Control-byte sanitising now covers filenames as well as values**, plus
  UTF-8 C1 and bidi controls. One sanitiser is shared by every printed line.

### Changed

- **Duplicate reporting:**
  - A duplicate is now a block with identical values, in any file. The message
    now reads `duplicate block(s) (identical values)`.
  - A (date, slug) pair that appears in more than one file with different values
    gets its own warning, since it is either a stale copy or a name collision.
  - Several blocks in one file are no longer reported as duplicates.
- **The CI smoke test:**
  - It now carries one fixture per parser failure path, each asserting its own
    message.
  - The canonical-format check fails if the example produces any warning or
    diagnostic line, whatever its wording.
  - It records which awk the runner used.

## [1.3.0] - 2026-09-30

Minor: two new scripts (the settings drift check) that both installers now
call, and installer fixes that narrow what they overwrite; nothing removed or
renamed. ([#13])

### Added

- **Settings drift check.** A hand-merged `~/.claude/settings.json` is never
  overwritten, so a setting the repo adds later (`workflowSizeGuideline`) sat
  un-merged for two months with nothing saying so.
  [`settings-drift.sh`](./scripts/settings-drift.sh) (needs `jq`) and
  `scripts/settings-drift.ps1` (no dependencies) list every repo setting
  missing from, or different in, the live file; both installers run it from the
  "real settings.json exists" and "symlink to elsewhere" branches and print the
  command to re-run after a `git pull`. Comparison is case- and type-exact, arrays are checked per
  element, a value from the live file is never printed, and it is one-direction
  only (a setting the repo removes is not reported). Both scripts run the same
  fixtures in `scripts/settings-drift-fixtures/` in CI.
- **CI `settings-drift` jobs**, the first CI that runs the installers: the
  fixtures under Windows PowerShell 5.1 and PowerShell 7 as well as `sh`, plus
  `install.sh --dry-run` and `install.ps1 -DryRun` against a scratch home to
  check the report appears, the run finishes, and nothing is written, plus the
  `settings.json` symlink cases (own
  absolute and relative, foreign, dangling, and uninstall restoring a
  dangling backup).

### Changed

- The run-stats `gear` key in `scripts/run-stats.example.md` now reads `full`
  only, matching the README: only full-gear runs write the block.

### Fixed

- `--dry-run` / `-DryRun` created `~/.claude/skills` and `~/.claude/agents`
  before checking the flag; a dry run now writes nothing.
- A `settings.json` symlink pointing outside the repo (e.g. into a dotfiles
  repo) was silently re-pointed at this repo with no backup. It is now left
  alone and gets the drift report, like a real file. "Points at this repo" is
  decided by file identity (`-ef` / resolved path), so a relative link to the
  repo's own `settings.json` is still recognised; uninstall's ownership prefix
  now ends in a path separator, so a sibling clone such as
  `claude-workflow-fork` is not claimed.
- A **dangling** `settings.json` symlink (for instance from a moved clone) was
  never repaired. It is now backed up as `settings.json.backup.<timestamp>`
  (the link itself, so a target that is only unmounted stays restorable) and
  re-linked to this repo.
- `install.ps1` left the drift script's exit code in `$LASTEXITCODE`, which
  could surface as the installer's own exit code; it is reset. The re-run hint
  now uses `sh` / the current PowerShell host with
  `-ExecutionPolicy Bypass`, and quotes its paths.
- `install.ps1` treated a **hard-linked** real file as a stale link — Windows
  PowerShell reports any file with more than one name as `LinkType HardLink` —
  so a hard-linked `CLAUDE.md` or agent file was deleted without a backup. Only
  symbolic links and junctions count as links now; a hard-linked file is backed
  up like any real file, and a hard-linked `settings.json` is never displaced.

## [1.2.0] - 2026-09-29

Minor: one new step in `plan-gates` Phase 2 — the installed surface —
nothing removed or renamed.

### Added

- **Change summary** step in [`plan-gates`](./skills/plan-gates/SKILL.md)
  Phase 2 (new step 11): after the last plan-item commit, a short
  plain-language `## Summary` in the plan file (what changed and why per
  item, how to check it, scope cut, risks and follow-ups), reused as the PR
  description. Rejected critic findings stay local; the outward text carries
  at most a count. Where the plan file is tracked it is committed together
  with the run stats, now as `chore(plan): record summary and run stats`.
  The global `CLAUDE.md` cadence rule's "outcome first when you finish" now
  says what that outcome contains, so every gear ends the same way. The
  README diagram follows. ([#9], [#11])

### Fixed

- `.claude/CLAUDE.md` pointed at "`plan-gates` step 9" for run stats, which
  had since moved; it now names the step rather than a number.

## [1.1.0] - 2026-09-29

Minor: one new gate in `plan-gates` — the installed surface — plus one new
release script (scripts aren't installed); nothing removed or renamed. The rest is fixes and a re-check of every version-stamped
harness assumption against Claude Code 2.1.284.

### Added

- **Gate 5 · Simplify, then re-verify** in
  [`plan-gates`](./skills/plan-gates/SKILL.md) Phase 2. The bar: a competent
  junior can say what the change does without the plan file open. Drives the
  built-in `/simplify`, escalates anything past a light cleanup to a mid-tier
  `implementer`, and may neither change behaviour nor weaken a test. Gates 3
  and 4 always re-run on the simplified code. The README diagram and the
  `gates_failed_first_pass` description in
  [`run-stats.example.md`](./scripts/run-stats.example.md) follow (1–4 → 1–5);
  no run-stats key was added or renamed. ([#8])
- A tracked repo-development guide at `.claude/CLAUDE.md`, so guidance about
  *developing* this repo stays out of the shipped global `CLAUDE.md`. ([#8])
- [`scripts/version-check.sh`](./scripts/version-check.sh) and a `version-guard`
  CI job: the git tag and the `version` field in
  [`.claude-plugin/plugin.json`](./.claude-plugin/plugin.json) have to agree, and
  now something checks it rather than it being a convention. CI gained a tag
  trigger so the check fires on the tag itself; the job's fixtures run on every
  push regardless, so the script can't sit unexercised between releases.
  Detective rather than preventive by design — see
  [Releases](./README.md#releases) for the ordering that makes that safe, and
  for the one carrier (this file) that is deliberately still unguarded.
  ([#6])

### Changed

- **Model lineup moved to Fable 5.1 / Opus 5.5 / Sonnet 5.5.** Only the tier
  table's "Currently" column and the README model section change: agents pin
  family aliases, so no `model:` line moved. The copied account-type table for
  the `default` model setting was removed rather than updated, since it went
  stale with this lineup; the README now points at the model-config docs
  instead.
- **README harness assumptions re-checked against 2.1.284.** The nesting
  default is no longer contested (docs and CHANGELOG agree on depth 3), but it
  is now served remotely, so setting `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH`
  explicitly is stronger advice than before. Ultracode is recorded as its own
  `/effort` toggle, with why `plan-gates` stays on plain `Agent` fan-out. A
  new paragraph covers `AGENTS.md` and the project-instructions setting, whose
  `managed-only` mode silently stops the global `CLAUDE.md` loading.
- The effort claim is scoped to the Agent tool (skills *do* carry an effort
  field; `plan-gates` declines to pin it, since it overrides rather than
  floors). ([#8])

### Fixed

- **Gate 4 pointed at a built-in `/verify` that 2.1.284 doesn't ship.** It
  now names a project `verify` skill first and the built-in `/run` otherwise.
  [`ref-check.sh`](./scripts/ref-check.sh) exempts `run` as a built-in;
  mutation-verified.
- **Gate 2 names `/code-review`'s effort level** instead of calling it bare,
  which reused whatever level was typed last and decided whether the review
  ran in the orchestrator's context. ([#8])
- **[`test-runner`](./agents/test-runner.md) was told to follow a project
  `test` skill it has no `Skill` tool to load.** The body is now stated as
  authoritative. ([#8])
- **`version-check.sh` counted matching lines, not occurrences**, so a
  single-line manifest with a nested `"version"` passed a *wrong* tag clean
  and rejected the right one. The same change moved CI's tag trigger from
  `v*` to `*`, so a non-`v` tag now fails loudly instead of running no CI.
  ([#7])

## [1.0.0] - 2026-07-25

First tagged release. Everything below already existed on `main`; this entry
describes the surface as a whole rather than a delta, because there was no
earlier release to upgrade from.

### Added

- **`CLAUDE.md`** — the always-on rules loaded every session, deliberately kept
  small because long memory files reduce adherence: the canonical **model-tier
  table** (frontier / mid / fast, with effort as a second axis), the **three
  gears** that scale rigor to blast radius (skip / light / full), the hard rules
  every gear obeys, the automatic model-routing convention, and a silent import
  of `~/.claude/CLAUDE.local.md` for private overrides.
- **Skills** (`skills/`) — [`plan-gates`](./skills/plan-gates/SKILL.md), the
  full plan → gate → commit procedure with an adversarial planning panel, an
  approval stop, and four gates per implemented item;
  [`test`](./skills/test/SKILL.md), the dedicated testing pass;
  [`example-skill`](./skills/example-skill/SKILL.md), a documented template for
  writing your own.
- **Subagents** (`agents/`) — the adversarial
  [`security-critic`](./agents/security-critic.md) and
  [`architecture-critic`](./agents/architecture-critic.md), which review both
  the plan and the diff and emit findings rather than reasoning transcripts; an
  [`implementer`](./agents/implementer.md) with no web or research tools, so it
  builds strictly from the approved plan; a
  [`test-runner`](./agents/test-runner.md) specialist; and an
  [`Explore`](./agents/explore.md) override pinned to the fast tier, which keeps
  discovery cheap on a frontier session.
- **`settings.json`** — permission hygiene: the Read tool is denied on secret
  paths, the common force-push forms are denied, every push asks, and routine
  git commands are allow-listed. Plus the advisory `workflowSizeGuideline`.
- **Installers** — [`install.sh`](./install.sh) and
  [`install.ps1`](./install.ps1) symlink the tracked config into `~/.claude`.
  Both are idempotent, back up anything they would overwrite, and support a
  dry-run.
- **Plugin manifest** ([`.claude-plugin/plugin.json`](./.claude-plugin/plugin.json))
  — the same skills and agents installable as a namespaced plugin, as a
  lower-commitment alternative to the symlink path.
- **Scripts** (`scripts/`) — [`leak-check.sh`](./scripts/leak-check.sh), which
  greps the tracked tree against a blocklist that lives outside the repo;
  [`run-stats.sh`](./scripts/run-stats.sh), which aggregates per-run critic
  yield out of local plan files so the workflow can be measured rather than
  assumed; and [`ref-check.sh`](./scripts/ref-check.sh), which fails the build
  when the docs and the agent/skill tree stop naming each other correctly.
- **CI** — `shellcheck`, PSScriptAnalyzer, and a guard per script. Each checker
  carries deliberately broken fixtures and asserts the *message* produced rather
  than the exit status alone, because a checker that quietly matches nothing
  exits 0 forever and reads as green.

Landed as pull requests [#1], [#2], [#3], and [#4].

[Unreleased]: https://github.com/JulesNsenda/claude-workflow/compare/v2.4.0...HEAD
[2.4.0]: https://github.com/JulesNsenda/claude-workflow/compare/v2.3.0...v2.4.0
[2.3.0]: https://github.com/JulesNsenda/claude-workflow/compare/v2.2.1...v2.3.0
[2.2.1]: https://github.com/JulesNsenda/claude-workflow/compare/v2.2.0...v2.2.1
[2.2.0]: https://github.com/JulesNsenda/claude-workflow/compare/v2.1.0...v2.2.0
[2.1.0]: https://github.com/JulesNsenda/claude-workflow/compare/v2.0.1...v2.1.0
[2.0.1]: https://github.com/JulesNsenda/claude-workflow/compare/v2.0.0...v2.0.1
[2.0.0]: https://github.com/JulesNsenda/claude-workflow/compare/v1.6.0...v2.0.0
[1.6.0]: https://github.com/JulesNsenda/claude-workflow/compare/v1.5.0...v1.6.0
[1.5.0]: https://github.com/JulesNsenda/claude-workflow/compare/v1.4.0...v1.5.0
[1.4.0]: https://github.com/JulesNsenda/claude-workflow/compare/v1.3.1...v1.4.0
[1.3.1]: https://github.com/JulesNsenda/claude-workflow/compare/v1.3.0...v1.3.1
[1.3.0]: https://github.com/JulesNsenda/claude-workflow/compare/v1.2.0...v1.3.0
[1.2.0]: https://github.com/JulesNsenda/claude-workflow/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/JulesNsenda/claude-workflow/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/JulesNsenda/claude-workflow/releases/tag/v1.0.0
[#1]: https://github.com/JulesNsenda/claude-workflow/pull/1
[#2]: https://github.com/JulesNsenda/claude-workflow/pull/2
[#3]: https://github.com/JulesNsenda/claude-workflow/pull/3
[#4]: https://github.com/JulesNsenda/claude-workflow/pull/4
[#6]: https://github.com/JulesNsenda/claude-workflow/pull/6
[#7]: https://github.com/JulesNsenda/claude-workflow/pull/7
[#8]: https://github.com/JulesNsenda/claude-workflow/pull/8
[#9]: https://github.com/JulesNsenda/claude-workflow/issues/9
[#11]: https://github.com/JulesNsenda/claude-workflow/pull/11
[#13]: https://github.com/JulesNsenda/claude-workflow/pull/13
[#15]: https://github.com/JulesNsenda/claude-workflow/pull/15
[#17]: https://github.com/JulesNsenda/claude-workflow/pull/17
[#19]: https://github.com/JulesNsenda/claude-workflow/pull/19
[#21]: https://github.com/JulesNsenda/claude-workflow/pull/21
