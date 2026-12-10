#!/usr/bin/env bash
#
# run-stats.sh fixtures — every step of the run-stats job, moved out of
# .github/workflows/ci.yml so that shellcheck sees them and one command runs
# them. Each step is one file in scripts/tests/run-stats.d/. The shared contract
# (how a step runs, the shared RUNNER_TEMP, the trust boundary, the
# state-sharing rule, line 1 of a step) is the header of scripts/tests/steps.sh,
# not restated here. All three steps of the job were fixtures, so none stays
# inline; the job's one step is the call of this file.
#
# The parser exits 0 on every parse path (and 1 only for a bad directory
# argument), so the message is the only thing to assert on along those
# paths: every parser path has a fixture, and every assertion greps for THAT
# path's message (or computes a value), never only an exit status.
#
# Usage, from anywhere:
#   bash scripts/tests/run-stats.sh                 every step
#   bash scripts/tests/run-stats.sh <name>...       just those (the name is the
#                                                   file name without NN- and .sh)
#   bash scripts/tests/run-stats.sh --list          the step names
#
# Notes on the steps:
#   - Each step here builds the directories it uses, so none leans on another;
#     one that ever does must say so in its own header comment.
#   - The first step prints which awk ran: the parser is exercised only on the
#     default awk of the machine (mawk on CI's ubuntu-latest, usually gawk under
#     Git Bash). Fixture 29 (CRLF input) proves something only where awk keeps
#     the CR, as it does on Linux; gawk under Git Bash strips it. The
#     authoritative run is mawk on Linux; a Git Bash run is informational.
#   - Fixture 40 (an unreadable directory) needs chmod 000 to bite: it is
#     skipped under root, and under Git Bash on NTFS, where chmod 000 is
#     ignored, step 03 FAILS at fixture 40 (every other `::error::` line is
#     real). A Linux run as non-root, WSL included, is the authoritative local
#     run. The fix arrives in the next commit.
#   - A step's `$0` is its own file here, where CI's was a temp script path. No
#     step uses it (grepped when they were moved).
#   - The 3 bodies were grepped when they were moved for `$_`, PIPESTATUS,
#     LINENO, BASH_COMMAND, BASH_SOURCE, caller, OLDPWD, SHLVL, excludesFile,
#     attributesFile and `git config` (what line 1 or the runner's git setup could
#     change), and none contains any of them; none calls git (the one match for
#     "git" is the word "gitignored" in a comment in 01).
#
# The byte-identity claim is dated. Each step file after line 1 was equal to its
# ci.yml step after dedent, at the commit that added scripts/tests/run-stats.d/
# (`git log --diff-filter=A --reverse --format=%h -- scripts/tests/run-stats.d | head -1`),
# and the files are edited normally since: that diff is a proof of the move, not
# an invariant. A new case for scripts/run-stats.sh goes in as a new step file
# here, numbered after the last one, under the lint convention in the steps.sh
# header.

unset CDPATH
root=$(cd "$(dirname "$0")/../.." && pwd) || { echo "run-stats fixtures: cannot find the repo root" >&2; exit 2; }

# Nothing to unset: the caller's PATH and locale do reach the steps, but the
# parser's awk calls are pinned to LC_ALL=C, and scripts/run-stats.sh reads no
# other variable a caller could set (its one ENVIRON["S"] is assigned on the awk
# call itself).

exec bash "$root/scripts/tests/steps.sh" "$root/scripts/tests/run-stats.d" "$@"
