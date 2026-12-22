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
# the wrong-repo cases are the ones that change or drop it. The cases that test
# the script-side lookup (which repo the script lives in) set LEAK_CHECK_REPO=''
# and run the untracked copy at $repo/tools/leak-check.sh.
#
# The repo-identity cases each carry a label measured, not argued: "new" fails
# on the script as of commit 883f6bd (the base of this work, before the identity
# checks), "regression" passes on it, followed by every mutant of
# scripts/leak-check.sh that fails the case. A mutant that lets a hook commit
# through is undone by hook_case, so it does not drag later cases down with it.
# The mutants (each deletes or weakens one guard; "(msg)" marks one that leaves
# the exit code alone and is caught only by a case's message or output assertion):
#   M1  env clear removed                 M30 grep passes pin neither LANGUAGE=C
#   M2  default compare on toplevels          nor LC_MESSAGES=C
#   M3  logical cd on the common dir:     M30a ... LANGUAGE=C pin only gone
#       `..` resolves against a           M32 (msg) refusals print the raw exit code
#       symlinked dir's parent            M33 env refusal before the no-blocklist skip
#   M4  GIT_NO_REPLACE_OBJECTS not set    M36 no regular-file check of the hook index
#   M5  prefix compare of common dirs     M37 a failed object-dir lookup ignored
#   M6  no pass over GIT_INDEX_FILE       M38 the raw $GIT_INDEX_FILE, not --git-path
#   M7a no env-vs-discovery check         M39 trace2 targets not switched off
#   M7b ... git dir half only gone        M40 LC_ALL=C pinned (non-ASCII case folds)
#   M7c (msg) ... common dir half only    M42 (msg) a failed ls-files falls through to
#       gone (the wrong-repo refusal          the "no tracked files" refusal
#       below still stops the run)        M43 a match naming no file reported as
#   M7d ... work tree half only gone          BLOCKED with no names (exit 1)
#   M9  no exact-tree check for           M44 no relative-index refusal below the top
#       LEAK_CHECK_REPO                   M45 a drive letter or UNC path absolute
#   M10 no `unset CDPATH`                     everywhere, not only under msys/cygwin
#   M11 (msg) a failed lookup read as     M46 no newline refusal
#       success (a later refusal still    M47 every GIT_WORK_TREE refused
#       stops the run)                    M48 LEAK_CHECK_REPO compared on tops only
#   M12 clear driven by `compgen -e`      M49 core.fsmonitor not overridden (the
#   M13 no $PWD join of the hook index        shared git command of all passes)
#   M15 (msg) the hook pass's own         M50 (msg) --full-name dropped (the shared
#       refusal removed: the merge below      grep arguments of all three passes)
#       still refuses, with the generic
#       message
#   M16 env lookup failure ignored
#   M18 a pass's stderr never an error
#   M21 string compare instead of -ef
#   M22 transport variables cleared too
#   M25 hook pass without GIT_OBJECT_DIRECTORY
#   M25b hook pass without the alternates
#   M27 any stderr is an error (even a hit's)
#   M53 (msg) BLOCKED heading reworded; M54 (msg) the "matches not shown" line
#   reworded; M55 (msg) a mktemp failure reported without its message
#   M56 BASH_SOURCE's own directory used, symlinks not resolved; M57 (msg) no
#   64-hop cap (the suite's timeout stops it); M58 (msg) no stdin check;
#   M59 (msg) an unreadable link not refused; M60 a relative link target
#   joined to the cwd, not to the link's directory; M61 (msg) the regular-file
#   test dropped; M62 (msg) a newline in a link target not refused; M63 (msg) the
#   same, in the path the script was run by
#   M64 (verdict) the BOM not stripped; M64b (verdict) stripped from line 1
#   only, once; M65 (msg) no HOME check; M66 (msg) no INT/TERM/HUP trap; M67
#   (msg) the blocklist pipeline's status not checked. The EXIT trap's disarm of
#   the signal trap has no mutant: a signal inside the EXIT path is a race no
#   fixture can hit reliably.
#   M68 (verdict) matching names not counted; M69 (verdict) no symlink-target
#   loop; M70 (verdict) the work-tree target not read; M71 (verdict) no
#   names/links pass over the caller's index; M72 (msg) a names/links failure
#   ignored; M73 (leak) a link whose own name matches printed by name; M74
#   (leak) the content list not filtered by name; M75 (verdict) names not split
#   into components for the count; M76 (leak) a link name matched as a whole
#   path only; M77 (verdict) no type-change pass; M78 (leak) a link path with a
#   control character printed raw; M79 (leak) the content list's names checked
#   in git's quoted form; M80 (verdict) a link checked out as a plain file
#   (core.symlinks=false) not read
#   M28 relative common dir not resolved from the directory git ran in
#   M29 a hit beside a non-warning stderr line becomes an error
# Retired, with the code they mutated: M8 (the cwd-git-dir vs top check) and M34
# (the failed lookup of the work tree's repo), with the second discovery from the
# top: the passes run from the cwd now; M20 (the shape check of rev-parse
# --path-format output); M23 and M24 (the hook pass in a locating-env subshell);
# M26 (the `read` loop of ids); M31 (the ordering of that subshell and the env
# lookup); M35 (the LC_ALL split of the grep pass); M49b-d, M51 and M52 (one
# per copy of the fsmonitor flag and of --full-name, now one shared spelling
# each, under M49 and M50). The skip of the hook pass when its index is the real
# one (a plain commit) has no mutant: it changes no outcome, only the time. M3
# and M13 are live: M3 because
# ids needs `cd -P` for the relative common dir, M13 because the passes run with
# GIT_DIR cleared, where git resolves a relative index from the top and the hook
# resolved it from the cwd. M14 and M19 were renumbered as M25 and M33; M17 was
# never assigned (the numbers skip it, nothing is missing).
# Cases labelled "none" have no mutant above that they fail: the odd-path cases (a
# `|`, a trailing space, a newline in the repo path) pin what a field join or a
# line-wise read of ids would break, since ids takes each rev-parse output whole;
# trace2-config-blocked and fsmonitor-stderr-blocked pin that a hit still blocks
# under the quiet trace config and under a noisy fsmonitor hook (their clean twins
# carry the mutants); core-worktree-elsewhere pins the outcome of scanning a repo
# whose core.worktree names another tree, the case the deleted second discovery
# (M8, M34) used to refuse.
#
# Usage, from anywhere:  bash scripts/tests/leak-check.sh

set -u

root=$(cd "$(dirname "$0")/../.." && pwd) || { echo "leak-check fixtures: cannot find the repo root" >&2; exit 2; }
script=${LEAK_CHECK:-$root/scripts/leak-check.sh}
F=$(mktemp -d) || { echo "leak-check fixtures: mktemp failed" >&2; exit 2; }
trap 'rm -rf "$F"' EXIT
# The fixture repo must not inherit the caller's git state (a hook exports
# GIT_DIR / GIT_INDEX_FILE) or global config (hooks, templates, signing).
for v in ${!GIT_@}; do unset "$v"; done
unset CDPATH
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
# Stop git discovery at the temp dir. Git still looks AT the ceiling itself,
# so the "outside any work tree" case runs one level below it, in $F/out.
export GIT_CEILING_DIRECTORIES="$F"

pass=0; fail=0
runner=() # a command to run the guard under (the bind-mount case), empty otherwise
# expect NAME WANT_RC WANT_TEXT [UNWANTED_TEXT] — runs the guard in $cwd.
# With `exact=1` WANT_TEXT must be a whole line of the output, not a substring
# (a name printed as ../x.txt would otherwise pass for x.txt).
expect() {
  local out rc=0
  out=$(cd "$cwd" && "${runner[@]+"${runner[@]}"}" bash "$script" "$list" 2>&1) || rc=$?
  if [ "$rc" -ne "$2" ]; then echo "FAIL $1: exit $rc, want $2: $out"; fail=$((fail + 1)); return; fi
  if [ -n "${exact:-}" ]; then
    grep -qxF -- "$3" <<<"$out" || { echo "FAIL $1: no line is exactly: $3: $out"; fail=$((fail + 1)); return; }
  else
    case $out in *"$3"*) ;; *) echo "FAIL $1: message not found: $3: $out"; fail=$((fail + 1)); return ;; esac
  fi
  if [ -n "${4:-}" ]; then
    case $out in *"$4"*) echo "FAIL $1: output leaks: $4"; fail=$((fail + 1)); return ;; esac
  fi
  echo "ok   $1"; pass=$((pass + 1))
}

# at DIR: the next case runs in DIR with the usual blocklist, set here rather
# than inherited from whatever case came before
at() { cwd=$1; list="$F/blocklist.txt"; printf 'S3CRET-VALUE-[0-9]+\n' > "$list"; }
skip=0
skipped() { echo "skip $1: $2"; skip=$((skip + 1)); }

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
# the BLOCKED wording itself: what a human and CI read on a hit
# [blocked-heading — regression: holds on 883f6bd; mutants that fail it: M53]
expect blocked-heading 1 "leak-check: BLOCKED content found in:" "S3CRET-VALUE-42"
# [blocked-no-matches-shown — regression: holds on 883f6bd; mutants that fail it: M54]
expect blocked-no-matches-shown 1 "(matches not shown on purpose" "S3CRET-VALUE-42"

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

# The script reached through a symlink (a hook, a PATH entry) names the repo of
# its target, not of the link: the links live outside every repo, in $F/links.
mkdir -p "$F/links"
ln -s "$repo/tools/leak-check.sh" "$F/links/lc.sh"
ln -s lc.sh "$F/links/lc2.sh"
cwd=$repo
# [symlink-outside-repo — new: fails on 883f6bd (it looks beside the link); mutants that fail it: M56]
script="$F/links/lc.sh" LEAK_CHECK_REPO='' expect symlink-outside-repo 1 "leaky.txt" "S3CRET-VALUE-42"
cwd=$other
# [symlink-relative-chain-names-target-repo — new: fails on 883f6bd; mutants that fail it: M56, M60]
script="$F/links/lc2.sh" LEAK_CHECK_REPO='' expect symlink-relative-chain-names-target-repo 2 "but the repo to scan is $(cd "$repo" && pwd -P) — nothing was checked"
# A fake readlink: "self" answers with the link itself (a loop no OS would run,
# so the only way to reach the 64-hop cap), "fail" answers nothing.
mkdir -p "$F/rl"
cat > "$F/rl/readlink" <<'RL'
#!/bin/sh
# called as: readlink -- PATH
[ "$FAKE_READLINK" = self ] && { printf '%s\n' "$2"; exit 0; }
exit 1
RL
chmod +x "$F/rl/readlink"
cwd=$repo
# [symlink-hop-cap — new: fails on 883f6bd; mutants that fail it: M56, M57]
runner=(timeout 60)
FAKE_READLINK=self PATH="$F/rl:$PATH" script="$F/links/lc.sh" LEAK_CHECK_REPO='' \
  expect symlink-hop-cap 2 "more than 64 symlinks lead to this script" "S3CRET-VALUE-42"
runner=()
# [symlink-unreadable — new: fails on 883f6bd; mutants that fail it: M56, M59]
FAKE_READLINK=fail PATH="$F/rl:$PATH" script="$F/links/lc.sh" LEAK_CHECK_REPO='' \
  expect symlink-unreadable 2 "cannot read the symlink $F/links/lc.sh" "S3CRET-VALUE-42"
# Fed on stdin there is no file at all: its own refusal, not a bash error.
# [stdin-refused — new: fails on 883f6bd (exit 1, unbound variable); mutants that fail it: M58]
# shellcheck disable=SC2016 # $1/$2 are the inner sh's arguments
runner=(sh -c 'shift; exec bash -s "$2" < "$1"' x)
LEAK_CHECK_REPO='' expect stdin-refused 2 "cannot find this script's own file" "S3CRET-VALUE-42"
runner=()
# Run from a pipe (process substitution): a name, but no regular file.
# [non-regular-file-refused — new: fails on 883f6bd; mutants that fail it: M58, M61]
# shellcheck disable=SC2016 # $1/$2 are the inner bash's arguments
runner=(bash -c 'shift; exec bash <(cat "$1") "$2"' x)
LEAK_CHECK_REPO='' expect non-regular-file-refused 2 "cannot find this script's own file" "S3CRET-VALUE-42"
runner=()
# A link target ending in a newline names another file than the one run.
# [symlink-target-newline — new: fails on 883f6bd; mutants that fail it: M56, M62]
cp "$repo/tools/leak-check.sh" "$F/links/nl-target"
mv "$F/links/nl-target" "$F/links/lc"$'\n'
ln -s "$F/links/lc"$'\n' "$F/links/to-nl.sh"
script="$F/links/to-nl.sh" LEAK_CHECK_REPO='' expect symlink-target-newline 2 "a newline in the path to this script" "S3CRET-VALUE-42"
# [script-path-newline — new: fails on 883f6bd; mutants that fail it: M63]
script="$F/links/lc"$'\n' LEAK_CHECK_REPO='' expect script-path-newline 2 "a newline in the path to this script" "S3CRET-VALUE-42"

# --- which repo is "this repo": identity by git common dir, in a clean git env ---
# Every case below carries a measured label (see the header).
canon() { (cd -P -- "$1" && pwd -P); }
repoc=$(canon "$repo")
tool="$repo/tools/leak-check.sh"
secret=S3CRET-VALUE-42

# The caller's git env is ignored, and refused when it disagrees with what
# discovery finds from the cwd. GIT_DIR + GIT_WORK_TREE naming another repo.
# [git-dir-and-work-tree-of-other — new: fails on 883f6bd; mutants that fail it: M1, M7a, M16]
at "$repo"
GIT_DIR="$other/.git" GIT_WORK_TREE="$other" expect git-dir-and-work-tree-of-other 2 \
  "the git environment (GIT_DIR / GIT_WORK_TREE / GIT_COMMON_DIR) selects $(canon "$other")/.git" "$secret"

# GIT_DIR naming no repo at all is refused with its own message.
# [git-dir-names-nothing — new: fails on 883f6bd; mutants that fail it: M11, M16]
at "$repo"
GIT_DIR="$F/none" expect git-dir-names-nothing 2 "names no repo from" "$secret"

# ... but only after the blocklist checks: an absent blocklist is still the
# announced skip, whatever the environment says.
# [no-blocklist-with-bad-git-dir — regression: holds on 883f6bd; mutants that fail it: M33]
at "$repo"
list="$F/absent.txt" GIT_DIR="$F/none" expect no-blocklist-with-bad-git-dir 0 "no blocklist at"

# One pin for the `${!GIT_@}` choice: a bash built without progcomp has no
# `compgen`, and an exported function of that name makes it a no-op, so a clear
# driven by `compgen -e` would silently keep every variable. The threat is the
# declared residual (whoever sets the environment controls the run), so this is a
# pin of the choice, not of a false clean the shipped script ever had.
at "$repo"
# shellcheck disable=SC2317,SC2329 # run by the guard under test, which imports the exported function (SC2317 on older shellcheck, SC2329 on newer)
compgen() { :; }; export -f compgen
# [compgen-shadowed-clear — new: fails on 883f6bd; mutants that fail it: M1, M12]
GIT_LITERAL_PATHSPECS=1 expect compgen-shadowed-clear 1 "leaky.txt" "$secret"
unset -f compgen

# A hand-exported relative GIT_DIR (`git --git-dir=.git` style) agrees with
# discovery, so it is ignored and the run proceeds.
# [git-dir-relative — new: fails on 883f6bd; mutants that fail it: M1, M16, M28]
at "$repo"
GIT_DIR=.git script=$tool LEAK_CHECK_REPO='' expect git-dir-relative 1 "leaky.txt" "$secret"

# GIT_DIR of the cwd's repo, script in another: still the wrong-repo refusal.
# [git-dir-of-cwd-repo-script-elsewhere — new: fails on 883f6bd; mutants that fail it: M1, M16, M28]
at "$other"
GIT_DIR="$other/.git" script=$tool LEAK_CHECK_REPO='' expect git-dir-of-cwd-repo-script-elsewhere 2 \
  "but the repo to scan is $repoc — nothing was checked" "$secret"

# GIT_COMMON_DIR naming $repo's, from $other: the git dir is unchanged by it
# (measured, git 2.43.0), so the refusal compares the common dir as well.
# [git-common-dir-of-other — new: fails on 883f6bd; mutants that fail it: M1, M7a, M7c, M16, M28]
at "$other"
GIT_COMMON_DIR="$repo/.git" script=$tool LEAK_CHECK_REPO='' expect git-common-dir-of-other 2 \
  "(common dir $repoc/.git, work tree $(canon "$other")), but the current directory belongs to $(canon "$other")/.git" "$secret"

# `git --literal-pathspecs commit` puts this in every hook: ':(top)' becomes a
# file name and nothing is searched.
# [literal-pathspecs — new: fails on 883f6bd; mutants that fail it: M1]
at "$repo"
GIT_LITERAL_PATHSPECS=1 expect literal-pathspecs 1 "leaky.txt" "$secret"

# A GIT_INDEX_FILE holding fewer paths than the repo's must not narrow the scan:
# the count and the passes read the real index; the narrow one is only read by
# the extra pass, which finds nothing in it.
# [git-index-file-narrow — new: fails on 883f6bd; mutants that fail it: M1]
(cd "$repo" && GIT_INDEX_FILE="$F/narrow.idx" git update-index --add public.txt)
at "$repo"
GIT_INDEX_FILE="$F/narrow.idx" expect git-index-file-narrow 1 "scanning 5 tracked files in $repoc against" "$secret"

# An index file git cannot read is an error with its own message, not the
# blocklist's and not "clean".
printf 'not an index\n' > "$F/notindex"
# [hook-index-unreadable — new: fails on 883f6bd; mutants that fail it: M1, M6, M15]
at "$repo"
GIT_INDEX_FILE="$F/notindex" expect hook-index-unreadable 2 "over the index named by GIT_INDEX_FILE failed" "$secret"

# An index entry whose blob is gone: git grep prints "unable to read" and exits
# 1, "no match" (measured, git 2.43.0). A pass that exited 1 with a line on
# stderr that is not a warning is an error, and the message gives the exit git
# really gave.
mb="$F/mb"; mkdir -p "$mb"
(cd "$mb" && git init -q && printf 'harmless\n' > public.txt && git add -A \
  && git -c user.name=t -c user.email=t@t.invalid commit -qm init \
  && printf 'the token is S3CRET-VALUE-9\n' > gone.txt && git add gone.txt)
gone=$(git -C "$mb" rev-parse :gone.txt)
rm -f "$mb/gone.txt" "$mb/.git/objects/${gone:0:2}/${gone:2}"
at "$mb"
# [missing-blob — new: fails on 883f6bd; mutants that fail it: M18, M32]
LEAK_CHECK_REPO="$mb" expect missing-blob 2 "git grep failed (exit 1, with error output)" "S3CRET-VALUE-9"

# ... but a hit stands whatever else a pass printed: the same unreadable entry
# beside a file that matches still blocks (rc 0 is never turned into an error).
mh="$F/mh"; mkdir -p "$mh"
(cd "$mh" && git init -q && printf 'the token is S3CRET-VALUE-10\n' > leaky.txt && git add leaky.txt \
  && git -c user.name=t -c user.email=t@t.invalid commit -qm init \
  && printf 'other\n' > gone.txt && git add gone.txt)
gone=$(git -C "$mh" rev-parse :gone.txt)
rm -f "$mh/gone.txt" "$mh/.git/objects/${gone:0:2}/${gone:2}"
at "$mh"
# [hit-beside-unreadable-blob — regression: holds on 883f6bd; mutants that fail it: M27, M29]
LEAK_CHECK_REPO="$mh" expect hit-beside-unreadable-blob 1 "leaky.txt" "S3CRET-VALUE-10"

# git warnings are not errors: a deprecated config key prints "warning: …" on
# every pass (measured, git 2.43.0: core.fsyncObjectFiles, exit 1 on no match).
# A clean repo stays clean and a repo with a secret is still BLOCKED.
at "$repo"
printf 'no-such-string-[0-9]{50}\n' > "$list"
# [git-warning-clean — regression: holds on 883f6bd; mutants that fail it: M27]
GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.fsyncObjectFiles GIT_CONFIG_VALUE_0=true \
  expect git-warning-clean 0 "clean (5 files, 1 patterns)" "$secret"
at "$repo"
# [git-warning-blocked — regression: holds on 883f6bd; mutants that fail it: M27]
GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.fsyncObjectFiles GIT_CONFIG_VALUE_0=true \
  expect git-warning-blocked 1 "leaky.txt" "$secret"

# GIT_TRACE=1 makes git write to stderr on every command. The passes run
# without it, the hook pass too, so the verdict is the same as without.
at "$repo"
printf 'no-such-string-[0-9]{50}\n' > "$list"
# [git-trace-clean — new: fails on 883f6bd; mutants that fail it: M1]
GIT_TRACE=1 GIT_INDEX_FILE="$F/narrow.idx" expect git-trace-clean 0 "clean (5 files, 1 patterns)" "$secret"
at "$repo"
# [git-trace-blocked — new: fails on 883f6bd; mutants that fail it: M1]
GIT_TRACE=1 GIT_INDEX_FILE="$F/narrow.idx" expect git-trace-blocked 1 "leaky.txt" "$secret"

# A hook pass that exits 1 with a non-warning line on stderr (an index entry
# whose blob does not exist) is refused with the message that names GIT_INDEX_FILE
# and the exit git gave. $hk is built further down; the index is made there.

# Transport variables and GIT_CONFIG* survive the clear (a partial clone fetches
# missing blobs over them); the rest does not. A git on PATH records the
# environment of the greps it is run for, can fail a lookup of one directory, and
# can print its warnings in "another language" the way a localised git would.
mkdir -p "$F/bin"
sed "s|@GIT@|$(command -v git)|" > "$F/bin/git" <<'FAKE'
#!/bin/sh
# A POSIX sh script, not bash: bash prints "warning: setlocale: LC_ALL: cannot
# change locale" on stderr when it starts under a locale this machine lacks (the
# case the localisation cases give it when no real catalog can be built), and the
# pass would read that line as an error.
# One fake git for every case that needs git to misbehave, each by its own knob:
# FAKE_FAIL_DIR=<dir>: `git -C <dir> rev-parse ...` fails, as for a git that
# cannot find the repo there. FAKE_FAIL_OBJECTS=1: `git rev-parse --git-path
# objects` fails (the index lookup before it does not). FAKE_ENVDUMP=<file>:
# append the GIT_* environment of every grep. FAKE_L10N=1: every grep prints a
# warning, as "warning: x" when LANGUAGE=C or the effective message locale
# (LC_ALL, else LC_MESSAGES) is C or C.*, and as "Warnung: x" otherwise: the
# priority glibc's gettext gives LANGUAGE over LC_ALL and LC_MESSAGES unless that
# locale is C (a C.UTF-8 counts as C: measured with a real catalog, see
# localised-warning). FAKE_GREP=silent: every grep "matches" with no file name.
# FAKE_GREP=worktree-error: the work-tree grep (no --cached) fails with exit 2.
if [ "${FAKE_FAIL_OBJECTS:-}" = 1 ] && [ "$1" = rev-parse ] && [ "$2" = --git-path ] && [ "$3" = objects ]; then exit 128; fi
if [ -n "${FAKE_FAIL_DIR:-}" ] && [ "$1" = -C ] && [ "$2" = "$FAKE_FAIL_DIR" ] && [ "$3" = rev-parse ]; then exit 128; fi
g=0; c=0
for a; do
  [ "$a" = grep ] && g=1
  [ "$a" = --cached ] && c=1
done
if [ $g = 1 ]; then
  [ -n "${FAKE_ENVDUMP:-}" ] && env | grep '^GIT_' >> "$FAKE_ENVDUMP"
  if [ -n "${FAKE_L10N:-}" ]; then
    case ${LC_ALL:-${LC_MESSAGES:-}} in
      C|C.*) echo "warning: x" >&2 ;;
      *) if [ "${LANGUAGE:-}" = C ]; then echo "warning: x" >&2; else echo "Warnung: x" >&2; fi ;;
    esac
  fi
  [ "${FAKE_GREP:-}" = silent ] && exit 0
  [ "${FAKE_GREP:-}" = worktree-error ] && [ $c = 0 ] && exit 2
fi
exec @GIT@ "$@"
FAKE
chmod +x "$F/bin/git"
at "$repo"
rm -f "$F/env.dump"
kept='GIT_SSH_COMMAND=ssh-x GIT_ASKPASS=ap GIT_TERMINAL_PROMPT=0 GIT_HTTP_LOW_SPEED_LIMIT=1 GIT_SSL_CAINFO=/x GIT_PROXY_COMMAND=pc GIT_CONFIG_COUNT=0'
# shellcheck disable=SC2086 # $kept is a list of NAME=value words on purpose
(cd "$repo" && env $kept GIT_AUTHOR_NAME=zz GIT_EDITOR=ed FAKE_ENVDUMP="$F/env.dump" PATH="$F/bin:$PATH" \
  bash "$script" "$list" >/dev/null 2>&1)
miss=
for kv in $kept; do grep -qx "$kv" "$F/env.dump" 2>/dev/null || miss="$miss missing:$kv"; done
for v in GIT_AUTHOR_NAME GIT_EDITOR; do grep -q "^$v=" "$F/env.dump" 2>/dev/null && miss="$miss still-set:$v"; done
for kv in GIT_NO_REPLACE_OBJECTS=1 GIT_TRACE2=0 GIT_TRACE2_PERF=0 GIT_TRACE2_EVENT=0; do
  grep -qx "$kv" "$F/env.dump" 2>/dev/null || miss="$miss missing:$kv"
done
# [clear-keeps-transport-vars — new: fails on 883f6bd; mutants that fail it: M1, M4, M22, M39]
if [ -z "$miss" ]; then echo "ok   clear-keeps-transport-vars"; pass=$((pass + 1))
else echo "FAIL clear-keeps-transport-vars: $miss"; fail=$((fail + 1)); fi

# The grep passes run with the messages pinned to C, so "warning: " is the prefix
# tested. A caller in another locale must still see clean. Run against a real
# German catalog when this machine can build one (python3 writes a git.mo with
# "warning: " and "error: " translated, localedef builds de_DE.UTF-8 into a
# private LOCPATH, and `unshare -rm` binds the catalog over /usr/share/locale/de
# for the guard alone); the fake git above, which models glibc's rule, otherwise.
# Measured on git 2.43.0 with that setup: LC_ALL=de_DE.UTF-8 LANGUAGE=de prints
# "Warnung: ", the same under LC_MESSAGES=de_DE.UTF-8, and LC_ALL=C.utf8 LANGUAGE=de
# prints "warning: " (a C.* locale counts as C, so it shows nothing).
gt="$F/gt"; mkdir -p "$gt/mo/LC_MESSAGES" "$gt/loc"
cat > "$F/gtns.sh" <<'GTNS'
mount --bind "$1" /usr/share/locale/de || exit 97
shift
exec "$@"
GTNS
cat > "$gt/mkmo.py" <<'MKMO'
import struct, sys
cat = {"": "Content-Type: text/plain; charset=UTF-8\n", "warning: ": "Warnung: ", "error: ": "Fehler: "}
keys = sorted(cat)
ids = b''.join(k.encode()+b'\0' for k in keys); strs = b''.join(cat[k].encode()+b'\0' for k in keys)
n = len(keys); ko = 7*4; vo = ko + n*8; ido = vo + n*8; so = ido + len(ids)
kt=[]; o=0
for k in keys: kt += [len(k.encode()), ido+o]; o += len(k.encode())+1
vt=[]; o=0
for k in keys: vt += [len(cat[k].encode()), so+o]; o += len(cat[k].encode())+1
out = struct.pack('<7I', 0x950412de, 0, n, ko, vo, 0, 0) + struct.pack('<%dI'%len(kt), *kt) + struct.pack('<%dI'%len(vt), *vt) + ids + strs
open(sys.argv[1],'wb').write(out)
MKMO
gtrun=(unshare -rm bash "$F/gtns.sh" "$gt/mo" env -u LC_ALL -u LC_MESSAGES -u LANG LOCPATH="$gt/loc"
  GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.fsyncObjectFiles GIT_CONFIG_VALUE_0=true)
real_gettext=0
if [ -d /usr/share/locale/de ] && command -v python3 >/dev/null && command -v localedef >/dev/null \
  && python3 "$gt/mkmo.py" "$gt/mo/LC_MESSAGES/git.mo" 2>/dev/null \
  && localedef -i de_DE -f UTF-8 "$gt/loc/de_DE.UTF-8" 2>/dev/null; then
  # the setup must really translate, or the cases below would pass for nothing
  probe=$(cd "$repo" && "${gtrun[@]}" LC_ALL=de_DE.UTF-8 LANGUAGE=de git grep --cached -l zzz-no-match 2>&1 </dev/null)
  case $probe in Warnung:*) real_gettext=1 ;; esac
fi
at "$repo"
printf 'no-such-string-[0-9]{50}\n' > "$list"
if [ $real_gettext -eq 1 ]; then
  runner=("${gtrun[@]}" LC_MESSAGES=de_DE.UTF-8 LANGUAGE=de)
  # [localised-warning — regression: holds on 883f6bd; mutants that fail it: M27, M30]
  expect localised-warning 0 "clean (5 files, 1 patterns)" "$secret"
  # With LC_ALL set the message locale is the caller's, so only the LANGUAGE pin
  # keeps the messages English.
  runner=("${gtrun[@]}" LC_ALL=de_DE.UTF-8 LANGUAGE=de)
  # [localised-warning-lc-all — regression: holds on 883f6bd; mutants that fail it: M27, M30, M30a]
  expect localised-warning-lc-all 0 "clean (5 files, 1 patterns)" "$secret"
  runner=()
else
  # [localised-warning — regression: holds on 883f6bd; mutants that fail it: M27, M30]
  LC_MESSAGES=de_DE.UTF-8 LANGUAGE=de FAKE_L10N=1 PATH="$F/bin:$PATH" expect localised-warning 0 "clean (5 files, 1 patterns)" "$secret"
  # [localised-warning-lc-all — regression: holds on 883f6bd; mutants that fail it: M27, M30, M30a]
  LC_ALL=de_DE.UTF-8 LANGUAGE=de FAKE_L10N=1 PATH="$F/bin:$PATH" expect localised-warning-lc-all 0 "clean (5 files, 1 patterns)" "$secret"
  skipped localised-warning-real-gettext "no python3, localedef or unshare -rm here; the fake git ran instead"
fi

# Paths must survive being read back from git: a `|` in a directory name, one
# ending in a space and one holding a newline are legitimate repos and are scanned.
# [odd-path-we-ird — regression: holds on 883f6bd; mutants that fail it: none]
# [odd-path-trail- — regression: holds on 883f6bd; mutants that fail it: none]
# [odd-path-new-line — regression: holds on 883f6bd; mutants that fail it: none]
for odd in 'we|ird' 'trail ' $'new\nline'; do
  od="$F/$odd"; mkdir -p "$od"
  (cd "$od" && git init -q && printf 'the token is S3CRET-VALUE-11\n' > leaky.txt && git add -A)
  at "$od"
    LEAK_CHECK_REPO="$od" expect "odd-path-${odd//[^a-z]/-}" 1 "leaky.txt" "S3CRET-VALUE-11"
done

# CDPATH names a directory that holds a .git. A `cd .git` that honours it prints
# the directory it chose and lands there, so a legitimate run (cwd and script in
# the same repo, whose common dir git prints as ".git" at the top) read as two
# different repos and was refused.
mkdir -p "$F/cdp" && (cd "$F/cdp" && git init -q)
cp "$script" "$repo/top-leak-check.sh"
at "$repo"
# [cdpath-names-a-repo — regression: holds on 883f6bd; mutants that fail it: M10]
CDPATH="$F/cdp" script="$repo/top-leak-check.sh" LEAK_CHECK_REPO='' expect cdpath-names-a-repo 1 "leaky.txt" "$secret"

# A GIT_WORK_TREE alone changes no git dir, but `GIT_WORK_TREE=<elsewhere> git
# commit -a` commits the other tree: refused when it makes git use another tree
# than the cwd's. (A GIT_DIR alone is not compared on the tree: git then takes the
# cwd itself for the top, which in a subdirectory differs from discovery's top
# though no other tree is named, measured. A hook given GIT_WORK_TREE=. is another
# matter: from a subdirectory the tree it names is that subdirectory, and it is
# refused, see worktree-hook-work-tree-from-subdir.)
at "$repo"
# [git-work-tree-alone — new: fails on 883f6bd; mutants that fail it: M1, M7a, M7d, M16]
GIT_WORK_TREE="$other" expect git-work-tree-alone 2 "work tree $(canon "$other")), but the current directory belongs to" "$secret"

# trace2 targets in the global config (measured, git 2.43.0: =2 means stderr) make
# every git command print to stderr; the passes run with GIT_TRACE2* set to 0.
printf '[trace2]\n\tnormalTarget = 2\n\tperfTarget = 2\n\teventTarget = 2\n' > "$F/trace2.cfg"
at "$repo"
printf 'no-such-string-[0-9]{50}\n' > "$list"
# [trace2-config-clean — regression: holds on 883f6bd; mutants that fail it: M39]
GIT_CONFIG_GLOBAL="$F/trace2.cfg" expect trace2-config-clean 0 "clean (5 files, 1 patterns)" "$secret"
at "$repo"
# [trace2-config-blocked — regression: holds on 883f6bd; mutants that fail it: none]
GIT_CONFIG_GLOBAL="$F/trace2.cfg" expect trace2-config-blocked 1 "leaky.txt" "$secret"

# A configured core.fsmonitor hook runs on every git command that reads the index
# (measured: grep, ls-files), and a line it writes to stderr would read as an
# error. The passes and the file count run with core.fsmonitor=false; the clean
# case sets a hook index too, so the hook pass runs, and no line of noise may reach
# the output (the file count's stderr is not read, so only that shows it).
printf '#!/bin/sh\necho "fsmonitor noise" >&2\nexit 1\n' > "$F/fsm.sh"; chmod +x "$F/fsm.sh"
printf '[core]\n\tfsmonitor = %s\n' "$F/fsm.sh" > "$F/fsm.cfg"
at "$repo"
printf 'no-such-string-[0-9]{50}\n' > "$list"
# [fsmonitor-stderr-clean — new: fails on 883f6bd; mutants that fail it: M1, M49]
GIT_INDEX_FILE="$F/narrow.idx" GIT_CONFIG_GLOBAL="$F/fsm.cfg" expect fsmonitor-stderr-clean 0 "clean (5 files, 1 patterns)" "fsmonitor noise"
at "$repo"
# [fsmonitor-stderr-blocked — regression: holds on 883f6bd; mutants that fail it: none]
GIT_CONFIG_GLOBAL="$F/fsm.cfg" expect fsmonitor-stderr-blocked 1 "leaky.txt" "$secret"

# A newline in GIT_INDEX_FILE or GIT_OBJECT_DIRECTORY: `$(…)` strips a trailing one,
# so the name git was given and the name the guard used would be two files (the
# stripped one re-read an index with fewer paths). Refused.
at "$repo"
printf 'no-such-string-[0-9]{50}\n' > "$list"
# [index-file-newline — new: fails on 883f6bd; mutants that fail it: M46]
GIT_INDEX_FILE="$F/narrow.idx"$'\n' expect index-file-newline 2 "holds a newline" "$secret"
# [object-directory-newline — new: fails on 883f6bd; mutants that fail it: M46]
GIT_INDEX_FILE="$F/narrow.idx" GIT_OBJECT_DIRECTORY="$F/"$'\n' expect object-directory-newline 2 "holds a newline" "$secret"

# A relative GIT_OBJECT_DIRECTORY (the answer is not joined to $PWD): from the top
# it resolves where the passes run and the blob is found; from a subdirectory git
# cannot use it at all (measured: fatal), and the run is refused, not scanned.
ro="$F/ro"; mkdir -p "$ro/sub" "$ro/rel-objs"
(cd "$ro" && git init -q && printf 'harmless\n' > p.txt && git add -A && git -c user.name=t -c user.email=t@t.invalid commit -qm init)
roenv=(GIT_OBJECT_DIRECTORY="$ro/rel-objs" GIT_ALTERNATE_OBJECT_DIRECTORIES="$ro/.git/objects")
roblob=$(printf 'the token is S3CRET-VALUE-75\n' | env "${roenv[@]}" git -C "$ro" hash-object -w --stdin)
(cd "$ro" && env "${roenv[@]}" GIT_INDEX_FILE="$ro/x.idx" git read-tree HEAD \
  && env "${roenv[@]}" GIT_INDEX_FILE="$ro/x.idx" git update-index --add --cacheinfo "100644,$roblob,b.txt")
at "$ro"
# [relative-object-directory-at-top — regression: holds on 883f6bd; mutants that fail it: M6, M25]
GIT_INDEX_FILE="$ro/x.idx" GIT_OBJECT_DIRECTORY=rel-objs GIT_ALTERNATE_OBJECT_DIRECTORIES="$ro/.git/objects" LEAK_CHECK_REPO="$ro" \
  expect relative-object-directory-at-top 1 "b.txt" "S3CRET-VALUE-75"
at "$ro/sub"
# [relative-object-directory-from-subdir — new: fails on 883f6bd; mutants that fail it: M1, M28]
GIT_INDEX_FILE="$ro/x.idx" GIT_OBJECT_DIRECTORY=rel-objs GIT_ALTERNATE_OBJECT_DIRECTORIES="$ro/.git/objects" LEAK_CHECK_REPO="$ro" \
  expect relative-object-directory-from-subdir 2 "could not resolve GIT_INDEX_FILE=" "S3CRET-VALUE-75"

# Only the message locale is pinned, never LC_ALL or LC_CTYPE: a caller's UTF-8
# locale is what makes -i fold a non-ASCII letter (measured, git 2.43.0: LC_ALL=C
# does not match MÜLLER for müller). The runner starts from an environment with
# no LANG or LC_CTYPE, so the LC_ALL given is the only locale there is.
nc="$F/nc"; mkdir -p "$nc"
(cd "$nc" && git init -q && printf 'MÜLLER\n' > mu.txt && git add -A)
at "$nc"
printf 'müller\n' > "$list"
if locale -a 2>/dev/null | grep -qi '^c\.utf-\?8$'; then
  runner=(env -u LANG -u LC_CTYPE LC_ALL=C.utf8)
  # [non-ascii-case-fold — regression: holds on 883f6bd; mutants that fail it: M40]
  LEAK_CHECK_REPO="$nc" expect non-ascii-case-fold 1 "mu.txt" "MÜLLER"
  runner=()
else
  skipped non-ascii-case-fold "no C.utf8 locale here"
fi

# GIT_INDEX_FILE naming no file, and a GIT_OBJECT_DIRECTORY git cannot use: the
# index is resolved before anything is scanned, and a missing one is refused, not
# read as an empty index.
at "$repo"
# [hook-index-names-no-file — new: fails on 883f6bd; mutants that fail it: M36]
GIT_INDEX_FILE="$F/no-such.idx" expect hook-index-names-no-file 2 "could not resolve GIT_INDEX_FILE=" "$secret"
at "$repo"
# [hook-object-directory-names-nothing — new: fails on 883f6bd; mutants that fail it: M1]
GIT_INDEX_FILE="$F/narrow.idx" GIT_OBJECT_DIRECTORY="$F/no-such-objects" expect hook-object-directory-names-nothing 2 \
  "could not resolve GIT_INDEX_FILE=" "$secret"
# The index lookup comes first and fails first for a missing object directory, so
# the objects lookup is only reached when git itself fails at it: the fake git.
at "$repo"
# [hook-object-directory-lookup-failure — new: fails on 883f6bd; mutants that fail it: M37]
GIT_INDEX_FILE="$F/narrow.idx" GIT_OBJECT_DIRECTORY="$F" FAKE_FAIL_OBJECTS=1 PATH="$F/bin:$PATH" \
  expect hook-object-directory-lookup-failure 2 "could not resolve GIT_INDEX_FILE=" "$secret"

# The count of tracked files comes from `git ls-files`; when that fails (a corrupt
# index) the run is refused, with its own message, not left to exit with git's 128.
ci="$F/ci"; mkdir -p "$ci"
(cd "$ci" && git init -q && printf 'harmless\n' > a.txt && git add -A && git -c user.name=t -c user.email=t@t.invalid commit -qm init \
  && printf 'not an index\n' > .git/index)
at "$ci"
# [ls-files-failure — new: fails on 883f6bd; mutants that fail it: M42]
LEAK_CHECK_REPO="$ci" expect ls-files-failure 2 "cannot list the tracked files of $(canon "$ci")" "$secret"

# A `git replace` of a leaking blob must not hide it from the --cached pass: the
# file is gone from the work tree, so only the index copy can show it.
rp="$F/rp"; mkdir -p "$rp"
(cd "$rp" && git init -q && printf 'harmless\n' > public.txt && printf 'S3CRET-VALUE-5\n' > leaky.txt \
  && git add -A && git -c user.name=t -c user.email=t@t.invalid commit -qm init \
  && git replace "$(git rev-parse HEAD:leaky.txt)" "$(git rev-parse HEAD:public.txt)" && rm leaky.txt)
at "$rp"
# [replace-ref — new: fails on 883f6bd; mutants that fail it: M4]
LEAK_CHECK_REPO="$rp" expect replace-ref 1 "leaky.txt" "S3CRET-VALUE-5"

# core.worktree makes `git rev-parse --show-toplevel` in $cw answer with another
# repo's tree ($zc/pkg), whose own repo is $zc. Measured: from $cw the --cached pass
# still reads $cw's own index (it found c.txt there) and the work-tree pass reads the
# core.worktree tree, the work tree git itself names for that repo, so what the
# identity checks must tell is which repo that is. The script-side default is a copy
# in $zc, whose common dir is not $cw's: refused. LEAK_CHECK_REPO=$cw names the repo
# that is scanned, and a secret in its index blocks. LEAK_CHECK_REPO=$zc, run from a repo
# whose core.worktree is $zc itself ($cw2), has the same top as the named tree and
# another repo's index: refused, because the common dirs differ.
zc="$F/zc"; cw="$F/cw"; cw2="$F/cw2"; mkdir -p "$zc/pkg" "$zc/tools" "$cw" "$cw2"
(cd "$zc" && git init -q && printf 'harmless\n' > pkg/p.txt && git add -A \
  && git -c user.name=t -c user.email=t@t.invalid commit -qm init)
(cd "$cw" && git init -q && printf 'the token is %s\n' "$secret" > c.txt && git add -A \
  && git -c user.name=t -c user.email=t@t.invalid commit -qm init && git config core.worktree "$zc/pkg")
(cd "$cw2" && git init -q && printf 'harmless\n' > d.txt && git add -A \
  && git -c user.name=t -c user.email=t@t.invalid commit -qm init && git config core.worktree "$zc")
cp "$script" "$zc/tools/leak-check.sh"
at "$cw"
# [core-worktree-elsewhere — new: fails on 883f6bd; mutants that fail it: none]
LEAK_CHECK_REPO="$cw" expect core-worktree-elsewhere 1 "c.txt" "$secret"
# [core-worktree-elsewhere-default — regression: holds on 883f6bd; mutants that fail it: M28]
script="$zc/tools/leak-check.sh" LEAK_CHECK_REPO='' expect core-worktree-elsewhere-default 2 \
  "the current directory is in $(canon "$zc/pkg"), but the repo to scan is $(canon "$zc")" "$secret"
at "$cw2"
# [core-worktree-over-named-repo — new: fails on 883f6bd; mutants that fail it: M28, M48]
LEAK_CHECK_REPO="$zc" expect core-worktree-over-named-repo 2 \
  "(Git dirs: $(canon "$cw2/.git"), and $(canon "$zc/.git") for the repo to scan.)" "$secret"

# A linked worktree has its own top level and shares the git common dir with the
# main clone: the main clone's script run from a linked worktree, and the
# reverse, scan the work tree they are run in and say which. Built from a repo
# with a commit: from none, git >= 2.42 makes an empty orphan. The linked tree
# has one more tracked file, so the count says which was scanned.
wr="$F/wr"; wl="$F/wr-linked"; mkdir -p "$wr"
(cd "$wr" && git init -q && printf 'harmless\n' > public.txt && printf 'the token is %s\n' "$secret" > leaky.txt \
  && git add -A && git -c user.name=t -c user.email=t@t.invalid commit -qm init \
  && git worktree add -q -b linked "$wl" && printf 'extra\n' > "$wl/extra.txt" && git -C "$wl" add extra.txt)
mkdir -p "$wr/tools" "$wl/tools" "$wl/subdir"
cp "$script" "$wr/tools/leak-check.sh" && cp "$script" "$wl/tools/leak-check.sh"
wrc=$(canon "$wr"); wlc=$(canon "$wl")
at "$wl"
# [worktree-main-script-from-linked — new: fails on 883f6bd; mutants that fail it: M2, M28]
script="$wr/tools/leak-check.sh" LEAK_CHECK_REPO='' expect worktree-main-script-from-linked 1 \
  "scanning 3 tracked files in $wlc against" "$secret"
at "$wr"
# [worktree-linked-script-from-main — new: fails on 883f6bd; mutants that fail it: M2]
script="$wl/tools/leak-check.sh" LEAK_CHECK_REPO='' expect worktree-linked-script-from-main 1 \
  "scanning 2 tracked files in $wrc against" "$secret"
# LEAK_CHECK_REPO names a tree on purpose, so a sibling worktree of the same repo
# is not it.
at "$wl"
# [leak-check-repo-sibling-worktree — regression: holds on 883f6bd; mutants that fail it: M9, M28]
LEAK_CHECK_REPO="$wr" expect leak-check-repo-sibling-worktree 2 \
  "but the repo to scan is $wrc — nothing was checked" "$secret"
# The per-worktree git dir of a sibling, from the main tree: same common dir,
# different git dir, so the refusal must compare the git dir too.
at "$wr"
# [git-dir-of-sibling-worktree — new: fails on 883f6bd; mutants that fail it: M1, M7a, M7b, M16]
GIT_DIR=$(git -C "$wl" rev-parse --absolute-git-dir) LEAK_CHECK_REPO="$wr" expect git-dir-of-sibling-worktree 2 \
  "the git environment (GIT_DIR / GIT_WORK_TREE / GIT_COMMON_DIR) selects $(canon "$(git -C "$wl" rev-parse --absolute-git-dir)")" "$secret"

# A submodule is another repo: its common dir is the superproject's
# .git/modules/…, which merely starts with the superproject's .git.
sup="$F/sup"; subsrc="$F/subsrc"; mkdir -p "$sup" "$subsrc"
(cd "$subsrc" && git init -q && printf 'inner\n' > s.txt && git add -A \
  && git -c user.name=t -c user.email=t@t.invalid commit -qm init)
(cd "$sup" && git init -q && printf 'outer\n' > p.txt && git add -A \
  && git -c protocol.file.allow=always submodule add -q "$subsrc" sub \
  && git -c user.name=t -c user.email=t@t.invalid commit -qm init)
mkdir -p "$sup/tools" && cp "$script" "$sup/tools/leak-check.sh"
at "$sup/sub"
# [submodule — regression: holds on 883f6bd; mutants that fail it: M5]
script="$sup/tools/leak-check.sh" LEAK_CHECK_REPO='' expect submodule 2 \
  "but the repo to scan is $(canon "$sup") — nothing was checked" "$secret"

# The dotfiles layout: a directory link in another repo into this repo's tools/.
# ln -s deep-copies under MSYS, where this case cannot run.
ln -s "$repo/tools" "$other/lnk"
at "$other"
if [ -L "$other/lnk" ]; then
  # [symlinked-dir-into-script-repo — regression: holds on 883f6bd; mutants that fail it: M3, M28]
  script="$other/lnk/leak-check.sh" LEAK_CHECK_REPO='' expect symlinked-dir-into-script-repo 2 \
    "but the repo to scan is $repoc — nothing was checked" "$secret"
else
  skipped symlinked-dir-into-script-repo "ln -s made no symbolic link here"
fi

# One directory at two paths (a bind mount): the cwd's spelling differs from the
# script's, and only a same-directory comparison sees through it.
mkdir -p "$F/alias" "$F/home"
cat > "$F/inns.sh" <<'INNS'
#!/usr/bin/env bash
mount --bind "$1" "$2" || exit 97
cd "$2" || exit 98
shift 2
exec "$@"
INNS
if unshare -rm bash "$F/inns.sh" "$F/home" "$F/alias" true 2>/dev/null; then
  runner=(unshare -rm bash "$F/inns.sh" "$repo" "$F/alias")
  at "$F"
  # [bind-mount-alias — new: fails on 883f6bd; mutants that fail it: M5, M21, M28]
  script=$tool LEAK_CHECK_REPO='' expect bind-mount-alias 1 "scanning 5 tracked files in $F/alias against" "$secret"
  runner=()
else
  skipped bind-mount-alias "unshare -rm cannot bind-mount here"
fi

# A real pre-commit hook. hook_case NAME WORK HOOKDIR GUARD TEXT SECRET WANT_RC CMD…:
# installs a hook that runs the guard and records its exit code (git commit alone
# cannot tell a 1 from a 2), runs CMD in WORK (a git commit), and asserts the guard
# said WANT_RC with TEXT in its output, SECRET was never printed, and no commit was
# made. Globals: hook_count names the repo whose commits are counted when it is not
# WORK; hook_cd is a directory the hook changes into first; hook_exact, when set,
# asks for TEXT as a whole line of the hook's output, not a substring.
gcommit=(git -c user.name=t -c user.email=t@t.invalid commit -q -m hook)
hook_install() { # HOOKDIR GUARD
  mkdir -p "$1"; rm -f "$F/hook.out" "$F/hook.rc"
  {
    echo '#!/usr/bin/env bash'
    [ -n "${hook_cd:-}" ] && printf 'cd %q || exit 99\n' "$hook_cd"
    printf 'bash %q %q >%q 2>&1\n' "$2" "$list" "$F/hook.out"
    # shellcheck disable=SC2016 # $rc and $? belong to the generated hook
    printf 'rc=$?\necho "$rc" >%q\nexit "$rc"\n' "$F/hook.rc"
  } > "$1/pre-commit"
  chmod +x "$1/pre-commit"
}
hook_verdict() { # NAME WANT_RC TEXT SECRET COMMIT_OUTPUT COUNT_BEFORE COUNT_AFTER
  local name=$1 want=$2 text=$3 sec=$4 out=$5 before=$6 after=$7 rc hook
  rc=$(cat "$F/hook.rc" 2>/dev/null || echo none)
  hook=$(cat "$F/hook.out" 2>/dev/null)
  if [ "$rc" != "$want" ]; then echo "FAIL $name: guard exit $rc in the hook, want $want: $hook"
  elif [[ -n ${hook_exact:-} ]] && ! grep -qxF -- "$text" <<<"$hook"; then echo "FAIL $name: hook output has no line that is exactly $text: $hook"
  elif [[ -z ${hook_exact:-} && $hook != *"$text"* ]]; then echo "FAIL $name: hook output does not contain $text: $hook"
  elif [[ $hook$out == *"$sec"* ]]; then echo "FAIL $name: output leaks: $sec"
  elif [ "$before" != "$after" ]; then echo "FAIL $name: a commit was made ($before -> $after)"
  else echo "ok   $name"; pass=$((pass + 1)); return
  fi
  fail=$((fail + 1))
}
hook_case() {
  local name=$1 work=$2 hooks=$3 guard=$4 text=$5 sec=$6 want=$7 counted before after out head
  shift 7
  counted=${hook_count:-$work}
  hook_install "$hooks" "$guard"
  before=$(git -C "$counted" rev-list --count HEAD)
  head=$(git -C "$counted" rev-parse HEAD)
  out=$(cd "$work" && LEAK_CHECK_REPO='' "$@" 2>&1)
  after=$(git -C "$counted" rev-list --count HEAD)
  # a guard that let the commit through must not leave it for the cases after
  [ "$before" != "$after" ] && git -C "$counted" update-ref HEAD "$head"
  hook_verdict "$name" "$want" "$text" "$sec" "$out" "$before" "$after"
}

# A copy of HEAD's index plus a built.txt holding the secret, written by a tool
hk_index() { # INDEXFILE SECRET [REPO] — a copy of HEAD plus built.txt holding SECRET, made in REPO (default $hk)
  local blob r=${3:-$hk}
  blob=$(printf 'the token is %s\n' "$2" | git -C "$r" hash-object -w --stdin)
  (cd "$r" && rm -f "$1" && GIT_INDEX_FILE="$1" git read-tree HEAD \
    && GIT_INDEX_FILE="$1" git update-index --add --cacheinfo "100644,$blob,built.txt")
}

# In a linked worktree git exports an absolute per-worktree GIT_DIR to the hook.
# It must also pass from a subdirectory the hook changes into.
at "$wl"
printf 'staged\n' > "$wl/new1.txt"; git -C "$wl" add new1.txt
wguard="$wr/tools/leak-check.sh"
# [worktree-pre-commit-hook — new: fails on 883f6bd; mutants that fail it: M2, M16, M28]
hook_case worktree-pre-commit-hook "$wl" "$wr/.git/hooks" "$wguard" leaky.txt "$secret" 1 "${gcommit[@]}"
# [worktree-pre-commit-hook-from-subdir — new: fails on 883f6bd; mutants that fail it: M2, M16, M28]
hook_cd="$wl/subdir" hook_case worktree-pre-commit-hook-from-subdir "$wl" "$wr/.git/hooks" "$wguard" leaky.txt "$secret" 1 "${gcommit[@]}"
# A commit run with a relative GIT_INDEX_FILE naming a tool-built index, in a linked
# worktree whose hook sees GIT_DIR. Git resolves the index from the top for the
# commit, and for a hook that stays there. With GIT_DIR set a hook that changes
# into a subdirectory has the cwd for its top (measured, git 2.43.0), so a relative
# path names a file there: a decoy, here, an index of HEAD alone, at the same
# name. The hook cannot tell which of the two the commit reads, so the run is
# refused (exit 2, whatever files exist), never scanned against the wrong one.
hk_index rel.idx S3CRET-VALUE-71 "$wl"
(cd "$wl" && GIT_INDEX_FILE="$wl/subdir/rel.idx" git read-tree HEAD)
at "$wl"
# [worktree-hook-relative-index — new: fails on 883f6bd; mutants that fail it: M2, M6, M16, M28]
hook_exact=1 hook_case worktree-hook-relative-index "$wl" "$wr/.git/hooks" "$wguard" built.txt S3CRET-VALUE-71 1 \
  env GIT_INDEX_FILE=rel.idx "${gcommit[@]}"
# [worktree-hook-relative-index-from-subdir — new: fails on 883f6bd; mutants that fail it: M1, M16, M28, M44]
hook_cd="$wl/subdir" hook_case worktree-hook-relative-index-from-subdir "$wl" "$wr/.git/hooks" "$wguard" \
  "is relative and GIT_DIR is set, but" S3CRET-VALUE-71 2 env GIT_INDEX_FILE=rel.idx "${gcommit[@]}"
# `C:/idx` is a relative name on Linux (a drive letter counts as absolute only
# under msys and cygwin), so it is refused the same way; read as absolute, the
# hook would scan the file at the top's `C:/idx` while the commit read the one in
# the subdirectory.
mkdir -p "$wl/C:" "$wl/subdir/C:"
cp "$wl/rel.idx" "$wl/subdir/C:/idx"; (cd "$wl" && GIT_INDEX_FILE="$wl/C:/idx" git read-tree HEAD)
# [worktree-hook-drive-letter-index-from-subdir — new: fails on 883f6bd; mutants that fail it: M1, M16, M28, M44, M45]
hook_cd="$wl/subdir" hook_case worktree-hook-drive-letter-index-from-subdir "$wl" "$wr/.git/hooks" "$wguard" \
  "is relative and GIT_DIR is set, but" S3CRET-VALUE-71 2 env GIT_INDEX_FILE=C:/idx "${gcommit[@]}"
rm -rf "$wl/rel.idx" "$wl/subdir/rel.idx" "$wl/C:" "$wl/subdir/C:"
# `git --work-tree=<tree> commit` hands the hook GIT_WORK_TREE=. (measured), so a
# hook that changes into a subdirectory sees a work tree that is the subdirectory:
# refused, with the work tree named. Fails closed; the hook must run from the top.
# [worktree-hook-work-tree-from-subdir — new: fails on 883f6bd; mutants that fail it: M1, M7a, M7d, M28]
hook_cd="$wl/subdir" hook_case worktree-hook-work-tree-from-subdir "$wl" "$wr/.git/hooks" "$wguard" \
  "the git environment (GIT_DIR / GIT_WORK_TREE / GIT_COMMON_DIR) selects" "$secret" 2 \
  git --work-tree="$wl" -c user.name=t -c user.email=t@t.invalid commit -q -m hook

# A repo made with --separate-git-dir: its hook gets an absolute GIT_DIR outside
# the work tree, which agrees with discovery.
sg="$F/sg"; sgd="$F/sgd.git"; mkdir -p "$sg/tools"
(cd "$sg" && git init -q --separate-git-dir="$sgd" . && printf 'harmless\n' > public.txt \
  && cp "$script" tools/leak-check.sh && git add -A && git -c user.name=t -c user.email=t@t.invalid commit -qm init)
printf 'the token is S3CRET-VALUE-64\n' > "$sg/new.txt"; git -C "$sg" add new.txt
at "$sg"
# [pre-commit-hook-separate-git-dir — new: fails on 883f6bd; mutants that fail it: M16]
hook_case pre-commit-hook-separate-git-dir "$sg" "$sgd/hooks" "$sg/tools/leak-check.sh" new.txt S3CRET-VALUE-64 1 "${gcommit[@]}"
# The same relative index in a --separate-git-dir repo, from its top and from a
# subdirectory holding a decoy of the same name.
git -C "$sg" reset -q --hard; rm -f "$sg/new.txt"; mkdir -p "$sg/sub"
hk_index rel.idx S3CRET-VALUE-72 "$sg"
(cd "$sg" && GIT_INDEX_FILE="$sg/sub/rel.idx" git read-tree HEAD)
at "$sg"
# [separate-git-dir-hook-relative-index — new: fails on 883f6bd; mutants that fail it: M6, M16]
hook_exact=1 hook_case separate-git-dir-hook-relative-index "$sg" "$sgd/hooks" "$sg/tools/leak-check.sh" built.txt S3CRET-VALUE-72 1 \
  env GIT_INDEX_FILE=rel.idx "${gcommit[@]}"
# [separate-git-dir-hook-relative-index-from-subdir — new: fails on 883f6bd; mutants that fail it: M1, M16, M44]
hook_cd="$sg/sub" hook_case separate-git-dir-hook-relative-index-from-subdir "$sg" "$sgd/hooks" "$sg/tools/leak-check.sh" \
  "is relative and GIT_DIR is set, but" S3CRET-VALUE-72 2 env GIT_INDEX_FILE=rel.idx "${gcommit[@]}"
rm -f "$sg/rel.idx" "$sg/sub/rel.idx"

# A bare repo whose --work-tree sits inside another, clean repo ($zb): the hook
# gets GIT_DIR=<bare repo> and runs in the nested tree, where discovery finds $zb.
zb="$F/zb"; xb="$F/x.git"; yb="$zb/pkg/y"; mkdir -p "$zb/tools" "$yb"
(cd "$zb" && git init -q && printf 'harmless\n' > z.txt && git add -A \
  && git -c user.name=t -c user.email=t@t.invalid commit -qm init)
cp "$script" "$zb/tools/leak-check.sh"
git init -q --bare "$xb"; printf 'harmless\n' > "$yb/pub.txt"
bare=(git --git-dir="$xb" --work-tree="$yb")
"${bare[@]}" add pub.txt && "${bare[@]}" -c user.name=t -c user.email=t@t.invalid commit -qm init
printf 'the token is S3CRET-VALUE-65\n' > "$yb/sec.txt"; "${bare[@]}" add sec.txt
at "$yb"
# [bare-git-dir-work-tree-inside-other-repo — new: fails on 883f6bd; mutants that fail it: M1, M7a, M28]
hook_count="$xb" hook_case bare-git-dir-work-tree-inside-other-repo "$yb" "$xb/hooks" "$zb/tools/leak-check.sh" \
  "the git environment (GIT_DIR / GIT_WORK_TREE / GIT_COMMON_DIR) selects" S3CRET-VALUE-65 2 \
  "${bare[@]}" -c user.name=t -c user.email=t@t.invalid commit -q -m hook

# Main work tree, a repo whose HEAD holds no secret, so each block comes only from
# the content that commit carries. The tree is reset between cases. (A guard that
# reads the index only fails -all and -partial: the secret is in the work tree.)
hk="$F/hk"; mkdir -p "$hk/tools"
(cd "$hk" && git init -q && printf 'harmless\n' > public.txt && printf 'harmless\n' > other.txt \
  && cp "$script" tools/leak-check.sh && git add -A && git -c user.name=t -c user.email=t@t.invalid commit -qm init)
hk_reset() { git -C "$hk" reset -q --hard && git -C "$hk" clean -fdq; }
hkh="$hk/.git/hooks"; hkg="$hk/tools/leak-check.sh"
at "$hk"
printf 'the token is S3CRET-VALUE-61\n' > "$hk/new.txt"; git -C "$hk" add new.txt
# [pre-commit-hook-plain — regression: holds on 883f6bd; mutants that fail it: M28]
hook_case pre-commit-hook-plain "$hk" "$hkh" "$hkg" new.txt S3CRET-VALUE-61 1 "${gcommit[@]}"
hk_reset
printf 'the token is S3CRET-VALUE-62\n' > "$hk/public.txt"
# [pre-commit-hook-all — regression: holds on 883f6bd; mutants that fail it: M28]
hook_case pre-commit-hook-all "$hk" "$hkh" "$hkg" public.txt S3CRET-VALUE-62 1 "${gcommit[@]}" -a
hk_reset
printf 'the token is S3CRET-VALUE-63\n' > "$hk/other.txt"
# [pre-commit-hook-partial — regression: holds on 883f6bd; mutants that fail it: M28]
hook_case pre-commit-hook-partial "$hk" "$hkh" "$hkg" other.txt S3CRET-VALUE-63 1 "${gcommit[@]}" -- other.txt
hk_reset

# The hook's temporary index can hold what neither the real index nor the work
# tree does, so the caller's GIT_INDEX_FILE is read as an extra, additive pass.
# A path removed from the index and re-created with new content, committed with
# `-- path`: the real index lacks it and an untracked file is not searched.
git -C "$hk" rm -q --cached other.txt
printf 'the token is S3CRET-VALUE-66\n' > "$hk/other.txt"
# [pre-commit-hook-rm-cached-readded — regression: holds on 883f6bd; mutants that fail it: M6, M28]
hook_case pre-commit-hook-rm-cached-readded "$hk" "$hkh" "$hkg" other.txt S3CRET-VALUE-66 1 "${gcommit[@]}" -- other.txt
hk_reset
# An index a tool built for itself, absolute and then relative to the work tree
# top with a hook that changes into a subdirectory (git resolves a relative
# GIT_INDEX_FILE from the top; measured, git 2.43.0): the blob is in no file of
# the work tree and in no index but that one.
hk_index "$F/tool.idx" S3CRET-VALUE-67
# [pre-commit-hook-tool-built-index — regression: holds on 883f6bd; mutants that fail it: M6, M28]
hook_case pre-commit-hook-tool-built-index "$hk" "$hkh" "$hkg" built.txt S3CRET-VALUE-67 1 \
  env GIT_INDEX_FILE="$F/tool.idx" "${gcommit[@]}"
hk_index rel.idx S3CRET-VALUE-68; mkdir -p "$hk/sub"
# [pre-commit-hook-relative-index-from-subdir — regression: holds on 883f6bd; mutants that fail it: M6, M13, M38, M50]
hook_exact=1 hook_cd="$hk/sub" hook_case pre-commit-hook-relative-index-from-subdir "$hk" "$hkh" "$hkg" built.txt S3CRET-VALUE-68 1 \
  env GIT_INDEX_FILE=rel.idx "${gcommit[@]}"
hk_reset
# The same index, with its blob only in an object directory the caller named
# (and the repo's own objects as an alternate): the clear drops both variables.
mkdir -p "$F/objs"
objenv=(GIT_OBJECT_DIRECTORY="$F/objs" GIT_ALTERNATE_OBJECT_DIRECTORIES="$hk/.git/objects")
blob=$(printf 'the token is S3CRET-VALUE-69\n' | env "${objenv[@]}" git -C "$hk" hash-object -w --stdin)
(cd "$hk" && rm -f "$F/obj.idx" && env "${objenv[@]}" GIT_INDEX_FILE="$F/obj.idx" git read-tree HEAD \
  && env "${objenv[@]}" GIT_INDEX_FILE="$F/obj.idx" git update-index --add --cacheinfo "100644,$blob,built.txt")
# [pre-commit-hook-object-directory — regression: holds on 883f6bd; mutants that fail it: M6, M25, M28]
hook_case pre-commit-hook-object-directory "$hk" "$hkh" "$hkg" built.txt S3CRET-VALUE-69 1 \
  env "${objenv[@]}" GIT_INDEX_FILE="$F/obj.idx" "${gcommit[@]}"
hk_reset
# And a blob that only a named alternate holds (GIT_OBJECT_DIRECTORY is the empty
# $F/objs, the alternates are $F/alt, which has the blob, then the repo's own): a
# pass that drops GIT_ALTERNATE_OBJECT_DIRECTORIES cannot read the entry, which is an
# error (exit 2), not a hit.
mkdir -p "$F/alt"
altenv=(GIT_OBJECT_DIRECTORY="$F/objs" GIT_ALTERNATE_OBJECT_DIRECTORIES="$F/alt:$hk/.git/objects")
ablob=$(printf 'the token is S3CRET-VALUE-73\n' | env GIT_OBJECT_DIRECTORY="$F/alt" GIT_ALTERNATE_OBJECT_DIRECTORIES="$hk/.git/objects" git -C "$hk" hash-object -w --stdin)
(cd "$hk" && rm -f "$F/alt.idx" && env "${altenv[@]}" GIT_INDEX_FILE="$F/alt.idx" git read-tree HEAD \
  && env "${altenv[@]}" GIT_INDEX_FILE="$F/alt.idx" git update-index --add --cacheinfo "100644,$ablob,built.txt")
# [pre-commit-hook-alternate-object-directories — regression: holds on 883f6bd; mutants that fail it: M6, M25b, M28]
hook_case pre-commit-hook-alternate-object-directories "$hk" "$hkh" "$hkg" built.txt S3CRET-VALUE-73 1 \
  env "${altenv[@]}" GIT_INDEX_FILE="$F/alt.idx" "${gcommit[@]}"
hk_reset

# A main tree's hook given an explicit git dir and work tree gets GIT_DIR=.git and
# GIT_WORK_TREE=. (measured), which agree with discovery at the top: the guard
# scans and blocks. (A guard that refused every GIT_WORK_TREE, mutant M47, would
# turn this commit into an error for everyone who commits that way.)
printf 'the token is S3CRET-VALUE-74\n' > "$hk/new74.txt"; git -C "$hk" add new74.txt
# [pre-commit-hook-git-dir-work-tree-at-top — new: fails on 883f6bd; mutants that fail it: M1, M16, M28, M47]
hook_exact=1 hook_case pre-commit-hook-git-dir-work-tree-at-top "$hk" "$hkh" "$hkg" new74.txt S3CRET-VALUE-74 1 \
  git --git-dir=.git --work-tree=. -c user.name=t -c user.email=t@t.invalid commit -q -m hook
# `git --work-tree=<tree> commit` in a main tree hands the hook GIT_DIR=.git, a
# relative path (measured): from a subdirectory the hook changes into, that names
# no repo, so it is refused (fails closed). In a linked worktree, where GIT_DIR is
# absolute, the refusal names the work tree instead (worktree-hook-work-tree-from-subdir).
mkdir -p "$hk/sub"
# [pre-commit-hook-work-tree-from-subdir — new: fails on 883f6bd; mutants that fail it: M11, M16]
hook_cd="$hk/sub" hook_case pre-commit-hook-work-tree-from-subdir "$hk" "$hkh" "$hkg" \
  "names no repo from $hk/sub" S3CRET-VALUE-74 2 \
  git --work-tree="$hk" -c user.name=t -c user.email=t@t.invalid commit -q -m hook
hk_reset

# The hook pass keeps only what locates the index and the objects. Under
# the caller's whole environment it found nothing in these three:
# `git --literal-pathspecs commit` exports GIT_LITERAL_PATHSPECS to the hook, which
# turns ':(top)' into a file name that matches nothing ...
# [pre-commit-hook-literal-pathspecs — new: fails on 883f6bd; mutants that fail it: M1, M6, M28]
hook_case pre-commit-hook-literal-pathspecs "$hk" "$hkh" "$hkg" built.txt S3CRET-VALUE-67 1 \
  env GIT_INDEX_FILE="$F/tool.idx" git --literal-pathspecs -c user.name=t -c user.email=t@t.invalid commit -q -m hook
hk_reset
# ... a `git replace` of the leaking blob swaps in a harmless one ...
hk_index "$F/repl.idx" S3CRET-VALUE-70
rblob=$(printf 'the token is S3CRET-VALUE-70\n' | git -C "$hk" hash-object --stdin)
git -C "$hk" replace "$rblob" "$(git -C "$hk" rev-parse HEAD:public.txt)"
# [pre-commit-hook-replace-ref — new: fails on 883f6bd; mutants that fail it: M4, M6, M28]
hook_case pre-commit-hook-replace-ref "$hk" "$hkh" "$hkg" built.txt S3CRET-VALUE-70 1 \
  env GIT_INDEX_FILE="$F/repl.idx" "${gcommit[@]}"
git -C "$hk" replace -d "$rblob" >/dev/null
hk_reset
# ... and an index entry whose blob does not exist makes the pass print an error
# and exit 1 (measured, git 2.43.0): refused with the exit git gave, naming
# GIT_INDEX_FILE, not read as "no match".
(cd "$hk" && rm -f "$F/fake.idx" && GIT_INDEX_FILE="$F/fake.idx" git read-tree HEAD \
  && GIT_INDEX_FILE="$F/fake.idx" git update-index --add --info-only --cacheinfo 100644,1111111111111111111111111111111111111111,x.txt)
at "$hk"
# [hook-index-error-output — new: fails on 883f6bd; mutants that fail it: M6, M15, M18, M32]
GIT_INDEX_FILE="$F/fake.idx" LEAK_CHECK_REPO="$hk" expect hook-index-error-output 2 \
  "over the index named by GIT_INDEX_FILE failed (exit 1, with error output)" "$secret"
# A bad GIT_DIR is reported as that even when a hook index is set: the recording
# of the environment comes before the hook pass.
at "$repo"
# [git-dir-names-nothing-with-hook-index — new: fails on 883f6bd; mutants that fail it: M11, M16]
GIT_DIR="$F/none" GIT_INDEX_FILE="$F/narrow.idx" expect git-dir-names-nothing-with-hook-index 2 "names no repo from" "$secret"

# every counted file is searched: one deleted from the work tree, one left out
# by a sparse checkout, and an edit not yet staged are each still caught
wt="$F/wt"; mkdir -p "$wt"
(cd "$wt" && git init -q && mkdir a b && printf 'harmless\n' > a/x \
  && printf 'S3CRET-VALUE-9\n' > b/y && printf 'S3CRET-VALUE-8\n' > gone.txt \
  && printf 'harmless\n' > edited.txt && git add -A \
  && git -c user.name=t -c user.email=t@t.invalid commit -qm init && rm gone.txt)
at "$wt"
LEAK_CHECK_REPO="$wt" expect deleted-from-work-tree 1 "gone.txt" "S3CRET-VALUE-8"
# From a subdirectory a hit is still named from the top (--full-name), in the
# index pass, which is the only one that sees this deleted file ...
at "$wt/a"
# [deleted-from-work-tree-from-subdir — regression: holds on 883f6bd; mutants that fail it: M28, M50]
exact=1 LEAK_CHECK_REPO="$wt" expect deleted-from-work-tree-from-subdir 1 "gone.txt" "S3CRET-VALUE-8"
at "$wt"
(cd "$wt" && git sparse-checkout set a >/dev/null 2>&1)
if [ -e "$wt/b/y" ]; then echo "FAIL sparse-checkout: fixture setup did not leave b/y out"; fail=$((fail + 1)); fi
LEAK_CHECK_REPO="$wt" expect sparse-checkout 1 "b/y" "S3CRET-VALUE-9"
(cd "$wt" && git sparse-checkout disable >/dev/null 2>&1 && git rm -q --cached gone.txt b/y && rm -f b/y \
  && printf 'now S3CRET-VALUE-7\n' > edited.txt)
LEAK_CHECK_REPO="$wt" expect unstaged-edit 1 "edited.txt" "S3CRET-VALUE-7"
# ... and in the work-tree pass, which is the only one that sees an unstaged edit.
at "$wt/a"
# [unstaged-edit-from-subdir — regression: holds on 883f6bd; mutants that fail it: M28, M50]
exact=1 LEAK_CHECK_REPO="$wt" expect unstaged-edit-from-subdir 1 "edited.txt" "S3CRET-VALUE-7"

# a repo with nothing tracked has nothing to check: an error, not "clean"
empty="$F/empty"; mkdir -p "$empty"
(cd "$empty" && git init -q && printf 'untracked S3CRET-VALUE-1\n' > loose.txt)
at "$empty"
LEAK_CHECK_REPO="$empty" expect no-tracked-files 2 "has no tracked files, so nothing was checked"

# Two outcomes real git cannot be made to produce on demand, played by the fake
# git above. FAKE_GREP=silent: every grep "matches" with no file name, which is
# neither a block anyone could act on nor "clean". FAKE_GREP=worktree-error: the
# work-tree pass fails while the index pass runs for real, and one failed pass
# must fail the run.
at "$repo"
printf 'S3CRET-VALUE-[0-9]+\n' > "$list"
# [match-without-names — new: fails on 883f6bd; mutants that fail it: M43]
FAKE_GREP=silent PATH="$F/bin:$PATH" expect match-without-names 2 "git grep reported a match but named no file"
printf 'no-such-string-[0-9]{50}\n' > "$list"
FAKE_GREP=worktree-error PATH="$F/bin:$PATH" expect worktree-pass-error 2 "git grep failed (exit 2)"

# A rev-parse that fails (the fake fails every `git -C . rev-parse`, exit 128) must
# refuse the run at the first lookup, with the message for a lookup that found no
# repo, not read empty answers as a match: mutant M11, which reads a failed lookup
# as success, lets the run go on.
at "$repo"
# [rev-parse-failure-refused — regression: holds on 883f6bd; mutants that fail it: M11]
FAKE_FAIL_DIR=. PATH="$F/bin:$PATH" expect rev-parse-failure-refused 2 \
  "is not inside a git work tree, so nothing was checked" "$secret"

# A blocklist saved as "UTF-8 with BOM": the mark is stripped, not made part of
# the pattern (which then matched nothing: a false clean). Here two marks, on
# the second line, as `cat a b` of two such files gives.
at "$repo"
printf 'zzz-no-match\n\357\273\277\357\273\277S3CRET-VALUE-[0-9]+\n' > "$list"
# [blocklist-bom — new: fails on 5133d93 (clean); mutants that fail it: M64, M64b]
expect blocklist-bom 1 "leaky.txt" "S3CRET-VALUE-42"

# No argument, no LEAK_BLOCKLIST_FILE, no HOME: its own refusal, not a bash
# error with exit 1 (the BLOCKED code).
at "$repo"
# shellcheck disable=SC2016 # $1 is the inner sh's argument
runner=(sh -c 'shift; exec env -u HOME -u LEAK_BLOCKLIST_FILE bash "$1"' x)
# [home-unset-refused — new: fails on 5133d93 (exit 1, unbound variable); mutants that fail it: M65]
expect home-unset-refused 2 "HOME is unset or empty, so there is no default blocklist" "S3CRET-VALUE-42"
runner=()
# shellcheck disable=SC2016 # $1 is the inner sh's argument
runner=(sh -c 'shift; exec env -u LEAK_BLOCKLIST_FILE HOME= bash "$1"' x)
# [home-empty-refused — new: fails on 5133d93 (exit 0, a skip); mutants that fail it: M65]
expect home-empty-refused 2 "HOME is unset or empty, so there is no default blocklist" "S3CRET-VALUE-42"
runner=()

# A sed that fails after its first line leaves a truncated pattern list; the
# lost patterns would read as clean, so the run is refused.
at "$repo"
printf 'zzz-no-match\nS3CRET-VALUE-[0-9]+\n' > "$list"
mkdir -p "$F/badsed"
printf '#!/bin/sh\nhead -n 1\nexit 1\n' > "$F/badsed/sed"
chmod +x "$F/badsed/sed"
# [blocklist-filter-failure-refused — new: fails on 5133d93 (no sed stage); mutants that fail it: M64, M67]
PATH="$F/badsed:$PATH" expect blocklist-filter-failure-refused 2 "could not read the blocklist at" "S3CRET-VALUE-42"

# Interrupted mid-run: exit 2 with its own message, and the temp files are
# gone. A git that sleeps first holds the run while the signal is sent (bash
# runs the trap once that git returns).
at "$repo"
mkdir -p "$F/slow" "$F/tmpd"
# the marker says the run reached git, so its signal trap is already set
printf '#!/bin/sh\n: > "%s"\nsleep 2\nexec %s "$@"\n' "$F/slow/started" "$(command -v git)" > "$F/slow/git"
chmod +x "$F/slow/git"
(cd "$repo" && exec env TMPDIR="$F/tmpd" PATH="$F/slow:$PATH" bash "$script" "$list" > "$F/sig.out" 2>&1) &
sigpid=$!
for _ in $(seq 100); do [ -e "$F/slow/started" ] && break; sleep 0.1; done
started=0; [ -e "$F/slow/started" ] && started=1
kill -TERM "$sigpid"
sigrc=0; wait "$sigpid" || sigrc=$?
# [interrupted-cleans-up — new: fails on 5133d93; mutants that fail it: M66]
if [ "$started" -ne 1 ]; then echo "FAIL interrupted-cleans-up: the run never reached git"; fail=$((fail + 1))
elif [ "$sigrc" -ne 2 ]; then echo "FAIL interrupted-cleans-up: exit $sigrc, want 2: $(cat "$F/sig.out")"; fail=$((fail + 1))
elif ! grep -qF "interrupted, so nothing was checked" "$F/sig.out"; then echo "FAIL interrupted-cleans-up: message not found: $(cat "$F/sig.out")"; fail=$((fail + 1))
elif [ -n "$(find "$F/tmpd" -type f)" ]; then echo "FAIL interrupted-cleans-up: temp files left: $(find "$F/tmpd" -type f)"; fail=$((fail + 1))
else echo "ok   interrupted-cleans-up"; pass=$((pass + 1)); fi

# --- names and symlink targets: what git grep never reads ---
# A repo of its own, so the counts above are unchanged; LEAK_CHECK_REPO names it.
nm="$F/nm"; mkdir -p "$nm"
git -C "$nm" init -q
echo clean > "$nm/ok.txt"
ln -s ok.txt "$nm/tidy-link"
git -C "$nm" add -A
at "$nm"
# [names-clean — regression: holds on 5133d93; mutants that fail it: none]
LEAK_CHECK_REPO="$nm" expect names-clean 0 "leak-check: clean (2 files, 1 patterns)"
# A secret in a tracked file's name: counted, the name never printed.
touch "$nm/S3CRET-VALUE-77.txt"; git -C "$nm" add S3CRET-VALUE-77.txt
# [name-match-blocked — new: fails on 5133d93 (clean); mutants that fail it: M68]
LEAK_CHECK_REPO="$nm" expect name-match-blocked 1 "BLOCKED: tracked file name(s) match (names not shown" "S3CRET-VALUE-77"
git -C "$nm" rm -q --cached S3CRET-VALUE-77.txt; rm "$nm/S3CRET-VALUE-77.txt"
# A secret in a staged symlink's target: the link is named, the target not.
ln -s S3CRET-VALUE-78 "$nm/key-link"; git -C "$nm" add key-link
# [symlink-target-index — new: fails on 5133d93 (clean); mutants that fail it: M69]
LEAK_CHECK_REPO="$nm" exact=1 expect symlink-target-index 1 "key-link" "S3CRET-VALUE-78"
# A link whose own name matches too is counted as a name, never printed.
ln -s S3CRET-VALUE-79 "$nm/S3CRET-VALUE-80"; git -C "$nm" add S3CRET-VALUE-80
# [symlink-named-secret-not-printed — new: fails on 5133d93 (clean); mutants that fail it: M73]
LEAK_CHECK_REPO="$nm" expect symlink-named-secret-not-printed 1 "BLOCKED: tracked file name(s) match" "S3CRET-VALUE-80"
git -C "$nm" rm -q --cached key-link S3CRET-VALUE-80; rm "$nm/key-link" "$nm/S3CRET-VALUE-80"
# A tracked link retargeted in the work tree, not staged: `commit -a` carries it.
rm "$nm/tidy-link"; ln -s S3CRET-VALUE-81 "$nm/tidy-link"
# [symlink-target-work-tree — new: fails on 5133d93 (clean); mutants that fail it: M69, M70]
LEAK_CHECK_REPO="$nm" exact=1 expect symlink-target-work-tree 1 "tidy-link" "S3CRET-VALUE-81"
rm "$nm/tidy-link"; ln -s ok.txt "$nm/tidy-link"
# A link only in the caller's index (a hook's): read from that index.
blob=$(printf 'S3CRET-VALUE-82' | git -C "$nm" hash-object -w --stdin)
cp "$nm/.git/index" "$F/nm-index"
GIT_INDEX_FILE="$F/nm-index" git -C "$nm" update-index --add --cacheinfo "120000,$blob,hook-link"
# [symlink-target-caller-index — new: fails on 5133d93 (clean); mutants that fail it: M69, M71]
GIT_INDEX_FILE="$F/nm-index" LEAK_CHECK_REPO="$nm" exact=1 expect symlink-target-caller-index 1 "hook-link" "S3CRET-VALUE-82"
# A name and its content both matching: the content list must not print it.
mkdir -p "$nm/dir-S3CRET-VALUE-83"; echo S3CRET-VALUE-83 > "$nm/dir-S3CRET-VALUE-83/f.txt"
git -C "$nm" add dir-S3CRET-VALUE-83
# [name-and-content-match-not-printed — new: fails on 5133d93 (prints the path); mutants that fail it: M74]
LEAK_CHECK_REPO="$nm" expect name-and-content-match-not-printed 1 "BLOCKED: tracked file name(s) match" "S3CRET-VALUE-83"
git -C "$nm" rm -rq --cached dir-S3CRET-VALUE-83; rm -r "$nm/dir-S3CRET-VALUE-83"
# Anchored patterns match a name by its components, not only the whole path.
mkdir -p "$nm/d"; touch "$nm/d/S3CRET-VALUE-84"; git -C "$nm" add d
printf '^S3CRET-VALUE-84$\n' > "$list"
# [anchored-name-in-subdirectory — new: fails on 5133d93 (clean); mutants that fail it: M68, M75]
LEAK_CHECK_REPO="$nm" expect anchored-name-in-subdirectory 1 "BLOCKED: tracked file name(s) match" "S3CRET-VALUE-84"
git -C "$nm" rm -rq --cached d; rm -r "$nm/d"
mkdir -p "$nm/d"; ln -s TARGET-86 "$nm/d/S3CRET-VALUE-85"; git -C "$nm" add d
printf '^S3CRET-VALUE-85$\nTARGET-86\n' > "$list"
# [anchored-link-name-not-printed — new: fails on 5133d93 (clean); mutants that fail it: M73, M76]
LEAK_CHECK_REPO="$nm" expect anchored-link-name-not-printed 1 "BLOCKED: tracked file name(s) match" "S3CRET-VALUE-85"
git -C "$nm" rm -rq --cached d; rm -r "$nm/d"
at "$nm"
# A type change in the work tree, either way, as `git commit -a` would carry it.
echo clean2 > "$nm/ok2.txt"; git -C "$nm" add ok2.txt
rm "$nm/ok2.txt"; ln -s S3CRET-VALUE-87 "$nm/ok2.txt"
# [type-change-file-to-link — new: fails on 5133d93 (clean); mutants that fail it: M77]
LEAK_CHECK_REPO="$nm" exact=1 expect type-change-file-to-link 1 "ok2.txt" "S3CRET-VALUE-87"
rm "$nm/ok2.txt"; echo clean2 > "$nm/ok2.txt"
rm "$nm/tidy-link"; echo S3CRET-VALUE-88 > "$nm/tidy-link"
# [type-change-link-to-file — new: fails on 5133d93 (clean); mutants that fail it: none (read twice: by the type-change pass and by the plain-file branch, so M77 and M80 each leave the other)]
LEAK_CHECK_REPO="$nm" exact=1 expect type-change-link-to-file 1 "tidy-link" "S3CRET-VALUE-88"
rm "$nm/tidy-link"; ln -s ok.txt "$nm/tidy-link"
# A link path holding a newline is printed quoted, never as a line of its own.
ln -s S3CRET-VALUE-89 "$nm/nl"$'\n'"::warning::x"; git -C "$nm" add -A
# [link-path-control-chars-quoted — new: fails on 5133d93 (clean); mutants that fail it: M69, M78]
LEAK_CHECK_REPO="$nm" expect link-path-control-chars-quoted 1 "BLOCKED symlink target in:" $'\n::warning::x'
git -C "$nm" rm -q --cached "nl"$'\n'"::warning::x"; rm "$nm/nl"$'\n'"::warning::x"
# A content hit whose path git quotes (it holds a quote): the name is checked
# raw, not in git's quoted form, so an anchored pattern still withholds it.
mkdir -p "$nm/S3CRET-VALUE-90"; echo S3CRET-VALUE-91 > "$nm/S3CRET-VALUE-90/a\"b.txt"
git -C "$nm" add S3CRET-VALUE-90
printf '^S3CRET-VALUE-90$\nS3CRET-VALUE-91\n' > "$list"
# [quoted-name-in-content-list-not-printed — new: fails on 5133d93 (prints the path); mutants that fail it: M74, M76, M79]
LEAK_CHECK_REPO="$nm" expect quoted-name-in-content-list-not-printed 1 "BLOCKED: tracked file name(s) match" "S3CRET-VALUE-90"
git -C "$nm" rm -rq --cached S3CRET-VALUE-90; rm -r "$nm/S3CRET-VALUE-90"
at "$nm"
# core.symlinks=false (Git for Windows): a link checked out as a plain file
# holding its target; editing it changes what `git commit -a` commits.
git -C "$nm" config core.symlinks false
rm "$nm/tidy-link"; printf 'S3CRET-VALUE-92' > "$nm/tidy-link"
# [symlinks-false-link-file-edited — new: fails on 5133d93 (clean); mutants that fail it: M69, M80]
LEAK_CHECK_REPO="$nm" exact=1 expect symlinks-false-link-file-edited 1 "tidy-link" "S3CRET-VALUE-92"
git -C "$nm" config --unset core.symlinks
rm "$nm/tidy-link"; ln -s ok.txt "$nm/tidy-link"
# The names cannot be listed: refused, never read as no names.
mkdir -p "$F/nogit"
# shellcheck disable=SC2016 # $@ and $a belong to the fake git
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = -s ] && exit 1; done\nexec %s "$@"\n' "$(command -v git)" > "$F/nogit/git"
chmod +x "$F/nogit/git"
# [names-unreadable-refused — new: fails on 5133d93 (clean); mutants that fail it: M72]
PATH="$F/nogit:$PATH" LEAK_CHECK_REPO="$nm" expect names-unreadable-refused 2 "could not read the tracked file names, symlink targets or type changes" "S3CRET-VALUE-42"

# no blocklist at all is an explicit, announced skip
at "$repo"
list="$F/absent.txt"
expect no-blocklist 0 "no blocklist at"

# mktemp failing (a full or read-only TMPDIR) is a refusal, never a clean: a
# fake mktemp on PATH fails on its Nth call (1: the blocklist copy, 2: the
# stderr capture, 3: the names list) and runs the real one otherwise.
mkdir -p "$F/mkt"
cat > "$F/mkt/mktemp" <<MKT
#!/bin/sh
n=\$(( \$(cat "$F/mkt/count" 2>/dev/null || echo 0) + 1 ))
echo "\$n" > "$F/mkt/count"
[ "\$n" = "\$FAKE_MKTEMP_FAIL" ] && exit 1
exec $(command -v mktemp) "\$@"
MKT
chmod +x "$F/mkt/mktemp"
for n in 1 2 3; do
  at "$repo"
  rm -f "$F/mkt/count"
  # [mktemp-failure-call-1 — regression: holds on 883f6bd; mutants that fail it: M55]
  # [mktemp-failure-call-2 — new: fails on 883f6bd (one mktemp call only); mutants that fail it: M55]
  # [mktemp-failure-call-3 — new: fails on 5133d93 (two mktemp calls only); mutants that fail it: M55]
  FAKE_MKTEMP_FAIL=$n PATH="$F/mkt:$PATH" expect "mktemp-failure-call-$n" 2 "leak-check: mktemp failed" "$secret"
done

echo "leak-check fixtures: $pass passed, $fail failed, $skip skipped"
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
