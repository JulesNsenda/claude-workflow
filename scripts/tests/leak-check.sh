#!/usr/bin/env bash
#
# leak-check.sh fixtures — every outcome of scripts/leak-check.sh, each
# asserting its own message and exit code. The guard once reported "clean"
# whenever git grep itself failed (a bad regex in the blocklist, or not a
# work tree), and whenever it searched less than intended (another repo, or
# one with no tracked files), so the error cases are the point.
# LEAK_CHECK=<file> tests another copy of the script — that is how a mutant
# is checked.
#
# The script lives in this repo, not in the fixture repo, so every case names
# the repo to scan with LEAK_CHECK_REPO, as a deliberate run elsewhere would;
# the wrong-repo cases are the ones that change or drop it.
#
# Usage, from anywhere:  bash scripts/tests/leak-check.sh

set -u

root=$(cd "$(dirname "$0")/../.." && pwd) || { echo "leak-check fixtures: cannot find the repo root" >&2; exit 2; }
script=${LEAK_CHECK:-$root/scripts/leak-check.sh}
F=$(mktemp -d) || { echo "leak-check fixtures: mktemp failed" >&2; exit 2; }
trap 'rm -rf "$F"' EXIT
# The fixture repo must not inherit the caller's git state (a hook exports
# GIT_DIR / GIT_INDEX_FILE) or global config (hooks, templates, signing).
for v in $(compgen -e); do case $v in GIT_*) unset "$v" ;; esac; done
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
# Stop git discovery at the temp dir. Git still looks AT the ceiling itself,
# so the "outside any work tree" case runs one level below it, in $F/out.
export GIT_CEILING_DIRECTORIES="$F"

pass=0; fail=0
# expect NAME WANT_RC WANT_TEXT [UNWANTED_TEXT] — runs the guard in $cwd
expect() {
  local out rc=0
  out=$(cd "$cwd" && bash "$script" "$list" 2>&1) || rc=$?
  if [ "$rc" -ne "$2" ]; then echo "FAIL $1: exit $rc, want $2: $out"; fail=$((fail + 1)); return; fi
  case $out in *"$3"*) ;; *) echo "FAIL $1: message not found: $3: $out"; fail=$((fail + 1)); return ;; esac
  if [ -n "${4:-}" ]; then
    case $out in *"$4"*) echo "FAIL $1: output leaks: $4"; fail=$((fail + 1)); return ;; esac
  fi
  echo "ok   $1"; pass=$((pass + 1))
}

repo="$F/repo"; mkdir -p "$repo"
mkdir -p "$repo/sub" "$F/out"
(cd "$repo" && git init -q && printf 'nothing to see\n' > public.txt \
  && printf 'the token is S3CRET-VALUE-42\n' > leaky.txt \
  && printf 'deep\n' > sub/inner.txt \
  && printf 'blob \000 BINARY-SECRET-7\n' > blob.bin \
  && printf 'blob.bin binary\n' > .gitattributes && git add -A)
list="$F/blocklist.txt"
export LEAK_CHECK_REPO="$repo"

# a clean run says what it covered: 5 tracked files (public.txt, leaky.txt,
# sub/inner.txt, blob.bin, .gitattributes) and both patterns
cwd=$repo
printf 'no-such-string-[0-9]{50}\nno-such-either-[0-9]{50}\n' > "$list"
expect clean 0 "leak-check: clean (5 files, 2 patterns)"
expect clean-names-its-scope 0 "scanning 5 tracked files in $(cd "$repo" && pwd -P) against 2 patterns"

printf 'S3CRET-VALUE-[0-9]+\n' > "$list"
expect blocked 1 "leaky.txt" "S3CRET-VALUE-42"

# from a subdirectory the whole repo is still scanned
cwd=$repo/sub
expect blocked-from-subdirectory 1 "leaky.txt" "S3CRET-VALUE-42"
cwd=$repo

# a binary file (NUL byte, and marked binary) is scanned too
printf 'BINARY-SECRET-[0-9]\n' > "$list"
expect blocked-binary 1 "blob.bin" "BINARY-SECRET-7"

# a CRLF blocklist still matches (a CR would otherwise end every pattern)
printf 'no-such-string-[0-9]{50}\r\nS3CRET-VALUE-[0-9]+\r\n' > "$list"
expect blocked-crlf-blocklist 1 "leaky.txt" "S3CRET-VALUE-42"

# an empty or blank-only blocklist is an error, never "clean"
: > "$list"
expect empty-blocklist 2 "has no patterns"
printf '\n  \r\n' > "$list"
expect blank-only-blocklist 2 "has no patterns"

# a bad regex is an error, never "clean", and the pattern is not echoed
printf '(unclosed-XYZZY\n' > "$list"
expect bad-regex 2 "git grep failed" "XYZZY"

# outside any work tree is an error, never "clean"
cwd=$F/out
printf 'anything\n' > "$list"
expect not-a-work-tree 2 "is not inside a git work tree, so nothing was checked"

# run from another repo's folder, the search would really run and really find
# nothing: the sneakiest false "clean". It is an error naming both repos.
other="$F/other"; mkdir -p "$other"
(cd "$other" && git init -q && printf 'harmless\n' > a.txt && git add -A)
cwd=$other
printf 'S3CRET-VALUE-[0-9]+\n' > "$list"
expect wrong-repo 2 "but the repo to scan is $(cd "$repo" && pwd -P) — nothing was checked"

# LEAK_CHECK_REPO naming no work tree is an error, not a fallback to the cwd
LEAK_CHECK_REPO="$F/out" expect bad-leak-check-repo 2 "LEAK_CHECK_REPO=$F/out is not inside a git work tree"

# a script outside any repo, with no LEAK_CHECK_REPO, cannot know which repo
# it should scan: an error, never a scan of whatever the cwd is
cp "$script" "$F/out/copy.sh"
script="$F/out/copy.sh" LEAK_CHECK_REPO='' expect script-outside-repo 2 "cannot tell which repo it should scan"

# naming the repo by a subdirectory still names that repo
cwd=$repo
LEAK_CHECK_REPO="$repo/sub" expect leak-check-repo-subdirectory 1 "leaky.txt" "S3CRET-VALUE-42"

# a repo with nothing tracked has nothing to check: an error, not "clean"
empty="$F/empty"; mkdir -p "$empty"
(cd "$empty" && git init -q && printf 'untracked S3CRET-VALUE-1\n' > loose.txt)
cwd=$empty
LEAK_CHECK_REPO="$empty" expect no-tracked-files 2 "has no tracked files, so nothing was checked"

# git grep exiting 0 (a match) with no file name to show is an error: it is
# neither a block anyone could act on nor "clean". A git on PATH that passes
# everything through except grep, which "matches" silently, stands in for it.
mkdir -p "$F/bin"
# shellcheck disable=SC2016 # $a and $@ belong to the generated script, not this one
printf '#!/usr/bin/env bash\nfor a; do [ "$a" = grep ] && exit 0; done\nexec %q "$@"\n' "$(command -v git)" > "$F/bin/git"
chmod +x "$F/bin/git"
cwd=$repo
printf 'S3CRET-VALUE-[0-9]+\n' > "$list"
PATH="$F/bin:$PATH" expect match-without-names 2 "git grep failed (exit 3)"

# no blocklist at all is an explicit, announced skip
cwd=$repo
list="$F/absent.txt"
expect no-blocklist 0 "no blocklist at"

echo "leak-check fixtures: $pass passed, $fail failed"
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
