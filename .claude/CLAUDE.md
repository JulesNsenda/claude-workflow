# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is — and the one rule that matters most

`claude-workflow` is a **configuration repo, not an application**: the tracked
files *are* the deliverable. `install.sh` / `install.ps1` symlink them into
`~/.claude`, so on an installed machine an edit here changes the live Claude Code
config immediately — there is no build step between the two.

**The repo-root `CLAUDE.md` is the shipped product**, symlinked to
`~/.claude/CLAUDE.md` and therefore loaded as global memory in *every* project on
the machine. It is deliberately short (its own opening paragraph says why: long
memory files reduce adherence). Guidance about *developing this repo* does not
belong there — it belongs in this file. Treat the same way: `settings.json`,
`agents/*.md`, `skills/*/SKILL.md`.

## Commands

There is **no test framework and no build**. CI is two workflows.
`.github/workflows/ci.yml` is fourteen jobs, mostly inline script blocks (the
Windows drift job is a two-leg matrix, Windows PowerShell 5.1 and PowerShell 7,
and its steps are PowerShell).
`.github/workflows/smoke.yml` is two: it calls `ci.yml` weekly, on dispatch and
on PRs that touch a workflow, and gives the verdict, red unless that call
succeeded and the leak job scanned (a PR may report a skip). A scheduled or
dispatched run also keeps a failure issue per ref: opened or commented on when
red, closed when green. Read the comment above `workflow_call:` in `ci.yml` before adding a job `if:`, a secret, a
permission or a `concurrency:` group there.
The leak guard's, the plan gate's, the review verdict's, the `bug-hunter`
recipe's and the smoke verdict's fixtures are their own `scripts/tests/*.sh` suites, where shellcheck can see them. Of the
fixture blocks that were in `ci.yml`, a checker whose fixtures live in
`scripts/tests/<suite>.d/` has moved (`ls -d scripts/tests/*.d` lists them) and
the rest are still inline.
New fixture suites should go in `scripts/tests/` too.
Everything below runs from the repo root.

```bash
# Lint — what CI checks. A glob, so a new script, suite or step file needs no list edit.
# -x follows `# shellcheck source=` directives (none today); each scripts/tests/<suite>.d/.shellcheckrc
# holds the disables its moved steps need, each with its reason. The rule for them (and the review
# convention, not a CI check, that a step added later lints clean without them) is in the header of
# scripts/tests/steps.sh
# CI's runner shellcheck is the authoritative one: a distro shellcheck (e.g. 0.9.0) can report more or
# fewer findings. `pip install 'shellcheck-py==0.11.0.1'` matches the runner image, which
# measured 0.11.0 on 2026-12-22 (the image moves; its canary's ok line names the version).
env -u SHELLCHECK_OPTS shellcheck -x install.sh scripts/*.sh scripts/tests/*.sh scripts/tests/*.d/*.sh skills/*/*.sh
bash scripts/tests/shellcheck-canary.sh    # shellcheck can still fail (CI runs it before the lint); SHELLCHECK=<file> points it at a stub

# Fixture suites (each case asserts its own message; LEAK_CHECK= / BH_RECIPE= / SMOKE_YML= / CI_YML= point one at a mutant)
bash scripts/tests/leak-check.sh
bash scripts/tests/plan-gate.sh             # skills/plan-gates/plan-gate.sh and the hook fragment as shipped (needs jq); PLAN_GATE= / PLAN_GATE_HOOK= / SKILL_MD= / INSTALL_MD= / REVIEW_VERDICT= / REVIEW_CAPTURE_HOOK= point it at a mutant
bash scripts/tests/review-verdict.sh        # skills/plan-gates/review-verdict.sh and the capture hook fragment as shipped (needs jq and git); REVIEW_VERDICT= / REVIEW_CAPTURE_HOOK= / INSTALL_MD= point it at a mutant
bash scripts/tests/bug-hunter-recipe.sh     # tests the ```bash block in agents/bug-hunter.md as shipped
bash scripts/tests/smoke-verdict.sh         # tests smoke.yml's verdict and issue steps and ci.yml's leak scan step as shipped (needs jq and sha256sum)
bash scripts/tests/ref-check.sh             # the ref-check fixtures, one file per CI step it replaced (scripts/tests/ref-check.d/NN-<name>.sh); append a step name to run just that one, or --list to name them
bash scripts/tests/version-check.sh         # the version-check fixtures, one file per CI step it replaced (scripts/tests/version-check.d/NN-<name>.sh); append a step name to run just that one, or --list to name them
bash scripts/tests/run-stats.sh             # the run-stats fixtures, one file per CI step it replaced (scripts/tests/run-stats.d/NN-<name>.sh); append a step name to run just that one, or --list to name them
bash scripts/tests/steps-selftest.sh        # the steps.sh runner itself (its own CI job, step-runner); STEPS_RUNNER= points it at a mutant
# A fixture block that is still inline in ci.yml is reproduced by saving its `run:` block (see below).

# Docs <-> agents/skills cross-references (CI invokes it as `sh`, not bash — POSIX is a real constraint)
sh scripts/ref-check.sh

# Release tag vs plugin manifest; the tag argument is bare (v1.0.0), never refs/tags/v1.0.0
sh scripts/version-check.sh v1.0.0

# Plugin manifest vs a PINNED Claude Code's `claude plugin validate` (needs jq). CI fetches the exact
# tarball it pins (the plugin-validate job in ci.yml: `npm pack @anthropic-ai/claude-code-linux-x64@<pin>`,
# check its sha512 against the integrity recorded there, untar, run package/claude directly — no npm
# install, so no lifecycle scripts). Locally, either do the same, or point the script at an installed
# claude. The version argument is mandatory (the pin lives only in ci.yml, as an env var next to its
# integrity); only the PINNED version's verdict is authoritative — another version may legitimately warn more.
# Read the pin from ci.yml, so a local claude of any other version fails at check 1 instead of passing:
# CI validates a fresh checkout (the plugin-validate job's last step); `git archive HEAD` is the local
# equivalent: COMMITTED files only (uncommitted edits and untracked files are not seen). `.` would also see
# docs/, local .claude/ files and uncommitted agents/skills, and an extra content warning fails check 5 where
# CI passes. For a working-tree check, pipe `git ls-files -co --exclude-standard -z` through
# `tar --null -T - -c` instead (it fails on tracked files you deleted without `git rm`). No trap: Ctrl-C
# mid-run leaves the extracted copy in $TMPDIR.
pin=$(sed -n "s/^ *CLAUDE_PIN_VERSION: *['\"]\{0,1\}\([0-9.]*\).*/\1/p" .github/workflows/ci.yml)
if [ -z "$pin" ]; then echo "no pin extracted from ci.yml — run from the repo root" >&2; false
else t=$(mktemp -d) && git archive HEAD | tar -x -C "$t" && sh scripts/plugin-validate.sh "$(command -v claude)" "$t" "$pin"; rc=$?; rm -rf "$t"; [ "$rc" -eq 0 ]; fi
# Non-authoritative variant (trusts whatever claude you have; a green here proves nothing about the pin):
# the same recipe with "$(claude --version | cut -d' ' -f1)" in place of "$pin"

# Plan-file stats parser against the tracked example CI uses as its fixture (the keys must match the parser)
bash scripts/tests/run-stats.sh canonical-format

# Settings drift: which repo settings.json entries a hand-merged ~/.claude/settings.json lacks.
# Exit 0 clean, 1 drift, 2 not checked. The installers run it themselves; run it after a git pull.
# Always invoke it as sh (it is POSIX; the installers and CI do too).
sh scripts/settings-drift.sh settings.json ~/.claude/settings.json                    # needs jq
# PowerShell, no jq:  powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\settings-drift.ps1 -Repo .\settings.json -Live $env:USERPROFILE\.claude\settings.json
# CLAUDE_WORKFLOW_JQ=/path/to/jq points it at a specific jq (CI sets /nonexistent to prove the jq-absent line)

# One fixture by hand. scripts/settings-drift-fixtures/README.md is the Contract (messages, exit codes,
# walk rules, fixture layout). The full loop (every fixture; output must equal expected.txt or
# expected.jq.txt, modulo line endings, the exit code the expected output implies, and never a
# SENTINEL) is the settings-drift job in ci.yml; scripts/settings-drift.ps1 takes -Repo/-Live and uses
# expected.ps.txt where present.
d=scripts/settings-drift-fixtures/missing-array-rule
sh scripts/settings-drift.sh "$d/repo.json" "$d/live.json" | diff - "$d/expected.txt"

# Leak guard (blocklist lives outside the repo: $LEAK_BLOCKLIST_FILE, else ~/.claude/leak-blocklist.txt)
bash scripts/leak-check.sh

# Installer, always preview first
./install.sh --dry-run          # macOS/Linux
```

```powershell
.\install.ps1 -DryRun           # Windows
# PSScriptAnalyzer (needs pwsh 7 and the module): the canary, then what CI's PSScriptAnalyzer job lints (a new .ps1 joins the list)
pwsh -NoProfile -File scripts/tests/psscriptanalyzer-canary.ps1   # the lint can still fail; PSSA_LINT=<copy.ps1> points it at a mutant
pwsh -NoProfile -File scripts/psscriptanalyzer-lint.ps1 ./install.ps1 ./scripts/settings-drift.ps1 ./scripts/psscriptanalyzer-lint.ps1 ./scripts/tests/psscriptanalyzer-canary.ps1
```

**Running "a single test."** A moved suite runs one step with
`bash scripts/tests/<suite>.sh <name>` (`--list` names them); how a step runs is in
the header of `scripts/tests/steps.sh`. Only the steps still inline are fixture
blocks inside `ci.yml`. To reproduce one, save its `run:` block, dedented, to a
file and run it from the repo root as CI did, with a `RUNNER_TEMP` of its own (without it
every `$RUNNER_TEMP/...` path, and its `rm -rf`, lands on `/...`, and a block pasted
into your shell has no errexit and an `exit 1` closes the shell):
`RUNNER_TEMP=$(mktemp -d) bash -e <file>`, after exporting the variables from the job's
`env:` block if it has one. To run `ref-check.sh`
by hand on a tree you built yourself (those trees are not git repos) it needs
`REF_CHECK_ALLOW_UNTRACKED=1`:

```bash
REF_CHECK_ALLOW_UNTRACKED=1 sh scripts/ref-check.sh /tmp/ref-fixture
```

**A suite is shell your tree will run.** A PR can change `scripts/tests/*.sh`,
the step files in `scripts/tests/*.d/` and `steps.sh`, so read an untrusted
PR's suites before running them locally: every CI job that runs a `scripts/tests/`
suite checks out with `persist-credentials: false`, while a local run has your
whole environment. The smoke verdict suite runs shell taken from
`.github/workflows/smoke.yml` and `.github/workflows/ci.yml`, so read those
files too: its `gh` is a stub found first on `PATH`, not a sandbox, and a block
can still reach your real `gh` and its credentials. The plan gate suite runs
the command line in `skills/plan-gates/plan-gate-hook.json`, the script beside
it, the first `bash` block under `### Opt a project in` in `guide/install.md`
(the opt-in cases run it in scratch repos), and the command line in step 3 of
`skills/plan-gates/SKILL.md` (in scratch homes), so read those too. The review
verdict suite runs `skills/plan-gates/review-verdict.sh`, the command line in
`skills/plan-gates/review-capture-hook.json`, `scripts/run-stats.sh` (which
it feeds `scripts/run-stats.example.md`), and the first `bash` block under
`### Opt a project into the verdict` in `guide/install.md`. The same holds for
`scripts/psscriptanalyzer-lint.ps1` and
`scripts/tests/psscriptanalyzer-canary.ps1`. PSScriptAnalyzer also discovers a
`PSScriptAnalyzerSettings.psd1` beside a linted file, which can exclude rules or
run `CustomRulePath` code: the lint script turns that off with `-Settings @{}`,
a bare `Invoke-ScriptAnalyzer -Path` on an untrusted tree does not.

**What a local suite run trusts.** The shell that starts it; the full boundary is in
the header of `scripts/tests/steps.sh`. For a run as clean as CI's, start it from a
clean shell:

```bash
env -i HOME="$HOME" PATH="$PATH" TMPDIR="${TMPDIR:-/tmp}" LANG="${LANG:-C.UTF-8}" bash scripts/tests/ref-check.sh
```

**Windows:** `install.sh` refuses to run under Git Bash / MSYS / Cygwin on
purpose — `ln -s` silently deep-copies there. Use `install.ps1`. File symlinks
need Developer Mode; skill *directories* fall back to a Junction and don't.

## Architecture: how the pieces refer to each other

Four layers, each with a single source of truth. Most mistakes here are
*duplication* — restating something a lower layer already owns, so the two drift.

- **`CLAUDE.md` (root)** — always-on rules: the model-tier table, the three
  gears, the hard rules. **Model names appear only in that table.** Everything
  else says "frontier / mid / fast", so the workflow survives a model lineup
  change.
- **`skills/*/SKILL.md`** — on-demand procedure. `plan-gates` holds the full
  plan → gate → commit sequence; `test` holds the testing pass; `example-skill`
  is the copy-me template. `plan-gates` deliberately does **not** restate the
  critics' output schemas — the agent files own those.
  `skills/plan-gates/` also ships `plan-gate.sh` and `review-verdict.sh`, each with its hook fragment (`plan-gate-hook.json`, `review-capture-hook.json`); they must stay in the skill directory (the fragments' paths and the installers' whole-directory link depend on it). The header of `review-verdict.sh` owns the review verdict's contract.
- **`agents/*.md`** — the subagents, each with a `tools:` allowlist, a `model:`
  pin, and its own findings schema. No agent is granted a spawn tool; that
  omission is the nesting control.
- **`scripts/`** — the CI checks plus `run-stats.sh`. `scripts/tests/` holds the
  fixture suites. A moved suite is a thin wrapper `scripts/tests/<suite>.sh` plus a
  directory `<suite>.d/` with one file per CI step it replaced (`NN-<name>.sh`: a
  `RUNNER_TEMP` guard on line 1, then the `run:` block). The wrapper executes
  `scripts/tests/steps.sh <suite>.d`; what a step is, how it runs and which steps
  may move are the contract in the header of `steps.sh`, which owns it.
  `steps-selftest.sh` has the fixtures for the runner.
  `settings-drift.sh` and
  `settings-drift.ps1` are one contract in two languages (no JSON tool is common
  to a stock Mac, Linux and Windows box); `scripts/settings-drift-fixtures/README.md` is
  the Contract and the directory holds its fixtures, and CI runs both scripts over them. **Not symlinked by the
  installer**, so anything that needs them (e.g. the `plan-gates` run-stats step) must point
  at the clone, not `~/.claude`.

Four cross-layer rules worth knowing before editing:

- `scripts/run-stats.example.md` is the **single source of truth for the
  run-stats key list**. Change it first, then `run-stats.sh`, then the
  `plan-gates` skill. CI parses that example as its fixture, so a key rename
  that misses the parser fails the build.
- The header of `skills/plan-gates/plan-gate.sh` is the **one owner of the
  approval marker**; the `plan-gates` skill writes it. The plan gate suite binds
  that prose, so rewording it can fail CI:
  - **Headings:** the step titles *Reconcile critiques*, *Write the plan file*,
    *Stop for approval*, *Fix loop*, *Commit per plan-item* and *Commit the
    record*; `## Phase 1` and `## Phase 2`; and `## Plan gate` and
    `### Opt a project in` in `guide/install.md`.
  - **Backticked spans:** `Status:` in those steps and in the opening paragraphs
    under the two Phase headings; `Approved by:` in steps 6 and 9.
  - **Fixed phrases:** step 12 opens
    `**Commit the record.** First set the plan's marker to`, and step 6 says a
    standing instruction to work unattended is not one.
  - **Structure:** step 5 holds no fenced block but the header (`# <title>`,
    `Status: draft`); the steps keep the `N. **Title` form, which is how the
    suite finds them; and the opt-in block, the first `bash` block under its
    heading, has exactly one `p=/path/to/project` line, which the opt-in cases
    replace before they run it.
- The plan gate suite also binds the `plan-gates` skill to the review verdict:
  the names bolded on the reviewer bullets of its *Adversarial panel* and
  *Gate 2* steps (to `review-verdict.sh`'s header, STAGES); step 3's command
  block, which stays one line and keeps `<plan>` (its script path must be the one
  `review-capture-hook.json` runs, and its `no plan-gates link` phrase must stay
  in the step's prose); and the words `not reviewed` and `lost stop` in step 4's
  first bullet after ``On `BLOCKED`, the first that applies:``, which the
  script's `reason:` messages must say too. The suite's header has the detail.
- Both installers **discover `agents/*.md` and `skills/*/` dynamically** — adding
  one needs no installer edit. It does need a documentation mention (below).

## Invariants CI enforces — the ones easy to break by editing prose

`scripts/ref-check.sh` reads the repo-root `CLAUDE.md`, `skills/**/SKILL.md`,
and `README.md`. **This file is not in its corpus**, so backticks here are free.
In those three, they are not:

1. **Frontmatter `name` must match** its filename (`agents/`) or its directory
   name (`skills/`), case-insensitively. A repo house rule, not a harness
   requirement — `agents/explore.md` declares `name: Explore` to shadow the
   built-in, which is why the comparison is case-insensitive.
2. **Forward check.** In root `CLAUDE.md` and `skills/**/SKILL.md`, a backticked
   token must resolve to an agent/skill name if it *contains a hyphen*, or if a
   role word (`agent(s)`, `subagent(s)`, `critic(s)`, `skill(s)`, `override`)
   follows it. Exempt: `general-purpose`, `code-review`, `security-review`,
   `verify`, `run`, `my-skill`. **Backtick script names with the `.sh` extension** — the
   token pattern has no dot, so `ref-check.sh` is not a token while a bare
   `ref-check` is a hyphenated one that would fail to resolve.
3. **Reverse check.** Every agent and skill must appear as a backticked token at
   least once *outside its own defining file*, across root `CLAUDE.md` +
   `skills/**/SKILL.md` + `README.md`. Trimming a mention out of the root
   `CLAUDE.md` can break this even though nothing was renamed.
4. **README and `guide/*.md` relative links must exist**; absolute targets are
   rejected outright, and so is any `..` component — except one leading `../`
   in a `guide/` file, back to the repo root. A `guide/` link resolves from
   `guide/`, so `./x.md` there means `guide/x.md`.

Every `ref-check.sh` check also **fails loudly on an empty result** (zero
inventory, zero tokens, zero classified tokens, zero README links, zero guide links when guide files exist) rather than
reporting a false clean pass.

`guide/*.md` (the long-form docs split out of the README) counts for check 4
and for the forward check, with the same rules plus two guide-only allowances:
a token ending in `-` is skipped, and `ref-check.sh` keeps a short guide
exemption list (plugin names, settings values). A new hyphenated non-agent
name in a guide goes on that list, with a fixture if it is a new shape. Guide
mentions never count for the reverse check, so the README must still backtick
every agent and skill itself. Write a model name as "the `opus`-pinned
critics", not "the `opus` critics", or the role-word rule reads it as an agent.

`scripts/plugin-validate.sh` (the plugin-validate job) is a separate check with
its own invariants, which file moves and new files break just as easily as
prose edits. It too refuses to read nothing as clean: no validator stdout, no
`directory.findings`, and zero content warnings are each a failure, not a pass.

5. **Exactly one content warning, and it is the root `CLAUDE.md` one.** So the
   root `CLAUDE.md` cannot be moved or renamed, and no file can be added that
   draws a second warning, without editing the script.
6. **Every agent, skill and command needs parseable frontmatter with a
   `description`.** A missing block or description is a content warning (so
   rule 5 trips); some unparseable YAML is an outright error.
7. **No unknown manifest fields** — `plugin.json` warnings must stay empty.
8. **`ICON_MISSING` is the only directory finding allowed.** Adding an icon file
   the validator cannot use turns it into `ICON_INVALID`, which fails.

**The CI house rule:** assertions grep for the *specific failure message*, never
just a non-zero exit. Asserting exit status alone was measured here to let three
of four checks be deleted with the build still green. So a new check ships with
one deliberately broken fixture per failure mode, each asserting its own message
— and the fixture is verified by mutation (delete the guard; the real script must
fail where the mutant reports clean). The fixtures for a new checker script go in
`scripts/tests/`, each case asserting its own message, never inline in `ci.yml`;
`steps.sh` is optional for them (a PowerShell fixture cannot use it: it is a bash
runner). Extending the fixtures of a step that is still inline stays inline until
that step moves. Each moved suite's wrapper header dates its byte-identity proof.
A new case for a moved checker goes in as a new step file `NN-<name>.sh`, with the
guard line 1 that `steps.sh` requires.

## Line endings

`.gitattributes` pins `*.sh` to LF (a CRLF shebang breaks on Linux) and `*.ps1`
to CRLF. Markdown follows `text=auto`, so it checks out **CRLF on Windows and LF
on CI**. Consequence worth internalising: a locally clean `ref-check.sh` run is
**not** proof of a clean CI run — gawk under Git Bash strips a trailing CR from
`$0` on its own, mawk on Linux does not. A CR only bites between a backtick span
and the role word that follows it, which is exactly where
`scripts/tests/ref-check.d/03-stray-cr-cannot-disarm-classifier.sh` puts it.

## Releases

Two things carry the version a consumer reads: the **git tag** and the
`version` field in `.claude-plugin/plugin.json`. `version-check.sh` asserts they
agree and CI runs it on tag pushes (the workflow triggers on `*`, not `v*`, so a
non-`v` tag fails loudly instead of running no CI at all).

Order — the check is detective, not preventive: **push the tag → wait for CI
green → `gh release create`.** A tag nothing has consumed is cheap to delete and
re-cut.

`CHANGELOG.md` is a third carrier and is **not** guarded — a tag with no matching
changelog heading still passes. That leg is a human check. For this repo semver
reads against the *installed surface*: **major** moves where the installer writes,
removes/renames an agent, skill, or hard rule, or renames the plugin namespace; **minor** adds an agent, skill,
script, or rule; **patch** is fixes and wording.

The drift check only sees one direction (repo to live), so a `settings.json`
removal is invisible to it. The convention that covers it: list the removal in
the CHANGELOG under **Removed** and word it "delete from a hand-merged
settings.json".

## Conventions when editing

- **Comments and prose explain *why*, and record what was measured or declined.**
  The density in `ci.yml` and the scripts is deliberate — match it rather than
  trimming it. A rejected alternative is documented as rejected, not deleted.
- `/docs/` and `/.claude/` are gitignored: plan files record which findings were
  consciously rejected and stay local.
- `~/.claude/CLAUDE.local.md` holds anything machine- or client-specific. It never
  lives in this repo.
