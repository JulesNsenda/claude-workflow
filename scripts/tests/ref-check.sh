#!/usr/bin/env bash
#
# ref-check.sh fixtures — the fixture steps of the ref-check job, moved out of
# .github/workflows/ci.yml so that shellcheck sees them and one command runs
# them. Each step is one file in scripts/tests/ref-check.d/. The shared contract
# (how a step runs, the shared RUNNER_TEMP, the trust boundary, the
# state-sharing rule, line 1 of a step) is the header of scripts/tests/steps.sh,
# not restated here. The one real check, `sh scripts/ref-check.sh` on this repo,
# stays in ci.yml.
#
# A checker that quietly matches nothing exits 0 forever and reads as green,
# so every check of scripts/ref-check.sh has a broken fixture, and every
# assertion greps for THAT check's message, never only an exit status.
#
# Usage, from anywhere:
#   bash scripts/tests/ref-check.sh                 every step
#   bash scripts/tests/ref-check.sh <name>...       just those (the name is the
#                                                   file name without NN- and .sh)
#   bash scripts/tests/ref-check.sh --list          the step names
#
# Notes on the steps:
#   - Each step here rebuilds the paths it uses, so none leans on another; one
#     that ever does must say so in its own header comment.
#   - 12-root-resolution-edge-cases expects "no root argument outside a git repo".
#     Run here, GIT_CEILING_DIRECTORIES (the GIT paragraph of the steps.sh header)
#     keeps that deterministic even when TMPDIR itself sits inside a git checkout.
#     The step's own "sibling of the checkout" reasoning is the CI case; this is
#     the local one.
#   - A step's `$0` is its own file here, where CI's was a temp script path.
#     No step uses it for anything but a comment (grepped when they were moved).
#   - The 12 bodies were grepped when they were moved for `$_`, PIPESTATUS,
#     LINENO, BASH_COMMAND, BASH_SOURCE, caller, OLDPWD, SHLVL, excludesFile,
#     attributesFile and `git config` (what line 1 or the runner's git setup could
#     change), and none contains any of them (their only git calls are
#     `git init -q && git add -A` in 08 and 11: neither reads nor sets a config key).
#
# The byte-identity claim is dated. Each step file after line 1 was equal to its
# ci.yml step after dedent, at the commit that added scripts/tests/ref-check.d/
# (`git log --diff-filter=A --reverse --format=%h -- scripts/tests/ref-check.d | head -1`),
# and the files are edited normally since: that diff is a proof of the move, not
# an invariant. A new case for scripts/ref-check.sh goes in as a new step file
# here, numbered after the last one, under the lint convention in the steps.sh
# header.

unset CDPATH
root=$(cd "$(dirname "$0")/../.." && pwd) || { echo "ref-check fixtures: cannot find the repo root" >&2; exit 2; }

# The one variable this suite needs the steps not to inherit: the steps, as they
# were in ci.yml, set it per call, where they want it. Done here, not in the
# shared runner.
unset REF_CHECK_ALLOW_UNTRACKED

exec bash "$root/scripts/tests/steps.sh" "$root/scripts/tests/ref-check.d" "$@"
