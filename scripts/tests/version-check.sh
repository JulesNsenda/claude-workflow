#!/usr/bin/env bash
#
# version-check.sh fixtures — the fixture step of the version-guard job, moved
# out of .github/workflows/ci.yml so that shellcheck sees it and one command
# runs it. The step is one file in scripts/tests/version-check.d/. The shared
# contract (how a step runs, the shared RUNNER_TEMP, the trust boundary, the
# state-sharing rule, line 1 of a step) is the header of scripts/tests/steps.sh,
# not restated here. The two real checks of the job stay in ci.yml: the real
# manifest must stay parseable, and the real tag must agree with it.
#
# Runs on EVERY push and PR, not just tags. The real check only fires on a tag
# push, so without these fixtures the script would sit unexercised between
# releases and first prove itself broken at the one moment it matters. Each
# assertion greps for THAT check's message rather than the exit status: several
# of these paths exit 1 for more than one reason, so exit-status-only assertions
# would let guards be deleted with the job still green (the same measurement
# that shaped the ref-check fixtures, scripts/tests/ref-check.sh).
#
# The step invokes scripts/version-check.sh as `sh`, not `bash`, so the POSIX
# constraint is exercised rather than merely linted.
#
# Usage, from anywhere:
#   bash scripts/tests/version-check.sh                 every step
#   bash scripts/tests/version-check.sh <name>...       just those (the name is the
#                                                       file name without NN- and .sh)
#   bash scripts/tests/version-check.sh --list          the step names
#
# Notes on the step:
#   - A step's `$0` is its own file here, where CI's was a temp script path.
#     The step does not use it (grepped when it was moved).
#   - The step body was grepped when it was moved for `$_`, PIPESTATUS, LINENO,
#     BASH_COMMAND, BASH_SOURCE, caller, OLDPWD, SHLVL, excludesFile,
#     attributesFile and `git config` (what line 1 or the runner's git setup could
#     change), and contains none of them (it makes no git call at all).
#
# The byte-identity claim is dated. Each step file after line 1 was equal to its
# ci.yml step after dedent, at the commit that added scripts/tests/version-check.d/
# (`git log --diff-filter=A --reverse --format=%h -- scripts/tests/version-check.d | head -1`),
# and the files are edited normally since: that diff is a proof of the move, not
# an invariant. A new case for scripts/version-check.sh goes in as a new step
# file here, numbered after the last one, under the lint convention in the steps.sh
# header.

unset CDPATH
root=$(cd "$(dirname "$0")/../.." && pwd) || { echo "version-check fixtures: cannot find the repo root" >&2; exit 2; }

# Nothing to unset: scripts/version-check.sh reads no environment variable (its
# mentions of $GITHUB_REF_NAME are comment and message text), and the CI step it
# replaced read no job-level env:.
exec bash "$root/scripts/tests/steps.sh" "$root/scripts/tests/version-check.d" "$@"
