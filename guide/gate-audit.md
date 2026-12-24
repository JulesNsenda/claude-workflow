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

Regraded on 2026-12-18 at `f778171` (on the #42 branch), after the
instruction-level fixes for #42 landed. Only the rows those fixes touched
changed; the rest still read as audited on 2026-12-16. The `leak-check.sh` rows
were regraded again on 2026-12-19, at the commit that adds this sentence (the
leak-check repo-identity work, context in
[PR #53](https://github.com/JulesNsenda/claude-workflow/pull/53)): the one row
became two.

Regraded on 2026-12-22, in the commit that added the canaries, for
[issue #48](https://github.com/JulesNsenda/claude-workflow/issues/48): only the
shellcheck and PSScriptAnalyzer rows, whose jobs gained a canary. The smoke
run's change, for the same issue, added its row, regraded the leak-secret row
from No to Partial, and listed two more canary cases in the PSScriptAnalyzer
row. A later commit for that issue, which made the smoke run keep a failure
issue, regraded the smoke run row, the failed-lookup and duplicate-issue cases
included, and reworded the leak-secret row.

Regraded on 2026-12-23, in the change for
[issue #35](https://github.com/JulesNsenda/claude-workflow/issues/35) that
documents its opt-in hook on the approval stop: only the plan approval, light
gear and fixture suites rows, and the text that cited #35.

Regraded again on 2026-12-23, in the change for
[issue #36](https://github.com/JulesNsenda/claude-workflow/issues/36) that adds
the opt-in computed review verdict: the plan-stage panel, the two predefined
critics, `bug-hunter`, triage, run-stats close and fixture suites rows, and the
text that cited #36.

**Grades.**

- **Enforced:** a script exits non-zero on zero work, and a deliberately broken
  fixture asserts the message.
- **Enforced, untested:** the same, but no fixture proves it.
- **Computed:** in a project that opted into the
  [computed review verdict](install.md#review-verdict), a script decides from
  what the harness captured: `review-verdict.sh close` exits 1 and
  `scripts/tests/review-verdict.sh` asserts why. Running `open` and `close`, and
  stopping on `BLOCKED`, is still an instruction: unlike the plan gate, no hook
  refuses anything.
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

These run inside a Claude session. Apart from the two opt-ins, the plan gate on
the approval stop and the computed review verdict on three reviewers' reports,
the best any of them can be today is **Instructed**. Closing the rest is
[#36](https://github.com/JulesNsenda/claude-workflow/issues/36) (a verdict computed
from saved results); this table says where it matters most.

| Gate | Zero work looks like | Grade | Where it is (or isn't) handled |
|---|---|---|---|
| Plan approval stop | Code written with no plan file, or a plan never approved | **Partial** (Enforced where a project opts in) | A hard rule in the root `CLAUDE.md` and Phase 1 step 6 of `plan-gates`. Where a project opts into the [plan gate](install.md#plan-gate) (#35), `plan-gate.sh` denies a file-tool edit inside the project with no plan marked approved, and denies when it cannot read its input or check the plans; `scripts/tests/plan-gate.sh` asserts each message. Not covered: a project that has not opted in (instruction only); and the marker is model-written, so this is not proof of an approval. The full list: [what it does not gate](install.md#what-it-does-not-gate). |
| Phase 1 step 3 · plan-stage panel | A critic report that is empty, cut off or missing | **Partial** (Computed for two critics where opted in; else Instructed) | Phase 1 step 4, *Report validity*: a panel report needs a `model:` line at the frontier tier, then findings, `n/a — <reason>` or `not reviewed — <why>`, then an `end —` line whose count matches. Anything else is re-run once, then the user is asked to waive or abort; any `not reviewed` stops for that question straight away. Computed for `security-critic` and `architecture-critic`: a report that is missing, has no `end —` line, says `not reviewed`, or says `end — 0 findings` with no `n/a —` line is `BLOCKED`, as is an effort below the floor. The script neither judges the model's tier nor counts findings against the `end —` line. |
| Gate 1 · Conformance | Plan file missing or unreadable, or an empty diff walked against it | **Instructed** | Phase 2 step 3 first builds *the change* (the diff against `HEAD` plus the untracked new-file list, plan files excluded, with a no-commits case) and stops to ask the user, before any review, if the plan file is missing or unreadable, has no checklist items for the plan-item, or the change is empty. |
| `security-critic`, `architecture-critic` (both stages) | A report that is empty or cut off; an `n/a` given without reading the change; an empty change | **Partial** (Computed where opted in; else Instructed) | Their agent files give three outcomes: findings, `n/a — <reason>` (the reason names what was read), or `not reviewed — <why>` when the change is empty, at plan stage the brief has no plan text, a tool was refused or a file was unreadable, after any findings when only part was reviewed. Every report ends `end — <N> findings`. *Report validity* treats an empty or cut-off report as invalid. Where the project opted into the verdict, an empty or cut-off report and a `not reviewed` are computed `BLOCKED`; a clean re-run supersedes a cut-off report, never a `not reviewed`. Still self-reported: nothing proves the files named in an `n/a` were read, and an empty change is caught only by Gate 1 or the critic's own `not reviewed`. |
| Task-fit and project-aware critics (both stages) | Any of the above | **Instructed** | *Report validity* covers every report from the panel and Gate 2, and a task-fit brief must copy the critics' `n/a` reason rule and `not reviewed` conditions (Phase 1 step 4). Every `Agent`-spawned reviewer's brief carries the whole change (Gate 2), so an empty brief stops at Gate 1 instead of coming back clean. |
| Gate 2 · `bug-hunter` | An empty brief; nothing executed | **Partial** (Computed where opted in; else Instructed) | Its agent file: `n/a` only when at least one run in its copy reached a changed or new file, and the reason names each check it ran and each changed or new file none of them reached; reading alone is not enough. When nothing ran (an empty change, every copy failed, every call refused or nothing runnable) it reports `not reviewed`, which stops for a waiver. Limits (not zero-work passes): there is no count of what ran (an `executed:` field was tried and shelved: every prose definition of it drew new edge cases). A deletion-only change, or a project where nothing is runnable, stops for a waiver every time. The verdict requires its report at the diff stage and blocks on `not reviewed`; it reads nothing of what ran. |
| Gate 2 · `/code-review`, `/security-review` (built-in) | An empty diff, or a review that did not run | **Partial** (Instructed) | *Report validity*: a missing result, an error, or "nothing to review" on a non-empty change is invalid (re-run once, then ask), except "nothing to review" when the diff is empty but there are new files. Not covered: they take no brief and see only their own target, so new untracked files are never reviewed by them; Gate 2 only records that. |
| Gate 2 · triage | A critic's report missing from the set | **Partial** (Computed for the named reviewers where opted in; else Instructed) | Computed: a required reviewer with no captured report is `missing`, and one that started in the pass and left none blocks it. A task-fit critic is not tracked. A report that never arrived has no `model:` line, so *Report validity* makes it invalid: re-run once, then ask. The root `CLAUDE.md` hard rule says the same in every gear: a reviewer report that errored, never came, or is empty or cut off does not count as passing. A model fallback is caught only as a below-tier `model:` line, and the text no longer says to run `/model` before the re-run. |
| Gate 3 · Test pass | The runner exits 0 having run zero tests; an empty change surface reported as covered | **Partial** (Instructed) | The change surface is now the change Gate 1 builds, new files included, and an empty change stops at Gate 1. Not finding the runner is still covered ("ask — don't silently skip"). Zero tests run is still not: rules defining what counts as a test run were tried for #42 and shelved, because each definition drew new runner-specific edge cases. A `test-runner` report that errored or came back empty has no validity rule of its own under `plan-gates`; only the "Nothing is done until it is tested" hard rule covers it. Runners differ: `go test` exits 0 on "no test files"; pytest exits 5 on no tests collected. |
| Gate 3 · Regression test | A regression test that passes on the old code too | **Instructed** | The `test` skill, step 4: a regression test "must fail on the old code and pass on the new". No evidence of the failing run is required; [#37](https://github.com/JulesNsenda/claude-workflow/issues/37) asks for it. |
| Gate 4 · Runtime verification | "Verified" without observing anything | **Instructed** | Phase 2 step 6: "observe actual behavior"; the root `CLAUDE.md`: the flow is "observed" working at runtime. No evidence is required. |
| Gates 3+4 overlap fingerprint | An empty file list hashed as "unchanged" | **Instructed** | The command in Phase 2 step 6 prints `fingerprint failed` on an error or an empty file list, but exits 0 (*ran*: in an empty repo and outside one), and no fixture asserts it. The rule that the sentinel counts as a failed overlap is an instruction. |
| Gate 5 · Simplify | Nothing to simplify | **Not applicable** | A change that needs no cleanup is a legitimate result, not zero work. |
| Run-stats close (Phase 2 step 11) | Closing a run the parser never counted | **Instructed** | The close is done only when the output says `Ratios over 1 complete run(s).`, nothing follows the `dropped without individual reasons` line, and stderr is empty. That is a condition the model reads, not an exit status, and Phase 1 step 5 skips the close check outright when the clone link doesn't resolve. On a run in an opted-in project the close also re-runs `tally` and requires the ledger's `verdicts` to equal it, a comparison the model makes. `run-stats.sh` itself exits 0 on an empty directory or a file with no block (*ran*); it is a report, not a gate. |
| Light gear | One critic's report empty or missing; tests or runtime unverified | **Partial** (Instructed) | The root `CLAUDE.md` hard rule now covers the reviewer: a report that holds a `not reviewed` outcome, errored, never came, or is empty or cut off does not count as passing, and outside `plan-gates` the session asks the user and waits for their own reply. Still missing: no plan file, no `bug-hunter`, no parser close, and the light-gear critic finds the change itself with `git diff`, which misses new untracked files. Where a project opts into the plan gate, a file-tool edit does need a plan marked approved. |

## The scripts, installers and CI checks

The scripts already fail closed, apart from deliberate, announced skips, which
are listed here so the choice is visible and can be revisited.

| Check | Zero work looks like | Grade | Where |
|---|---|---|---|
| `leak-check.sh` · refusals | Empty blocklist; `git grep` error; wrong repo; no tracked files; a match naming no file (#41); and, with the repo-identity work: a sibling worktree named by `LEAK_CHECK_REPO`; a submodule or other repo; a caller's `GIT_DIR` / `GIT_COMMON_DIR` naming another repo, `GIT_WORK_TREE` naming another tree, or any of them naming no repo; a repo whose `core.worktree` points at the named tree; an index entry git cannot read; a hook's `GIT_INDEX_FILE` that names no file, holds a newline, or is relative with `GIT_DIR` set outside the top of the work tree; a hook run from a subdirectory with `GIT_WORK_TREE` or a relative `GIT_DIR`; a tracked-file list it cannot get; the script fed on stdin, or reached through a symlink loop or an unreadable link; no blocklist location (no argument, no `LEAK_BLOCKLIST_FILE`, `HOME` unset or empty); a blocklist the filter could not read in full; an interrupted run | **Enforced** | Exit 2 for each; `scripts/tests/leak-check.sh` has a case for each refusal asserting its own message. Every run prints its counts: "clean (N files, M patterns)". |
| `leak-check.sh` · caller git env, replace objects | `GIT_LITERAL_PATHSPECS`, a narrowing `GIT_INDEX_FILE`, a `git replace` object hiding a blob, trace output or a `core.fsmonitor` hook writing to stderr, a caller's other `GIT_*` variables | **Enforced** | No effect on what is scanned, except refused (the three variables above) or read (a hook's temporary `GIT_INDEX_FILE`, as an extra, additive pass that keeps only the variables locating the index and objects): the git environment is cleared (`GIT_CONFIG*` and the transport variables kept), `GIT_NO_REPLACE_OBJECTS` is set, trace output is switched off and `core.fsmonitor` is overridden. `scripts/tests/leak-check.sh` has a case for each category, including the hook cases. |
| `leak-check.sh` · names, symlink targets | A secret in a tracked file's name (whole path or any component), or in a symlink's target (index, a caller's index, the work tree, or a type change in the work tree) | **Enforced** | Exit 1; a matching name is never printed, from any list. `scripts/tests/leak-check.sh` has a case for each, and for a names list it cannot read (exit 2). |
| `leak-check.sh` · encodings | Content stored as UTF-16; non-ASCII case folding under a C locale | **No** (known limit) | `git grep` matches bytes in the caller's locale; pinning a locale was measured to change other non-ASCII matches (fixture non-ascii-case-fold). CI's run on the pushed tree is the backstop. |
| `leak-check.sh` · no blocklist | The blocklist file is absent, including a mistyped `LEAK_BLOCKLIST_FILE` | **No** (by design) | Exit 0 with "no blocklist at … — skipping", and the no-blocklist fixture asserts that as a pass. Open question for #42: exit 2 when `LEAK_BLOCKLIST_FILE` is set explicitly but names no file. |
| CI leak job · secret unset | `LEAK_BLOCKLIST` not set (forks, PRs without secrets) | **Partial** (Enforced on a smoke run; No on a push or PR, by design) | The real-scan step exits 0 with a `::notice::` (`ci.yml`, the leak guard job); push and PR runs of `ci.yml` stay fail-open, and the fixture step before it still runs. The step also records `scanned=true` or `scanned=false`, which `ci.yml` returns as `leak_scanned`; a smoke run is red unless it is `true`, except that a pull request also passes on exactly `false` (the smoke run row below, whose fixtures cover this step's record and the verdict). |
| `ref-check.sh` | No agents or skills found; no tokens extracted; no tokens classified; no README or guide links | **Enforced** | Six zero floors at the end of the script ("refusing to report a false clean pass"), fixtures in `scripts/tests/ref-check.d/`. It reads tracked files only, so a new untracked page is not checked by a local run until it is committed. |
| `version-check.sh` | No `version` key, or several | **Enforced** | "Zero keys and several keys are both refusals" (script header), fixtures in `scripts/tests/version-check.d/`. |
| CI version guard · not a tag | A push that is not a tag | **Not applicable** | The real check logs "not a tag push … not applicable" and exits 0 (`ci.yml`, version guard job); the fixtures in the same job still run. |
| `plugin-validate.sh` | No validator output; no `directory.findings`; zero content warnings | **Partial** (Enforced) | Numbered checks 2, 5 and 6 in the script header, with CI fixtures that assert `empty stdout`, the missing-findings case and `zero content warnings`. Not covered: an empty `directory.findings` list passes check 6 vacuously, and `directory.incomplete` is deliberately not asserted (script header). |
| `settings-drift.sh` / `settings-drift.ps1` | Nothing to compare; empty or multi-document live file; jq absent; comparison failed | **Enforced** | Exit 2 "not checked" for each; the CI loops also refuse zero fixtures ("refusing to report a false clean pass"). |
| Installers (`install.sh`, `install.ps1`) | Drift not checked; no agents or skills found; a link source missing | **No** (by design; shown, not failed) | The drift step prints its "not checked" line but swallows exit 2 by design, and the run still ends "Done.". Zero agents or skills prints "(none in repo yet)" and a missing source prints "skip (source missing)"; neither changes the exit code. |
| UTF-8 check (inline in `ci.yml`) | No Markdown or shell files listed | **Enforced** | `bad_utf8` fails on `n == 0`, called once per file type so one empty list cannot hide behind the other. |
| `steps.sh` and the moved suites | No step files; no step ran | **Enforced** | Exit 1 on "no steps found" and when none ran; `steps-selftest.sh` asserts it. |
| Fixture suites (`leak-check.sh`, `bug-hunter-recipe.sh`, `plan-gate.sh`, `review-verdict.sh`, `smoke-verdict.sh`, `steps-selftest.sh` in `scripts/tests/`) | Zero cases passed | **Enforced** | Each ends `[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]`. |
| shellcheck job | A linter that flags nothing, or stops flagging; a glob that matches nothing | **Partial** (Enforced; the glob case Enforced, untested) | `scripts/tests/shellcheck-canary.sh` runs before the lint: a known-bad file must be refused naming SC2086 and a known-good one must pass, each failure with its own message. `SHELLCHECK=<file>` points it at a stub, to check the canary itself (no stub is stored or run by CI). The lint step unsets `SHELLCHECK_OPTS`, as the canary does, so the variable cannot mute the lint behind a green canary. An unmatched glob reaches shellcheck as a literal path, which exits 2 (*ran*, shellcheck 0.9.0). Not covered: only that one rule is proven; and the canary passes `--norc` while the lint does not, so an rc file that silenced the lint would not be seen. |
| PSScriptAnalyzer job | An analyzer that flags nothing, or stops flagging; a file with a syntax error; no paths, or a listed file goes missing; a new `.ps1` not on the list | **Partial** (Enforced) | `scripts/tests/psscriptanalyzer-canary.ps1` runs `scripts/psscriptanalyzer-lint.ps1`, the script the lint step runs: a known-bad file between two good ones must be refused naming the rule, a good file alone must pass, a file with a syntax error must be refused as a `ParseError` (exit 1), a known-bad file with a bracketed name (`bad[1].ps1`) and one beside a `PSScriptAnalyzerSettings.psd1` that excludes its rule must still be refused, and no paths or a missing path must be refused with exit 2, each failure with its own message. `PSSA_LINT=<copy.ps1>` points it at a mutant (none is stored or run by CI). The lint script passes `-Settings @{}`, so a settings file beside a linted file is not discovered. Not covered: only that one rule is proven; and a new `.ps1` is never linted, because the list is fixed paths ([#56](https://github.com/JulesNsenda/claude-workflow/issues/56)). |
| Scheduled smoke run (`smoke.yml`) | No commit, so no check runs; a called job skipped or cancelled; the leak scan skipped for an empty or unpassed `LEAK_BLOCKLIST`; the `leak_scanned` output dropped by the runner as masked; a red run that nobody sees; a failed issue lookup read as no open issue; a second issue opened beside an open one; an older green run closing the issue of a ref that has moved; the schedule disabled or a run dropped; a run that fails at startup | **Partial** (Enforced; one `report` per ref by concurrency, untested) | Weekly it calls every `ci.yml` job. The verdict step of its `report` job exits 1 unless `ci` ended `success` and the leak job returned `leak_scanned` as `true`; on a pull request exactly `false` passes too. An empty `leak_scanned` beside a successful `ci`, which is how a masked drop would read, is red on every event and the message says to look for Skip output 'scanned' in the leak job's log; beside a failed `ci` it is reported as unknown. On a scheduled or dispatched run the issue step then keeps a failure issue for the ref: what it opens, comments on and closes, and what it does when the ref has moved or a call fails, is under "The failure issue" in [maintaining.md](maintaining.md). `scripts/tests/smoke-verdict.sh` runs the two shipped blocks of `report` against each result, output, event and canned issue list (a stub `gh`, the block's own jq filter), and the leak job's scan step against a stub scanner, each case asserting its own messages or records. It refuses a `report` job or a step in it that is not the shape it tests, permissions, a missing concurrency block, a cancel-in-progress and an expression inside a `run:` block included (its header lists the rules), and an expression inside the scan block, with a stored fixture for each rule; `SMOKE_YML=<file>` and `CI_YML=<file>` point it at a mutant (none is stored or run by CI). Not covered: a job or step in `ci.yml` with a false `if:` or with continue-on-error reads as success (a note in `ci.yml` only); of the leak job's scan step the fixtures run the block alone, so not its own `if:`, continue-on-error, shell or env wiring, nor the output mapping in `ci.yml`; of `report`, the values of needs and runs-on, the name of the concurrency group, and the top-level triggers, are not asserted, and no fixture reaches GitHub's API, so the token's rights and the shape of its answers are not tested; a ref that moves while a passing run is under way keeps its issue open until a later run passes; another workflow, a fork's pull request included, can name the `report` concurrency group and so delay or cancel the report, or, with cancel-in-progress, make it file a false failure (a cancelled verdict); a tool change that makes a fixture assertion vacuous (no mutant is run on a schedule); a `report` job still waiting when a third run on the same ref arrives is cancelled by GitHub and writes nothing; an issue for a branch that was deleted, or one whose title was edited, is never closed by the run; a broken call, a permission widened past the caller's included, is not caught before merge by any check: it is a failed run named after the workflow file, with no jobs, in the Actions tab, that adds no red check, does not block the merge and opens no issue, and whether GitHub notifies anyone depends on their notification settings and was not observed; a startup failure with a cause on GitHub's side, with no edit, is caught by nothing; GitHub can drop a scheduled run under load; it disables the schedule after 60 days without repository activity; the schedule scans only the tip of `main`, not history, other branches or tags. |

## What this means for #42

The gaps sat almost entirely in the model-run gates, plus the leak guard's
deliberate skips and the installers' report-only lines. #42's acceptance
criteria, read against the table as regraded:

- **"Review gate fails when critic output is empty or timed out"**: done at the
  instruction level. *Report validity* in `plan-gates` covers every report
  from the plan-stage panel and Gate 2, task-fit critics included, and the
  root `CLAUDE.md` hard rule covers every gear. The built-in `/code-review`
  and `/security-review` are held to a looser shape (Partial in the table).
  For the three named reviewers it is also computed (#36), where a project
  opts in and the session runs the script.
- **"Plan-conformance fails when plan file is missing/unparseable"**: done at
  the instruction level, in Gate 1, together with the empty-change stop. The plan
  gate (#35), where a project opts in, enforces that an approved plan is open
  before a file-tool edit, not that it has a checklist; enforcing the walk itself
  is still open under #36, whose computed verdict covers reviewer reports only.
- **"bug-hunter fails when it did not execute"**: done as an outcome, not a
  count. `n/a` needs a run that reached a changed or new file, and nothing run is
  `not reviewed`. The `executed: <N>` count was tried and shelved.
- **"Test gate fails when 0 tests ran"**: still open. Defining a test count, or
  "passing", in prose for every runner did not converge under review; the
  workable route is the runner's own exit status and summary, still open under
  #36.
- **"Each gate emits a count of work actually done"** (#42's proposed change):
  still only `leak-check.sh` prints its counts on every run, and the `test`
  skill asks for test counts. The reviewer reports at the plan-stage panel and
  Gate 2 now name what they did instead (`n/a — <reason>`, `not reviewed —
  <why>`) and close with `end — <N> findings`; the test pass and the built-in
  reviews do not. The computed verdict prints the artifacts expected and found
  and the checks passed and failed, except when `jq` does not run, the pass's
  `pass.json` is unreadable, or there is no pass.
- **Fixtures per zero-work case**: done for the scripts, except the skips
  listed above. Commands embedded in skills, such as the overlap fingerprint,
  can be fixture-tested the way `bug-hunter-recipe.sh` tests the block in
  `bug-hunter`'s agent file. #36 so far saves results for the three named
  reviewers only; the rest of the model-run gates need more of them, or the eval
  cases in
  [#40](https://github.com/JulesNsenda/claude-workflow/issues/40).

Open after the instruction-level fixes, besides the test-count criterion
above and the open questions in the scripts table: a validity rule for the
`test-runner` report; the light-gear critic and the built-in reviews missing
new untracked files; a deletion-only or non-runnable change always stopping
for a waiver; and model-fallback detection. The computed verdict (#36) judges
only the three named reviewers' outcome lines and effort, where a project opts
in; tests, conformance, task-fit critics and the built-ins still wait on saved
results, so #36 stays open. The #35 hook enforces only the approval stop, within
the limits in its row.
