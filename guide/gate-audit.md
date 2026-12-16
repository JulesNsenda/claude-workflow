# Gate audit: does each gate fail when it did no work?

A check that runs, finds nothing and reports a pass looks exactly like a clean
result. The leak guard did this until
[issue #41](https://github.com/JulesNsenda/claude-workflow/issues/41): a run from
the wrong folder searched another repo, found nothing, and said "clean". This
page is the audit [issue #42](https://github.com/JulesNsenda/claude-workflow/issues/42)
asks for *before* any code: every gate in the workflow, what "did no work"
looks like for it, and whether anything notices.

Audited on 2026-12-16 against `main` at `ff8b71b`. Each row names the text it
was read from, so a row can be re-checked when that text changes.

**How to read the "Detected?" column.**

- **Enforced:** a script refuses zero work with a non-zero exit, and a
  deliberately broken fixture asserts the message.
- **Instructed:** a skill or agent file tells the model to treat zero work as a
  failure. Nothing checks that the model obeyed.
- **Partial:** some zero-work shapes are caught, others are not; the row says
  which.
- **No:** nothing catches it.

## The model-run gates (`plan-gates` and the light gear)

These run inside a Claude session, so the best any of them can be today is
**Instructed**. That is the gap
[#36](https://github.com/JulesNsenda/claude-workflow/issues/36) (a verdict computed
from saved results) exists to close; this table says where it matters most.

| Gate | Zero work looks like | Detected? | Where it is (or isn't) handled |
|---|---|---|---|
| Plan approval stop | Code written with no plan file, or a plan never approved | **No** | A hard rule in the root `CLAUDE.md` and Phase 1 step 6 of `plan-gates`. Nothing checks a plan file exists before an edit; [#35](https://github.com/JulesNsenda/claude-workflow/issues/35) proposes a hook. |
| Gate 1 · Conformance | Plan file missing or unreadable, or an empty diff walked against it | **No** | Phase 2 step 3: the main session "walks the diff against the plan file item by item". No rule says what to do when either side is empty, so "every item matches" can be said of zero items. |
| Gate 2 · `security-critic`, `architecture-critic` | A report that is empty, cut off, or an `n/a` given without reading the diff | **Partial** | Their agent files require a `model:` line, then findings or exactly `n/a — <reason>`, so a silent pass needs a written reason. Not covered: an empty or truncated report (no rule says it counts as a failed review), and an empty diff (these two have no empty-brief guard, unlike `bug-hunter`). |
| Gate 2 · `bug-hunter` | Nothing executed, or an empty brief | **Partial** | `plan-gates` Phase 2 step 4: "If both the diff and the list are empty, stop … an empty brief must not come back as a clean `n/a`." Each finding needs `evidence` (`reproduced` plus the command, or `not runnable here` plus why). Not covered: an `n/a — <reason>` carries no evidence, so an `n/a` cannot show that anything ran. |
| Gate 2 · `/code-review`, `/security-review` (built-in) | An empty diff, or a review that did not run | **No** | Findings with no severity count as `high` (Phase 1 step 4), but nothing says what an empty result from these means. Their behaviour on an empty diff was not checked for this audit. |
| Gate 2 · triage | A critic's report missing from the set | **Partial** | The `model:` line is cross-checked against the agent's pin, and a fallback model means a re-run (Phase 2 step 4). A report that never arrived is not named as a failure. |
| Gate 3 · Test pass (`test-runner`, `/test` skill) | The runner exits 0 having run zero tests; an empty change surface reported as "all covered" | **Partial** | Both say "if you genuinely can't determine [the runner], say so — don't silently skip" and report "suite result (counts, duration)". Not covered: no rule says a count of zero tests is a failure, or that an empty change-surface list needs a reason. Some runners exit non-zero on zero tests (pytest exits 5); others pass, such as jest with `--passWithNoTests`. |
| Gate 3 · Regression test | A regression test that passes on the old code too | **Instructed** | The `test` skill, step 4: a regression test "must fail on the old code and pass on the new". No evidence of the failing run is required; [#37](https://github.com/JulesNsenda/claude-workflow/issues/37) asks for it. |
| Gate 4 · Runtime verification | "Verified" without observing anything | **Instructed** | Phase 2 step 6: "observe actual behavior"; the root `CLAUDE.md`: "observed working at runtime". No evidence is required. |
| Gates 3+4 overlap fingerprint | An empty file list hashed as "unchanged" | **Enforced** (in the command) | The fingerprint command in Phase 2 step 6 prints `fingerprint failed` on an error or an empty file list, and that counts as a failed overlap. It is a command the model runs, not a CI check. |
| Gate 5 · Simplify | Nothing to simplify | **Not applicable** | A change that needs no cleanup is a legitimate result, not zero work. |
| Run-stats close (Phase 2 step 11) | Closing a run the parser never counted | **Enforced** (in the success condition) | The close is done only when the output says `Ratios over 1 complete run(s).` with nothing after the `dropped without individual reasons` line, so a zero-run result cannot satisfy it. On its own, `run-stats.sh` exits 0 on an empty directory or no blocks (it is a report, not a gate). |
| Light gear | Any of the above, with one reviewer | Same as above | The root `CLAUDE.md` light clause: one reviewer, then verify, test and a runtime check. It inherits every gap above, with no second reviewer to notice an empty report. |

## The scripts and CI checks

These are where the rule is already kept. Listed so the audit is complete, and
so a regression here is noticed.

| Check | Zero work looks like | Detected? | Where |
|---|---|---|---|
| `leak-check.sh` | Empty blocklist; `git grep` error; wrong repo; no tracked files; a match naming no file | **Enforced** | Exit 2 for each, with its own fixture in `scripts/tests/leak-check.sh` (fixed by #41). |
| `ref-check.sh` | No agents or skills found; no tokens extracted; no tokens classified; no README or guide links | **Enforced** | Six zero floors at the end of the script ("refusing to report a false clean pass"), with fixtures in `scripts/tests/ref-check.d/`. |
| `version-check.sh` | No `version` key, or several | **Enforced** | "Zero keys and several keys are both refusals" (script header), fixtures in `scripts/tests/version-check.d/`. |
| `plugin-validate.sh` | No validator output; no `directory.findings`; zero content warnings | **Enforced** | Numbered checks 2, 4 and 5 in the script header, and the plugin-validate job's broken fixtures in `ci.yml` (one asserts `zero content warnings`). |
| `settings-drift.sh` / `settings-drift.ps1` | Nothing to compare; empty or multi-document live file; jq absent; comparison failed | **Enforced** | Exit 2 "not checked" for each; the CI loops also refuse zero fixtures ("refusing to report a false clean pass"). |
| UTF-8 check (inline in `ci.yml`) | No Markdown or shell files listed | **Enforced** | `bad_utf8` fails on `n == 0`, called once per file type so one empty list cannot hide behind the other. |
| `steps.sh` and the moved suites | No step files; no step ran | **Enforced** | Exit 1 on "no steps found" and when none ran; `steps-selftest.sh` asserts it. |
| Fixture suites (`leak-check`, `bug-hunter-recipe`, `steps-selftest`) | Zero cases passed | **Enforced** | Each ends `[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]`. |
| shellcheck job | A glob that matches nothing | **Enforced** (by shellcheck) | An unmatched glob reaches shellcheck as a literal path, which exits 2 (checked with shellcheck 0.9.0). |
| PSScriptAnalyzer job | A file in its fixed list goes missing | **Not checked** | The list is two fixed paths. Whether a missing path fails the job depends on PowerShell's error preference in Actions; this audit did not test it. |

## What this means for #42

Every gap is in the model-run gates; the scripts already fail closed. The
#42 acceptance criteria, read against the table:

- **"Test gate fails when 0 tests ran"**: a one-line rule in `test-runner` and
  the `test` skill (a suite result of zero tests executed is a failure, as is
  an empty change surface without a reason) closes the Instructed half now.
  Enforcing it needs #36.
- **"Review gate fails when critic output is empty or timed out"**: a rule in
  `plan-gates` Phase 2 step 4 (a missing, empty or `model:`-less report is a
  failed review and is re-run), plus the empty-brief guard `bug-hunter`
  already has, extended to the two predefined critics.
- **"Plan-conformance fails when plan file is missing/unparseable"**: a rule in
  Gate 1. Enforcing it is #35's hook.
- **"bug-hunter fails when it did not execute"**: require evidence on an
  `n/a` too, such as the commands it ran.
- **Fixtures per zero-work case**: possible today only for the scripts (done).
  For the model-run gates a fixture needs the saved results #36 proposes, or
  the eval cases in [#40](https://github.com/JulesNsenda/claude-workflow/issues/40).

So the instruction-level fixes are small and can land on their own; the
enforced versions wait on the decision about hooks and saved results
(#35, #36).
