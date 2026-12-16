# Gate audit: does each gate fail when it did no work?

A check that runs, finds nothing and reports a pass looks exactly like a clean
result. The leak guard did this until
[issue #41](https://github.com/JulesNsenda/claude-workflow/issues/41): a run from
the wrong folder searched another repo, found nothing, and said "clean". This
page is the audit [issue #42](https://github.com/JulesNsenda/claude-workflow/issues/42)
asks for *before* any code: every gate in the workflow, what "did no work"
looks like for it, and whether anything notices.

Audited on 2026-12-16 against `main` at `ff8b71b`. Each row names the text it
was read from, so a row can be re-checked when that text changes. Claims marked
*ran* were checked by running the command, not only by reading it.

**Grades.**

- **Enforced:** a script exits non-zero on zero work, and a deliberately broken
  fixture asserts the message.
- **Enforced, untested:** the same, but no fixture proves it.
- **Instructed:** a skill, agent file or hard rule tells the model to treat zero
  work as a failure. Nothing checks that the model obeyed. That includes
  commands that print a failure word but exit 0, which only work if the model
  reads the output.
- **Partial:** some zero-work shapes are caught (at the grade named in the
  row), others are not; the row says which.
- **No:** nothing catches it, not even an instruction.
- **Not applicable:** the gate legitimately has nothing to do in that case, and
  the row says why.

## The model-run gates (`plan-gates` and the light gear)

These run inside a Claude session, so the best any of them can be today is
**Instructed**. Closing that is
[#36](https://github.com/JulesNsenda/claude-workflow/issues/36) (a verdict computed
from saved results); this table says where it matters most.

| Gate | Zero work looks like | Grade | Where it is (or isn't) handled |
|---|---|---|---|
| Plan approval stop | Code written with no plan file, or a plan never approved | **Instructed** | A hard rule in the root `CLAUDE.md` and Phase 1 step 6 of `plan-gates`. Nothing checks it; [#35](https://github.com/JulesNsenda/claude-workflow/issues/35) proposes a hook that would. |
| Phase 1 step 3 · plan-stage panel | A critic report that is empty, cut off or missing | **Partial** (Instructed) | Same two predefined critics as Gate 2, so the same gaps (next rows), at plan time. |
| Gate 1 · Conformance | Plan file missing or unreadable, or an empty diff walked against it | **No** | Phase 2 step 3: the main session "walks the diff against the plan file item by item". No rule covers either side being empty, so "every item matches" can be said of zero items. |
| `security-critic`, `architecture-critic` (both stages) | A report that is empty or cut off; an `n/a` given without reading the diff; an empty diff | **Partial** (Instructed) | Their agent files require a `model:` line, then findings or exactly `n/a — <reason>`, so a silent pass needs a written reason. Not covered: an empty or truncated report is not named as a failed review, and these two have no empty-brief guard, unlike `bug-hunter`. |
| Task-fit and project-aware critics (both stages) | Any of the above | **No** | `general-purpose` agents with a schema written per run (Phase 1 step 3). The schema must carry `model`, `severity` and `confidence`, but no `n/a`, empty-report or empty-brief rule applies to them. |
| Gate 2 · `bug-hunter` | An empty brief; nothing executed | **Partial** (Instructed) | Phase 2 step 4: "If both the diff and the list are empty, stop … an empty brief must not come back as a clean `n/a`." Each finding needs `evidence` (`reproduced` plus the command, or `not runnable here` plus why). Not covered: an `n/a — <reason>` carries no evidence, so it cannot show that anything ran; neither can a report where every finding is `not runnable here`. |
| Gate 2 · `/code-review`, `/security-review` (built-in) | An empty diff, or a review that did not run | **No** | Findings with no severity count as `high` (Phase 1 step 4), but nothing says what an empty result from these means. Their behaviour on an empty diff was not checked for this audit. |
| Gate 2 · triage | A critic's report missing from the set | **Partial** (Instructed) | Each `model:` line is cross-checked against the agent's pin, and a fallback model means a re-run (Phase 2 step 4). A report that never arrived is not named as a failure. |
| Gate 3 · Test pass | The runner exits 0 having run zero tests; an empty change surface reported as covered | **Partial** (Instructed) | Not finding the runner is covered: the `test` skill says "ask — don't silently skip testing", `test-runner` says "say so — don't silently skip". Zero tests run is not: the `test` skill asks for "suite result (counts, duration)", but `test-runner` asks only for a "suite result", and neither says a count of zero is a failure. Runners differ: `go test` exits 0 on "no test files"; pytest exits 5 on no tests collected. |
| Gate 3 · Regression test | A regression test that passes on the old code too | **Instructed** | The `test` skill, step 4: a regression test "must fail on the old code and pass on the new". No evidence of the failing run is required; [#37](https://github.com/JulesNsenda/claude-workflow/issues/37) asks for it. |
| Gate 4 · Runtime verification | "Verified" without observing anything | **Instructed** | Phase 2 step 6: "observe actual behavior"; the root `CLAUDE.md`: the flow is "observed" working at runtime. No evidence is required. |
| Gates 3+4 overlap fingerprint | An empty file list hashed as "unchanged" | **Instructed** | The command in Phase 2 step 6 prints `fingerprint failed` on an error or an empty file list, but exits 0 (*ran*: in an empty repo and outside one), and no fixture asserts it. The rule that the sentinel counts as a failed overlap is an instruction. |
| Gate 5 · Simplify | Nothing to simplify | **Not applicable** | A change that needs no cleanup is a legitimate result, not zero work. |
| Run-stats close (Phase 2 step 11) | Closing a run the parser never counted | **Instructed** | The close is done only when the output says `Ratios over 1 complete run(s).`, nothing follows the `dropped without individual reasons` line, and stderr is empty. That is a condition the model reads, not an exit status, and Phase 1 step 5 skips the close check outright when the clone link doesn't resolve. `run-stats.sh` itself exits 0 on an empty directory or a file with no block (*ran*); it is a report, not a gate. |
| Light gear | One critic's report empty or missing; tests or runtime unverified | **Partial** (Instructed) | The root `CLAUDE.md` light clause: one reviewer, then verify, test and a quick runtime check. It has no plan file, no `bug-hunter` (so not even its empty-brief guard) and no parser close, and with one reviewer there is no second report to show the first is missing. |

## The scripts, installers and CI checks

The scripts already fail closed, apart from deliberate, announced skips, which
are listed here so the choice is visible and can be revisited.

| Check | Zero work looks like | Grade | Where |
|---|---|---|---|
| `leak-check.sh` | Empty blocklist; `git grep` error; wrong repo; no tracked files; a match naming no file | **Enforced** | Exit 2 for each, with its own fixture in `scripts/tests/leak-check.sh` (#41). Every run prints its counts: "clean (N files, M patterns)". |
| `leak-check.sh` · no blocklist | The blocklist file is absent, including a mistyped `LEAK_BLOCKLIST_FILE` | **No** (by design) | Exit 0 with "no blocklist at … — skipping", and the no-blocklist fixture asserts that as a pass. Open question for #42: exit 2 when `LEAK_BLOCKLIST_FILE` is set explicitly but names no file. |
| CI leak job · secret unset | `LEAK_BLOCKLIST` not set (forks, PRs without secrets) | **No** (by design) | The real-scan step exits 0 with a `::notice::` (`ci.yml`, the leak guard job). Fail-open for outsiders is documented there; the fixture step before it still runs. |
| `ref-check.sh` | No agents or skills found; no tokens extracted; no tokens classified; no README or guide links | **Enforced** | Six zero floors at the end of the script ("refusing to report a false clean pass"), fixtures in `scripts/tests/ref-check.d/`. It reads tracked files only, so a new untracked page is not checked by a local run until it is committed. |
| `version-check.sh` | No `version` key, or several | **Enforced** | "Zero keys and several keys are both refusals" (script header), fixtures in `scripts/tests/version-check.d/`. |
| CI version guard · not a tag | A push that is not a tag | **Not applicable** | The real check logs "not a tag push … not applicable" and exits 0 (`ci.yml`, version guard job); the fixtures in the same job still run. |
| `plugin-validate.sh` | No validator output; no `directory.findings`; zero content warnings | **Partial** (Enforced) | Numbered checks 2, 5 and 6 in the script header, with CI fixtures that assert `empty stdout`, the missing-findings case and `zero content warnings`. Not covered: an empty `directory.findings` list passes check 6 vacuously, and `directory.incomplete` is deliberately not asserted (script header). |
| `settings-drift.sh` / `settings-drift.ps1` | Nothing to compare; empty or multi-document live file; jq absent; comparison failed | **Enforced** | Exit 2 "not checked" for each; the CI loops also refuse zero fixtures ("refusing to report a false clean pass"). |
| Installers (`install.sh`, `install.ps1`) | Drift not checked; no agents or skills found; a link source missing | **No** (by design; shown, not failed) | The drift step prints its "not checked" line but swallows exit 2 by design, and the run still ends "Done.". Zero agents or skills prints "(none in repo yet)" and a missing source prints "skip (source missing)"; neither changes the exit code. |
| UTF-8 check (inline in `ci.yml`) | No Markdown or shell files listed | **Enforced** | `bad_utf8` fails on `n == 0`, called once per file type so one empty list cannot hide behind the other. |
| `steps.sh` and the moved suites | No step files; no step ran | **Enforced** | Exit 1 on "no steps found" and when none ran; `steps-selftest.sh` asserts it. |
| Fixture suites (`leak-check.sh`, `bug-hunter-recipe.sh`, `steps-selftest.sh` in `scripts/tests/`) | Zero cases passed | **Enforced** | Each ends `[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]`. |
| shellcheck job | A glob that matches nothing | **Enforced, untested** | An unmatched glob reaches shellcheck as a literal path, which exits 2 (*ran*, shellcheck 0.9.0). |
| PSScriptAnalyzer job | A file in its fixed list goes missing; a new `.ps1` not on the list | **Partial** (Enforced, untested) | A missing path should fail the job: Actions runs `pwsh` steps with `$ErrorActionPreference = 'stop'` (not tested here). A new `.ps1` file is never linted, because the list is two fixed paths. |

## What this means for #42

The gaps sit almost entirely in the model-run gates, plus the leak guard's
deliberate skips and the installers' report-only lines. #42's acceptance
criteria, read against the table:

- **"Test gate fails when 0 tests ran"**: first require `test-runner` to report
  how many tests ran (today only the `test` skill asks for counts), then add
  the rule to both: zero tests run is a failure, and an empty change surface
  needs a reason. Enforcing it needs #36.
- **"Review gate fails when critic output is empty or timed out"**: a rule in
  `plan-gates` (a missing, empty or `model:`-less report is a failed review and
  is re-run), applied at both stages and to task-fit critics too, plus the
  empty-brief guard `bug-hunter` already has, extended to the predefined
  critics.
- **"Plan-conformance fails when plan file is missing/unparseable"**: a rule in
  Gate 1. #35's hook would enforce that a plan exists; enforcing the
  conformance walk itself is #36's job.
- **"bug-hunter fails when it did not execute"**: a bounded field on an `n/a`,
  such as `executed: <N> reproductions`, not a list of commands: the agent file
  and the hard rules forbid transcripts. That is a schema change to
  `bug-hunter`, and it should cover a report where every finding is
  `not runnable here`.
- **"Each gate emits a count of work actually done"** (#42's proposed change):
  today only `leak-check.sh` prints its counts on every run, and the test skill
  asks for test counts. The other scripts refuse zero but don't print what
  they covered.
- **Fixtures per zero-work case**: done for the scripts, except the skips
  listed above. Commands embedded in skills, such as the overlap fingerprint,
  can be fixture-tested now the way `bug-hunter-recipe.sh` tests the block in
  `bug-hunter`'s agent file. The rest of the model-run gates need the saved
  results #36 proposes or the eval cases in
  [#40](https://github.com/JulesNsenda/claude-workflow/issues/40).

So the instruction-level fixes are small and can land on their own. The
enforced versions wait on the decision about hooks and saved results (#35,
#36).
