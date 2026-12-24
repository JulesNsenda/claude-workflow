# Maintaining this repo

CI, repo hygiene and how releases are cut. Day-to-day commands for working on the repo are in [`.claude/CLAUDE.md`](../.claude/CLAUDE.md).

## Repo hygiene

CI runs `shellcheck` on the shell scripts, PSScriptAnalyzer on the PowerShell
installer and the PowerShell drift script, two **settings-drift** jobs (the
fixtures in [`scripts/settings-drift-fixtures/`](../scripts/settings-drift-fixtures/README.md)
run through `settings-drift.sh` on Linux and `settings-drift.ps1` under Windows
PowerShell 5.1 and PowerShell 7, plus the installers run against a scratch home
to check the drift report, the symlink cases and that a dry run writes nothing),
a **smoke test** that parses
[`scripts/run-stats.example.md`](../scripts/run-stats.example.md) with
`run-stats.sh` — so the format doc and the parser can't drift apart silently,
with every parser path fixtured in
[`scripts/tests/run-stats.d/`](../scripts/tests/run-stats.d/) and run by
`bash scripts/tests/run-stats.sh` —
a **reference check** ([`ref-check.sh`](../scripts/ref-check.sh)) that fails the
build when the docs and the agent/skill tree stop agreeing — a renamed or
deleted agent leaves either a dangling mention or a definition nothing points
at, and neither used to fail anything — a **plan gate** job, which runs
`bash scripts/tests/plan-gate.sh` against
[`plan-gate.sh`](../skills/plan-gates/plan-gate.sh), the command line of its
[hook fragment](../skills/plan-gates/plan-gate-hook.json) as shipped, the
`plan-gates` skill and the install guide's opt-in block (the suite's header says
what is bound) — a **review verdict** job, which runs
`bash scripts/tests/review-verdict.sh` against
[`review-verdict.sh`](../skills/plan-gates/review-verdict.sh), the command line
of its [capture fragment](../skills/plan-gates/review-capture-hook.json) as
shipped, the install guide's verdict opt-in block, and
[`run-stats.sh`](../scripts/run-stats.sh) on the run-stats example — and a
**leak guard**: the build fails if
any blocklisted private string lands in the tree, or if any tracked Markdown
file or shell script is not valid UTF-8. The blocklist itself lives *outside* the repo (as the
`LEAK_BLOCKLIST` GitHub Actions secret — one regex per line) precisely so the
repo never has to name the things it must not contain. Each run prints the repo
it scanned and how many tracked files and patterns it checked, and a run that
would check nothing, or check another repo than the one the script lives in,
fails instead of reading as clean (to scan another repo on purpose, run from it
with `LEAK_CHECK_REPO=<path>` naming it).

The reference check gets its own guard, because a checker that quietly matches
nothing exits 0 forever and reads as green. Its CI job carries one deliberately
broken fixture per check, and asserts the *message* each one produces rather
than just a non-zero exit — asserting the exit code alone was measured to let
three of the four checks be deleted with the job still passing. The same
measurement killed an earlier CRLF fixture that turned out to be tautological.

Those fixtures live in [`scripts/tests/ref-check.d/`](../scripts/tests/ref-check.d/),
one file per CI step it replaced, where shellcheck sees them. `bash scripts/tests/ref-check.sh`
runs them all, `bash scripts/tests/ref-check.sh <name>` runs one and `--list` names
them (the suite wrapper is [`ref-check.sh`](../scripts/tests/ref-check.sh) in
`scripts/tests/`). The header of [`steps.sh`](../scripts/tests/steps.sh), the runner,
owns how a step runs and the trust boundary; the `env -i` command for a run as
clean as CI's is in `.claude/CLAUDE.md` in the clone, under "What a local suite
run trusts". The runner has a CI job of its own, the step runner job, which runs
`bash scripts/tests/steps-selftest.sh`: a toy suite per failure mode, each
asserting its own message, and `STEPS_RUNNER=<file>` points it at a mutant.

Which checkers have moved, and which fixture blocks are still inline in `ci.yml`,
is in `.claude/CLAUDE.md` in the clone, under "Commands".

A **plugin-validate** job runs [`plugin-validate.sh`](../scripts/plugin-validate.sh)
against the checkout under an exact Claude Code version, because the validator's
rules move between releases (the reserved-name rule that rejected this repo's old
plugin name appears in no changelog). The binary is the platform package from the
npm registry, fetched by exact version, checked against a recorded sha512 and run
straight out of the tarball — no `npm install`, so no lifecycle scripts, and no
secrets in the job. The script reads the validator's JSON and asserts the verdict
*and* what is expected to be said: exactly one content warning (the root
`CLAUDE.md` is not loaded by a plugin install — it is the product for a clone
install, so `--strict` can never pass here, and any new warning, such as a
file with no frontmatter `description`, fails) and no directory finding but the
missing icon; `advice[]` is out of scope, and so are frontmatter field names
and values, which the validator does not check. It carries the same
one-fixture-per-failure self-guard, using the real pinned binary where a tree can provoke the
failure and tiny stub binaries where none can. The expected version is a
mandatory argument that the job takes from its single pin, so bumping the pin is
a deliberate PR (the version and its integrity, on adjacent lines) and it shows
what the newer validator says. The pin is trusted, not proven: a compromised
pinned binary could forge green as well as red.

## Scheduled smoke run

The CI workflow runs only on a push to `main`, a tag or a pull request, so a
quiet repo never finds out that a check has stopped working: a new runner image,
a new PSScriptAnalyzer on the gallery, the pinned Claude Code tarball gone from
npm, or a `LEAK_BLOCKLIST` secret that changed and was never scanned with.
[`smoke.yml`](../.github/workflows/smoke.yml) covers that
([issue #48](https://github.com/JulesNsenda/claude-workflow/issues/48)). It
calls `ci.yml`, so every job there runs, fixtures and canaries included. ("Smoke"
here is this workflow, not the run-stats smoke test job above.)

- weekly, Mondays at 05:17 UTC, on the tip of `main`;
- by hand from the Actions tab or with `gh workflow run smoke.yml`, on any
  branch or tag (only once the file is on `main`);
- on a pull request that touches `.github/workflows/`, so that an edit breaking
  only the call (`workflow_call` removed, a permission wider than the caller
  grants, a secret passed that `ci.yml` does not declare) is tried on the PR
  that makes it. Such a PR runs the CI jobs twice. A broken call shows as a
  failed run named after the workflow file, with no jobs, in the Actions tab: it
  adds no red check to the PR and does not block a merge, so look for it before
  merging a workflow change. GitHub may notify whoever pushed the commit,
  depending on their notification settings; that was not observed here.

The run is red unless the called CI run succeeded and the leak job scanned (a
pull request may report a skip, since a fork has no secrets). A push run skips
the leak scan with a notice when the secret is empty, which is right for a fork
and wrong for the weekly check. The verdict is the run's own status, shown in
the Actions tab. The CI badge in the README reports `ci.yml`'s
own runs, not these.

**The failure issue.** So that a red run is seen without opening the Actions
tab, a scheduled or dispatched run also keeps an issue (a pull request's run
never touches one):

- A failed run opens `Scheduled smoke run failed`, or comments on it if it is
  open. The next passing run comments that it passed and closes it. Should
  more than one such issue be open, each is commented on, and on a pass closed.
- A run on any ref but `main`, such as a dispatch on a branch or a tag, has the
  ref in its title, for example
  `Scheduled smoke run failed (refs/heads/my-branch)`, and never touches
  `main`'s. Only a passing run on the same ref closes it, so close one for a
  deleted branch by hand.
- Anything but a passing verdict counts as a failure. A dispatched run that you
  cancel by hand therefore opens or comments too: close that issue by hand.
  `gh run cancel --force <run-id>` skips `report` as well, but GitHub advises it
  only for a run that a plain cancel does not stop (neither observed here).
- A passing run whose commit is no longer the head of its ref, such as a re-run
  of an old run or a run during which you pushed, closes nothing, so it cannot
  close the issue of a ref that may still fail. A failing run is filed either
  way, naming the commit it checked, and its log says that the ref has moved.
  So re-running an old failed run may open an issue that the next passing run on
  the ref closes.
- Only open issues with that exact title that a workflow opened are touched. The
  text gives the results, the ref, the commit and a link to the run, never
  anything from a log.
- If listing, opening, commenting on or closing an issue fails, the `report` job
  fails, so a run whose verdict passed is red too. Its log says which call. The
  same goes for reading the ref's head on a passing run, since a close must be
  on the current head; a failing run is filed anyway, with a warning.

The verdict step, the issue step and the leak job's scan step have fixtures,
`bash scripts/tests/smoke-verdict.sh`, run by the CI job of the same name.

What the smoke run does not cover is listed in one place, its row in
[`gate-audit.md`](./gate-audit.md). What an operator does about it:

- **A missing Monday run is silent.** GitHub can delay or drop a scheduled run
  under load, so look in the Actions tab now and then.
- **GitHub disables the schedule of a public repository after 60 days without
  activity.** Turn it back on with `gh workflow enable smoke.yml`.
- **Notifications for a scheduled run go to one person:** whoever last changed
  the cron line, or, after the workflow was disabled, whoever re-enabled it. So
  re-enabling a disabled workflow (the command above) moves them to you; on one
  that is not disabled, edit the cron line to take them over.
- **A fork** runs no schedule until its owner enables scheduled workflows; an
  owner who does can set their own `LEAK_BLOCKLIST` secret or disable
  `smoke.yml`.
- **A blocklist update can name files publicly.** A later run scans with the new
  patterns, and a match prints the names of the files in a public log. So before
  changing the secret:
  1. Write the new list to the default `~/.claude/leak-blocklist.txt`, outside
     the clone.
  2. Run `bash scripts/leak-check.sh` on an up-to-date `main`, on every branch
     with an open PR from this repo (its runs get the secret), on any branch or
     tag you mean to dispatch on, and on any commit you will tag. The scan folds
     case by your locale and CI by its own, so a pattern with non-ASCII letters
     can differ between them (the encodings row in `gate-audit.md`).
  3. Push any fix first. Its diff is public and shows what was removed, so word
     the commit message neutrally. The string stays in history: only a history
     rewrite truly removes it. So once the secret has the new string, don't
     re-run a CI or smoke run of any commit older than the fix, tags included:
     a re-run scans its old commit with the new list.
  4. Read the titles of the `Scheduled smoke run failed (…)` issues, open and
     closed: they hold ref names, in public, and the scan does not read them.
     Delete one that names the string; a retitle stays in the issue's history.

## Releases

Two things carry the version that a *consumer* reads — the git tag a clone pins
with `git checkout v1.0.0`, and the `version` field in the plugin manifest a
plugin install reads. [`version-check.sh`](../scripts/version-check.sh) asserts
they agree, and CI runs it on tag pushes. So the order is **push the tag, wait
for CI, then create the release**: the check is deliberately detective rather
than preventive, and a tag that nothing has consumed yet is cheap to delete and
re-cut. What it exists to prevent is the two disagreeing *silently*.

`CHANGELOG.md` is a third carrier and is **not** guarded — cutting a tag whose
version has no matching changelog heading still passes. That leg stays a human
check for now.

The workflow triggers on `*`, not `v*`, on purpose. The trigger filter is the
real gate on which tags get checked, so a `v*` filter would mean `git tag 1.1.0`
runs no CI at all — the guard silently absent at exactly the moment it exists
for. Matching every tag lets the script's own shape check reject a non-`v` tag
loudly instead.

It carries the same self-guard as the reference check — a fixture per failure
mode, asserting the message rather than the exit status — and those fixtures run
on every push, not only on tags, so the script can't sit unexercised between
releases and first prove itself broken at the one moment it matters. Two of them
aren't about the script at all. One covers a wiring mistake in the CI file:
`github.ref` is `refs/tags/v1.0.0` while `github.ref_name` is `v1.0.0`, and
passing the former would fail every release forever without a bare-tag fixture
ever noticing. Another runs the script against the *real* manifest on every
push — otherwise the default-manifest path, which is the only path a release
uses, would first be exercised at tag time. The fixtures live in
[`scripts/tests/version-check.d/`](../scripts/tests/version-check.d/) and run by
`bash scripts/tests/version-check.sh`; the real-manifest and real-tag checks
stay inline in the CI file.

One guard has no fixture and can't have one: the multi-line-value refusal is
unreachable while the key-count floor above it stands, and is verified by
mutation instead. That floor counts *occurrences*, not matching lines, because
counting lines inverted the whole check on a single-line manifest — `v9.9.9`
passed clean against a manifest whose real version was `1.2.3`. The regression
fixture asserts both directions.

What the version numbers themselves mean — and why "breaking" is read against
the installed surface rather than an API — is in
[`CHANGELOG.md`](../CHANGELOG.md).
