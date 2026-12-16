#!/usr/bin/env bash
#
# leak-check.sh — fail if any TRACKED file matches a blocked pattern.
#
# The blocklist lives OUTSIDE this repo on purpose: it names exactly the things
# that must never appear here, so committing it would be the leak. One extended
# regex per line, matched case-insensitively.
#
# Usage:
#   scripts/leak-check.sh [blocklist-file]
#   # default: $LEAK_BLOCKLIST_FILE, else ~/.claude/leak-blocklist.txt
#   # scans the repo of the current directory, which must be the repo this
#   # script lives in; LEAK_CHECK_REPO=<path> names another repo on purpose.
#
# Output discipline: on a hit, print FILE NAMES ONLY — never the matched
# content and never the patterns (CI logs are public).

set -euo pipefail

list="${1:-${LEAK_BLOCKLIST_FILE:-$HOME/.claude/leak-blocklist.txt}}"

if [[ ! -f "$list" ]]; then
  echo "leak-check: no blocklist at $list — skipping (create it: one regex per line)." >&2
  exit 0
fi

# git grep exits 0 on a match, 1 on no match, and anything else (2 for a bad
# regex, 128 outside a work tree) on an error. Only 1 is clean: an error used
# to fall through to "clean", so a typo in the blocklist silently disarmed the
# guard. Its stderr stays suppressed — a bad-regex message can echo a pattern.
#
# - `:(top)`: without it git grep searches only below the current directory,
#   so a run from a subdirectory read as "clean".
# - no `-I`: binary files (or files marked binary in .gitattributes) are
#   scanned too; only file names are ever printed, so that leaks nothing.
# - CRs are stripped from the blocklist first: a pattern ending in CR (a list
#   saved on Windows, or a pasted secret) would otherwise match nothing.
# - Blank lines are dropped (an empty pattern matches every file), and a
#   blocklist with no pattern left is an error: matching nothing is not clean.
pats=$(mktemp) || { echo "leak-check: mktemp failed" >&2; exit 2; }
trap 'rm -f "$pats"' EXIT
tr -d '\r' < "$list" | grep -v '^[[:space:]]*$' > "$pats" || true
if [[ ! -s "$pats" ]]; then
  echo "leak-check: the blocklist at $list has no patterns — nothing was checked, not a clean result." >&2
  exit 2
fi
# Which repo, and how much of it. A search that ran and found nothing reads
# exactly like a clean tree, so every run says what it covered, and the two
# ways of covering less than intended fail instead of passing:
# - the wrong repo: run from another project's folder, the search really runs,
#   really finds nothing, and used to say "clean". The scanned repo must be the
#   one this script lives in, unless LEAK_CHECK_REPO names it on purpose (the
#   fixtures do; so can a deliberate run against another project). A script
#   outside any repo (a copied mutant, an unpacked archive) has nothing to
#   compare with, so it needs LEAK_CHECK_REPO too.
# - zero tracked files: a repo with nothing added used to say "clean".
# The count is of tracked paths, NUL-counted so a file name with a newline
# cannot skew it, and every one of them is searched (below). The pattern count
# is printed, never the patterns: that tells a public CI log how many private
# strings exist and when that number changes. Considered and accepted, because
# a run that cannot say it checked zero patterns is the failure this prevents.
# The script's own path comes from BASH_SOURCE, not $0: `bash leak-check.sh`
# found on PATH leaves $0 a bare name, whose dirname is the cwd, so the
# wrong-repo comparison would compare the cwd's repo with itself.
toplevel() { # print the canonical top of the work tree holding $1, or fail
  local t
  t=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null) && [[ -n "$t" ]] && (cd "$t" && pwd -P)
}
if ! root=$(toplevel .); then
  echo "leak-check: $(pwd) is not inside a git work tree, so nothing was checked — not a clean result." >&2
  exit 2
fi
if [[ -n "${LEAK_CHECK_REPO:-}" ]]; then
  if ! want=$(toplevel "$LEAK_CHECK_REPO"); then
    echo "leak-check: LEAK_CHECK_REPO=$LEAK_CHECK_REPO is not inside a git work tree, so nothing was checked — not a clean result." >&2
    exit 2
  fi
elif ! want=$(toplevel "$(dirname "${BASH_SOURCE[0]}")"); then
  echo "leak-check: this script is not inside a git work tree, so it cannot tell which repo it should scan — nothing was checked. Set LEAK_CHECK_REPO to the repo to scan." >&2
  exit 2
fi
if [[ "$root" != "$want" ]]; then
  echo "leak-check: the current directory is in $root, but the repo to scan is $want — nothing was checked, not a clean result. Run from $want, or set LEAK_CHECK_REPO to scan $root on purpose." >&2
  exit 2
fi
nfiles=$(git -C "$root" ls-files -z | tr -cd '\0' | wc -c | tr -d ' ')
npats=$(wc -l < "$pats" | tr -d ' ')
if [[ "$nfiles" -eq 0 ]]; then
  echo "leak-check: $root has no tracked files, so nothing was checked — not a clean result." >&2
  exit 2
fi
echo "leak-check: scanning $nfiles tracked files in $root against $npats patterns"

# Two passes, so the set searched is the set counted. git grep on the work
# tree reads only the files present there: a tracked file deleted locally, or
# left out by a sparse checkout, was counted but never read, though its
# committed content is exactly what would leak. --cached reads every index
# entry; the work-tree pass adds edits not yet staged, which `git commit -a`
# would carry. A hit in either blocks; an error in either fails.
rc=0; wrc=0
files=$(git -C "$root" grep --cached -liE -f "$pats" -- ':(top)' 2>/dev/null) || rc=$?
wfiles=$(git -C "$root" grep -liE -f "$pats" -- ':(top)' 2>/dev/null) || wrc=$?
if [[ $rc -le 1 && $wrc -gt 1 ]]; then rc=$wrc; fi
if [[ $rc -eq 1 && $wrc -eq 0 ]]; then rc=0; fi
files=$(printf '%s\n%s\n' "$files" "$wfiles" | grep -v '^$' | sort -u || true)

# A match with no file name to show is not a result either way.
if [[ $rc -eq 0 && -z "$files" ]]; then rc=3; fi

case $rc in
  0)
    echo "leak-check: BLOCKED content found in:" >&2
    echo "$files" >&2
    echo "leak-check: (matches not shown on purpose — run 'git grep -iE -f <blocklist>' locally to see them)" >&2
    exit 1
    ;;
  1)
    echo "leak-check: clean ($nfiles files, $npats patterns)"
    ;;
  *)
    echo "leak-check: git grep failed (exit $rc), so nothing was checked — not a clean result. Check the blocklist (empty? a bad regex?) and that this runs inside a git work tree (error text suppressed: it can echo a pattern)." >&2
    exit 2
    ;;
esac
