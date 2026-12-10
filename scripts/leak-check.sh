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
rc=0
files=$(git grep -liE -f "$pats" -- ':(top)' 2>/dev/null) || rc=$?

case $rc in
  0)
    echo "leak-check: BLOCKED content found in:" >&2
    echo "$files" >&2
    echo "leak-check: (matches not shown on purpose — run 'git grep -iE -f <blocklist>' locally to see them)" >&2
    exit 1
    ;;
  1)
    echo "leak-check: clean"
    ;;
  *)
    echo "leak-check: git grep failed (exit $rc), so nothing was checked — not a clean result. Check the blocklist (empty? a bad regex?) and that this runs inside a git work tree (error text suppressed: it can echo a pattern)." >&2
    exit 2
    ;;
esac
