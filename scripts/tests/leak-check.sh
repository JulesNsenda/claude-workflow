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

# the case the wrong-repo guard exists for, as CI and a normal run invoke it:
# the script inside its repo, no LEAK_CHECK_REPO, run from another repo's
# folder. The copy is untracked, so the counts above are unchanged.
mkdir -p "$repo/tools" && cp "$script" "$repo/tools/leak-check.sh"
cwd=$other
script="$repo/tools/leak-check.sh" LEAK_CHECK_REPO='' expect wrong-repo-default 2 "but the repo to scan is $(cd "$repo" && pwd -P) — nothing was checked"

# the same, with the script found on PATH by its bare name: $0 is then just
# "leak-check.sh", so the script's own location must come from BASH_SOURCE
PATH="$repo/tools:$PATH" script=leak-check.sh LEAK_CHECK_REPO='' expect wrong-repo-via-path 2 "but the repo to scan is $(cd "$repo" && pwd -P) — nothing was checked"

# every counted file is searched: one deleted from the work tree, one left out
# by a sparse checkout, and an edit not yet staged are each still caught
wt="$F/wt"; mkdir -p "$wt"
(cd "$wt" && git init -q && mkdir a b && printf 'harmless\n' > a/x \
  && printf 'S3CRET-VALUE-9\n' > b/y && printf 'S3CRET-VALUE-8\n' > gone.txt \
  && printf 'harmless\n' > edited.txt && git add -A \
  && git -c user.name=t -c user.email=t@t.invalid commit -qm init && rm gone.txt)
cwd=$wt
LEAK_CHECK_REPO="$wt" expect deleted-from-work-tree 1 "gone.txt" "S3CRET-VALUE-8"
(cd "$wt" && git sparse-checkout set a >/dev/null 2>&1)
if [ -e "$wt/b/y" ]; then echo "FAIL sparse-checkout: fixture setup did not leave b/y out"; fail=$((fail + 1)); fi
LEAK_CHECK_REPO="$wt" expect sparse-checkout 1 "b/y" "S3CRET-VALUE-9"
(cd "$wt" && git sparse-checkout disable >/dev/null 2>&1 && git rm -q --cached gone.txt b/y && rm -f b/y \
  && printf 'now S3CRET-VALUE-7\n' > edited.txt)
LEAK_CHECK_REPO="$wt" expect unstaged-edit 1 "edited.txt" "S3CRET-VALUE-7"

# a repo with nothing tracked has nothing to check: an error, not "clean"
empty="$F/empty"; mkdir -p "$empty"
(cd "$empty" && git init -q && printf 'untracked S3CRET-VALUE-1\n' > loose.txt)
cwd=$empty
LEAK_CHECK_REPO="$empty" expect no-tracked-files 2 "has no tracked files, so nothing was checked"

# Two outcomes real git cannot be made to produce on demand, played by a git
# on PATH that passes everything through except grep. FAKE_GREP=silent: every
# grep "matches" with no file name, which is neither a block anyone could act
# on nor "clean". FAKE_GREP=worktree-error: the work-tree pass fails while the
# index pass runs for real, and one failed pass must fail the run.
mkdir -p "$F/bin"
# shellcheck disable=SC2016 # $a, $c and $@ belong to the generated script, not this one
printf '#!/usr/bin/env bash\ng=0; c=0\nfor a; do [ "$a" = grep ] && g=1; [ "$a" = --cached ] && c=1; done\nif [ $g = 1 ]; then\n  [ "$FAKE_GREP" = silent ] && exit 0\n  [ "$FAKE_GREP" = worktree-error ] && [ $c = 0 ] && exit 2\nfi\nexec %q "$@"\n' "$(command -v git)" > "$F/bin/git"
chmod +x "$F/bin/git"
cwd=$repo
printf 'S3CRET-VALUE-[0-9]+\n' > "$list"
FAKE_GREP=silent PATH="$F/bin:$PATH" expect match-without-names 2 "git grep failed (exit 3)"
printf 'no-such-string-[0-9]{50}\n' > "$list"
FAKE_GREP=worktree-error PATH="$F/bin:$PATH" expect worktree-pass-error 2 "git grep failed (exit 2)"

# no blocklist at all is an explicit, announced skip
cwd=$repo
list="$F/absent.txt"
expect no-blocklist 0 "no blocklist at"

echo "leak-check fixtures: $pass passed, $fail failed"
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
