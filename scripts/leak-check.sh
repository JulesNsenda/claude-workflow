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
#   # scans the work tree of the current directory, which must belong to the
#   # repo this script lives in (any of its linked worktrees will do);
#   # LEAK_CHECK_REPO=<path> names another repo on purpose, and then the current
#   # directory must be inside that very tree (run from it).
#   # The caller's git environment (GIT_DIR, GIT_WORK_TREE, GIT_INDEX_FILE, ...)
#   # has no effect on what is scanned, except that a GIT_DIR or GIT_COMMON_DIR
#   # naming another repo than the current directory's, or a GIT_WORK_TREE
#   # naming another tree, is refused (exit 2), and a hook's temporary index
#   # (GIT_INDEX_FILE, with GIT_OBJECT_DIRECTORY and the alternates) is read, as
#   # an extra pass. That index must name a file, and a relative one with GIT_DIR
#   # set is refused outside the top of the work tree, where git and this script
#   # could read different files; so is a hook run from a subdirectory with
#   # GIT_WORK_TREE or a relative GIT_DIR (the tree it names is the subdirectory).
#
# Output discipline: on a hit, print FILE NAMES ONLY — never the matched
# content and never the patterns (CI logs are public).

set -euo pipefail
# A `cd` that honours CDPATH prints the directory it chose and can land in another
# repo's .git: ids() below cds to a relative common dir such as .git.
unset CDPATH

# With no argument, no LEAK_BLOCKLIST_FILE and no HOME there is nowhere to look:
# set -u used to stop here with a bash error and exit 1, which reads as BLOCKED.
if [[ -z "${1:-}" && -z "${LEAK_BLOCKLIST_FILE:-}" && -z "${HOME:-}" ]]; then
  echo "leak-check: HOME is unset or empty, so there is no default blocklist to read — nothing was checked. Pass the blocklist as an argument or set LEAK_BLOCKLIST_FILE." >&2
  exit 2
fi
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
#   saved on Windows, or a pasted secret) would otherwise match nothing. So is a
#   UTF-8 byte-order mark at the start (an editor's "UTF-8 with BOM"): it became
#   part of the first pattern, which then matched nothing (measured: a list
#   whose only pattern carried one reported clean over a matching file).
# - Blank lines are dropped (an empty pattern matches every file), and a
#   blocklist with no pattern left is an error: matching nothing is not clean.
pats=$(mktemp) || { echo "leak-check: mktemp failed" >&2; exit 2; }
trap 'rm -f "$pats"' EXIT
err=$(mktemp) || { echo "leak-check: mktemp failed" >&2; exit 2; }
trap 'rm -f "$pats" "$err"' EXIT
lst=$(mktemp) || { echo "leak-check: mktemp failed" >&2; exit 2; }
# The EXIT trap disarms the signal trap first: a signal after the verdict must
# neither turn a printed BLOCKED or clean into exit 2 nor cut the cleanup short
# (the copy in $pats is the private blocklist).
trap 'trap "" INT TERM HUP; rm -f "$pats" "$err" "$lst"' EXIT
# Interrupted (Ctrl-C, a CI cancel), the run checked nothing: say so, and leave
# through the EXIT trap so the temp files go too.
trap 'echo "leak-check: interrupted, so nothing was checked — not a clean result." >&2; exit 2' INT TERM HUP
bom=$(printf '\357\273\277')
# Every line, and any number of marks: a list joined with `cat a b` can carry
# one at the start of a later line. Only grep's "no lines left" (1) is allowed;
# a failed tr or sed could leave a truncated list whose lost patterns read clean.
set +e
tr -d '\r' < "$list" | LC_ALL=C sed "s/^\($bom\)*//" | grep -v '^[[:space:]]*$' > "$pats"
ps=("${PIPESTATUS[@]}")
set -e
if [[ ${ps[0]} -ne 0 || ${ps[1]} -ne 0 || ${ps[2]} -gt 1 ]]; then
  echo "leak-check: could not read the blocklist at $list, so nothing was checked — not a clean result." >&2
  exit 2
fi
if [[ ! -s "$pats" ]]; then
  echo "leak-check: the blocklist at $list has no patterns — nothing was checked, not a clean result." >&2
  exit 2
fi
# Everything above read no git state, so a bad environment cannot turn a skip or
# a blocklist error into a different answer. What follows is one git
# environment for the rest of the run, and not the caller's.

# The GIT_* variables that survive a clear. GIT_CONFIG* carries safe.directory in
# containers and CI (dropping it turned working runs into "dubious ownership"
# refusals); the transport variables (GIT_SSH*, GIT_ASKPASS, GIT_TERMINAL_PROMPT,
# GIT_HTTP_*, GIT_SSL_*, GIT_PROXY_*) are what a partial clone fetches missing
# blobs over; GIT_CEILING_DIRECTORIES and GIT_DISCOVERY_ACROSS_FILESYSTEM only
# bound where discovery looks, and the identity checks below still decide which
# repo is scanned.
kept_git_var() {
  case $1 in
    GIT_CONFIG*|GIT_CEILING_DIRECTORIES|GIT_DISCOVERY_ACROSS_FILESYSTEM) ;;
    GIT_SSH|GIT_SSH_COMMAND|GIT_SSH_VARIANT|GIT_ASKPASS|GIT_TERMINAL_PROMPT) ;;
    GIT_HTTP_*|GIT_SSL_*|GIT_PROXY_*) ;;
    *) return 1 ;;
  esac
}
# clear_git_env: unset every other exported GIT_*, then pin two. `${!GIT_@}`
# rather than `git rev-parse --local-env-vars`: that list, on git 2.43.0, has
# neither GIT_LITERAL_PATHSPECS nor the other pathspec variables.
# GIT_NO_REPLACE_OBJECTS is set, not just cleared: a `git replace` of a leaking
# blob hides it from the --cached pass otherwise. GIT_TRACE2, _PERF and _EVENT
# are set to 0: trace2 targets in a global or system config (trace2.normalTarget
# = 2 and the like, measured on git 2.43.0) write to stderr on every git command,
# which the stderr rule below would read as an error, and a variable of the same
# name set to 0 turns each target off.
clear_git_env() {
  local v
  for v in ${!GIT_@}; do
    kept_git_var "$v" || unset "$v"
  done
  export GIT_NO_REPLACE_OBJECTS=1 GIT_TRACE2=0 GIT_TRACE2_PERF=0 GIT_TRACE2_EVENT=0
}
# ids PREFIX DIR: set PREFIX_top, PREFIX_git and PREFIX_common to the canonical
# top of the work tree, git dir and common dir of the repo holding DIR, or
# return 1 if git cannot say. One `rev-parse` per field, each output taken
# whole, so a path may hold anything but a trailing newline. The common dir is
# the one that needs `cd -P`: git prints it relative to DIR ("../.git" below the
# top), and a logical cd resolves that `..` against a symlinked DIR's parent,
# which was measured to land in another repo and make two repos "match"
# (fixture symlinked-dir-into-script-repo, mutant M3). The top and the git dir
# come absolute; they are canonicalised only so that a message prints one
# spelling of a path. Comparisons are `-ef`, which does not care how a path is
# spelled.
ids() {
  # locals are _-prefixed: printf -v sets the caller's names, and a local of the same name would shadow them
  local _d=$2 _t _g _c
  _t=$(git -C "$_d" rev-parse --show-toplevel 2>/dev/null) || return 1
  _g=$(git -C "$_d" rev-parse --absolute-git-dir 2>/dev/null) || return 1
  _c=$(git -C "$_d" rev-parse --git-common-dir 2>/dev/null) || return 1
  _t=$(cd -P -- "$_t" 2>/dev/null && pwd -P) || return 1
  _g=$(cd -P -- "$_g" 2>/dev/null && pwd -P) || return 1
  _c=$(cd -P -- "$_d" 2>/dev/null && cd -P -- "$_c" 2>/dev/null && pwd -P) || return 1
  printf -v "${1}_top" %s "$_t"; printf -v "${1}_git" %s "$_g"; printf -v "${1}_common" %s "$_c"
}
# isabs PATH: is it absolute for the shell running this? `/…` always; a drive
# letter (C:/…, C:\…) or a UNC path (\\host\…) only under msys/cygwin, where
# git prints them: on Linux `C:/idx` is a relative name, and counting it
# absolute read the wrong file (measured: a hook index named C:/idx was taken
# for an absolute path and never joined to $PWD).
isabs() {
  case $1 in
    /*) return 0 ;;
    [A-Za-z]:[\\/]*|\\\\*) case ${OSTYPE:-} in msys*|cygwin*) return 0 ;; esac ;;
  esac
  return 1
}
# The names ids() and grep_pass() assign through printf -v and that are read
# below, assigned once here so that a reader (and shellcheck) can see them. A
# field that is set and never read (want_git) is left out, to keep SC2034 quiet.
cwd_top='' cwd_git='' cwd_common='' env_top='' env_git='' env_common=''
want_top='' want_common=''
files='' wfiles='' hfiles='' rc=1 wrc=1 hrc=1
# GIT_DIR, GIT_WORK_TREE and GIT_COMMON_DIR choose a repo or a tree. They are
# recorded first, resolved by git under the caller's environment, and compared
# below with what discovery finds once they are gone; recording first means a bad
# one is reported as that, not as a grep failure.
envset=0 envwt=${GIT_WORK_TREE:+1}
if [[ -n "${GIT_DIR:-}${GIT_WORK_TREE:-}${GIT_COMMON_DIR:-}" ]]; then
  envset=1
  if ! ids env .; then
    echo "leak-check: the git environment (GIT_DIR / GIT_WORK_TREE / GIT_COMMON_DIR) names no repo from $PWD, so nothing was checked — not a clean result. Unset them." >&2
    exit 2
  fi
fi
# The caller's index, resolved while the caller's environment and directory are
# still whole. A pre-commit hook's temporary index (GIT_INDEX_FILE) can hold
# content that neither the real index nor the work tree does: a path
# `git rm --cached` and then re-created with new content, committed with
# `git commit -- path`; an index a tool built for itself. Only git knows where a
# relative GIT_INDEX_FILE (or GIT_OBJECT_DIRECTORY) points from here: from the
# top of a work tree git found by discovery, but from the current directory when
# GIT_DIR is set, as in a linked-worktree hook (measured, git 2.43.0). So git is
# asked, `rev-parse --git-path`, and the answer (relative to the current
# directory) is made absolute (the file is checked below). The join to $PWD is
# what lets the passes, run with GIT_DIR cleared, read the file the commit
# reads: git would otherwise resolve a relative path from the top (fixture
# pre-commit-hook-relative-index-from-subdir, mutant M13). The object
# directory's answer is not joined: from the top it resolves the same where the
# passes run, and from any other directory git cannot use a relative one at all
# (measured: `fatal: not a git repository` from a subdirectory), so that lookup
# fails and the run is refused (fixture relative-object-directory-from-subdir): a
# relative answer fails closed, so it needs no join. A relative
# GIT_ALTERNATE_OBJECT_DIRECTORIES is carried as it is and git resolves it from
# its own working directory (the top); from another directory the entries it
# names are unreadable, which is an error, not a clean.
# Two cases are refused outright. A newline in either variable: `$(…)` strips a
# trailing one, and the stripped name is another file (measured: it re-read the
# real index). And a relative GIT_INDEX_FILE / GIT_OBJECT_DIRECTORY with GIT_DIR
# set, in a directory other than the top (checked below, once the top is known):
# git resolves the path from the current directory, so a hook that changed into
# a subdirectory reads a same-named file there, and the commit the top's.
hidx='' hobj='' halt=${GIT_ALTERNATE_OBJECT_DIRECTORIES:-} hrel=0 hok=1 hname=${GIT_INDEX_FILE:-}
if [[ -n "${GIT_INDEX_FILE:-}" ]]; then
  case ${GIT_INDEX_FILE}${GIT_OBJECT_DIRECTORY:-} in
    *$'\n'*)
      echo "leak-check: GIT_INDEX_FILE or GIT_OBJECT_DIRECTORY holds a newline, so which file git reads cannot be told — nothing was checked, not a clean result." >&2
      exit 2 ;;
  esac
  if [[ -n "${GIT_DIR:-}" ]] && { ! isabs "$GIT_INDEX_FILE" || { [[ -n "${GIT_OBJECT_DIRECTORY:-}" ]] && ! isabs "$GIT_OBJECT_DIRECTORY"; }; }; then
    hrel=1
  fi
  hidx=$(git rev-parse --git-path index 2>/dev/null) || hok=0
  isabs "$hidx" || hidx=$PWD/$hidx
  if [[ -n "${GIT_OBJECT_DIRECTORY:-}" ]]; then
    hobj=$(git rev-parse --git-path objects 2>/dev/null) || hok=0
  fi
fi

# grep_pass FILES_VAR RC_VAR CMD…: one `git grep` pass. Its stderr goes to $err,
# never to the output (it can echo a pattern). rc is git's, except that a pass
# which exited 1 ("no match") with a line on stderr that is not a `warning: `
# line becomes 4: an index entry whose blob cannot be read prints "error: …" and
# exits 1 on git 2.43.0, which used to read as clean. Warnings (a deprecated
# core.fsyncObjectFiles, an unreadable $HOME) must not turn a clean run into a
# refusal, and a hit (rc 0) stands whatever else was printed. The messages are
# pinned with LANGUAGE=C and LC_MESSAGES=C so that the `warning: ` prefix is the
# one tested. Measured on git 2.43.0 and glibc 2.39 with a real German catalog (a
# git.mo bound over /usr/share/locale/de, locale de_DE.UTF-8 from localedef):
# under LC_ALL=de_DE.UTF-8 LANGUAGE=de the warning reads "Warnung: …", and with
# LANGUAGE=C added it reads "warning: …" again (glibc gives LANGUAGE priority
# over LC_ALL and LC_MESSAGES unless the message locale is C; a C.UTF-8 locale
# counts as C there, so LANGUAGE=de printed English under LC_ALL=C.utf8 and only
# a non-C locale shows the effect; the same under LC_MESSAGES=de_DE.UTF-8).
# LC_ALL and LC_CTYPE are left alone: they decide what -i and the
# patterns match by, and a pin of them was measured to change a non-ASCII match
# (fixture non-ascii-case-fold).
grep_pass() {
  # locals are _-prefixed: printf -v sets the caller's names, and a local of the same name would shadow them
  local _f=$1 _r=$2 _o _c=0
  shift 2
  _o=$(export LANGUAGE=C LC_MESSAGES=C; "$@" 2>"$err") || _c=$?
  if [[ $_c -eq 1 && -s "$err" ]] && grep -qv '^warning: ' "$err"; then _c=4; fi
  printf -v "$_f" %s "$_o"; printf -v "$_r" %s "$_c"
}
rcdesc() { if [[ $1 -eq 4 ]]; then echo "exit 1, with error output"; else echo "exit $1"; fi; }

# The clear: every exported GIT_* not kept goes, so none of them can point the
# scan at another tree or narrow it. Each of these gave a false "clean" on git
# 2.43.0 while it was honoured, and has a fixture: GIT_DIR plus GIT_WORK_TREE
# naming another repo, GIT_COMMON_DIR naming another repo's common dir,
# GIT_INDEX_FILE naming an index with fewer paths, and GIT_LITERAL_PATHSPECS.
# Residual, accepted: whoever sets the environment controls the run anyway. An
# exported shell function named `unset` or `git`, or BASH_ENV, runs before any
# line of this script can defend against it.
clear_git_env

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
# "The same repo" is the same git common dir, not the same work-tree path: a
# linked worktree has its own top level but shares the common dir with the main
# clone, and a run from either is a run of this repo's guard. A submodule or any
# other repo has a common dir of its own. That holds for the script-side default
# only: LEAK_CHECK_REPO names a tree on purpose, so it must be THIS tree, and a
# sibling worktree is refused; there the common dirs must agree as well as the
# tops, because a repo whose core.worktree points at the named tree has that
# tree as its top and another repo's index (measured: show-toplevel then names
# the core.worktree tree, while the passes read the cwd's own repo). The passes
# run from the current directory, so they read the repo discovery finds there
# and no second discovery from the top is needed. Measured with core.worktree
# elsewhere (git 2.43.0): from the repo's own directory `--cached` reads that
# repo's index, the work-tree pass reads the tree core.worktree names (what git
# itself calls its work tree), and `ls-files` lists that index, so a pass needs
# no help to reach the right repo; what the identity checks still decide is
# whether that repo is the one to scan, and the common-dir compare does. Every comparison is
# `-ef` (the same directory), not a string compare, so a symlinked or
# differently spelled path is no mismatch and a prefix is no match.
if ! ids cwd .; then
  echo "leak-check: $(pwd) is not inside a git work tree, so nothing was checked — not a clean result." >&2
  exit 2
fi
if [[ -n "${LEAK_CHECK_REPO:-}" ]]; then
  if ! ids want "$LEAK_CHECK_REPO"; then
    echo "leak-check: LEAK_CHECK_REPO=$LEAK_CHECK_REPO is not inside a git work tree, so nothing was checked — not a clean result." >&2
    exit 2
  fi
else
  # The script's own file, or nothing: fed on stdin (`bash < leak-check.sh`)
  # BASH_SOURCE is empty, and set -u would stop the run with a bash error.
  src=${BASH_SOURCE[0]:-}
  if [[ -z "$src" || ! -f "$src" ]]; then
    echo "leak-check: cannot find this script's own file (run from stdin?), so it cannot tell which repo it should scan — nothing was checked. Run it as a file, or set LEAK_CHECK_REPO to the repo to scan." >&2
    exit 2
  fi
  # A symlink to the guard (a hook, a PATH entry) names the repo of its
  # target, not of the link. readlink without -f (old macOS lacks it); a
  # relative target is joined to the link's physical directory. 64 hops is
  # above every OS limit (Linux 40, macOS 32), so only a loop reaches it.
  # A newline in a path is refused, never read: $(...) strips trailing
  # newlines, so `dir/lc<NL>` would resolve as `dir/lc`, another file.
  nl="leak-check: a newline in the path to this script, so it cannot tell which repo it should scan — nothing was checked. Set LEAK_CHECK_REPO to the repo to scan."
  if [[ "$src" == *$'\n'* ]]; then echo "$nl" >&2; exit 2; fi
  hops=0
  while [[ -L "$src" ]]; do
    if (( ++hops > 64 )); then
      echo "leak-check: more than 64 symlinks lead to this script (a loop?), so it cannot tell which repo it should scan — nothing was checked. Set LEAK_CHECK_REPO to the repo to scan." >&2
      exit 2
    fi
    t=$(readlink -- "$src" && echo .) || t=''
    t=${t%.}; t=${t%$'\n'}
    if [[ "$t" == *$'\n'* ]]; then echo "$nl" >&2; exit 2; fi
    if [[ -z "$t" ]]; then
      echo "leak-check: cannot read the symlink $src that leads to this script, so it cannot tell which repo it should scan — nothing was checked. Set LEAK_CHECK_REPO to the repo to scan." >&2
      exit 2
    fi
    if [[ "$t" != /* ]]; then t="$(cd -P -- "$(dirname -- "$src")" && pwd -P)/$t"; fi
    src=$t
  done
  if ! ids want "$(dirname -- "$src")"; then
    echo "leak-check: this script is not inside a git work tree, so it cannot tell which repo it should scan — nothing was checked. Set LEAK_CHECK_REPO to the repo to scan." >&2
    exit 2
  fi
fi
# The caller's GIT_DIR / GIT_COMMON_DIR / GIT_WORK_TREE must have named the repo
# and the tree discovery finds: the git dir, the common dir (a per-worktree
# GIT_DIR of a sibling worktree has the same common dir; GIT_COMMON_DIR changes
# only that) and, when GIT_WORK_TREE is set, the top of the work tree (a
# GIT_WORK_TREE alone changes only that, and `GIT_WORK_TREE=<elsewhere> git
# commit -a` commits the other tree). The tree is not compared when only GIT_DIR
# is set: git then takes the current directory itself for the top, so a hook
# that changed into a subdirectory has an env top that differs from discovery's
# (measured), and that is no other tree. Git hands a hook GIT_WORK_TREE=. after
# an explicit `--git-dir=.git --work-tree=.`, and only GIT_DIR=.git after
# `--work-tree=<dir>` in a main tree (measured, git 2.43.0); in a linked worktree
# `--work-tree=<dir>` gives GIT_WORK_TREE=. too. A hook that
# changes into a subdirectory is refused, in a linked worktree here (GIT_DIR is
# absolute there, and the tree it names is the subdirectory), in a main tree by
# the lookup above (the relative GIT_DIR names no repo from the subdirectory).
# Both fail closed; the hook must run from the top. Hooks at the top agree with
# discovery and are scanned (fixture pre-commit-hook-git-dir-work-tree-at-top,
# mutant M47).
if [[ $envset -eq 1 ]]; then
  if ! [[ "$env_git" -ef "$cwd_git" && "$env_common" -ef "$cwd_common" ]] \
    || { [[ -n "$envwt" ]] && ! [[ "$env_top" -ef "$cwd_top" ]]; }; then
    echo "leak-check: the git environment (GIT_DIR / GIT_WORK_TREE / GIT_COMMON_DIR) selects $env_git (common dir $env_common, work tree $env_top), but the current directory belongs to $cwd_git (common dir $cwd_common, work tree $cwd_top) — nothing was checked, not a clean result. Unset them, or run from the tree they name." >&2
    exit 2
  fi
fi
# A relative GIT_INDEX_FILE / GIT_OBJECT_DIRECTORY with GIT_DIR set is read from
# the current directory by git, not from the top (see above): only at the top do
# the two agree.
if [[ $hrel -eq 1 ]] && ! [[ "$PWD" -ef "$cwd_top" ]]; then
  echo "leak-check: GIT_INDEX_FILE (or GIT_OBJECT_DIRECTORY) is relative and GIT_DIR is set, but $PWD is not the top of the work tree ($cwd_top): git resolves such a path from the current directory, so which file the commit reads cannot be told — nothing was checked, not a clean result. Run from the top, or use an absolute path." >&2
  exit 2
fi
# The index must name a file, and git must have been able to say where: checked
# here, after the lookups of the repo above, so that a run outside any repo is
# reported as that and not as a bad GIT_INDEX_FILE. A missing file is refused,
# never read as an empty index.
if [[ -n "$hname" ]] && [[ $hok -ne 1 || ! -f "$hidx" ]]; then
  echo "leak-check: git could not resolve GIT_INDEX_FILE=$hname from $PWD (not in a work tree, a GIT_OBJECT_DIRECTORY it cannot use, or it names no file), so nothing was checked — not a clean result." >&2
  exit 2
fi
if ! [[ "$cwd_common" -ef "$want_common" ]] \
  || { [[ -n "${LEAK_CHECK_REPO:-}" ]] && ! [[ "$cwd_top" -ef "$want_top" ]]; }; then
  echo "leak-check: the current directory is in $cwd_top, but the repo to scan is $want_top — nothing was checked, not a clean result. Run from $want_top, or set LEAK_CHECK_REPO to scan $cwd_top on purpose. (Git dirs: $cwd_common, and $want_common for the repo to scan.)" >&2
  exit 2
fi
# One spelling of the git command and of the grep arguments for the count and
# all three passes, so they cannot drift apart (see the passes below for why
# each part is there; core.quotepath=false keeps a non-ASCII name raw in git's
# list, so the name check below sees the letters a pattern names, not octal).
g=(git -c core.fsmonitor=false -c core.quotepath=false)
ga=(--full-name -liE -f "$pats" -- ':(top)')
if ! nfiles=$("${g[@]}" ls-files -z -- ':(top)' | tr -cd '\0' | wc -c | tr -d ' '); then
  echo "leak-check: cannot list the tracked files of $cwd_top, so nothing was checked — not a clean result." >&2
  exit 2
fi
npats=$(wc -l < "$pats" | tr -d ' ')
if [[ "$nfiles" -eq 0 ]]; then
  echo "leak-check: $cwd_top has no tracked files, so nothing was checked — not a clean result." >&2
  exit 2
fi
echo "leak-check: scanning $nfiles tracked files in $cwd_top against $npats patterns"

# Two passes over this repo (three when the caller had an index), so the set
# searched is the set counted. git grep on the work tree reads only the files
# present there: a tracked file deleted locally, or left out by a sparse
# checkout, was counted but never read, though its committed content is exactly
# what would leak. --cached reads every index entry; the work-tree pass adds
# edits not yet staged, which `git commit -a` would carry. The third pass reads
# the caller's index (resolved above) with the same cleared environment but for
# the index and the object directories. All three run from the current
# directory with `:(top)` and `--full-name`, so a hit names a file relative to
# the top whatever directory this runs from. `-c core.fsmonitor=false`: a
# configured fsmonitor hook runs on every one of these commands, and anything it
# prints to stderr would be read as an error (measured: a global hook that wrote
# one line made every clean run a refusal). A hit in any pass blocks; an error in
# any fails (see grep_pass for what counts as one).
grep_pass files rc "${g[@]}" grep --cached "${ga[@]}"
grep_pass wfiles wrc "${g[@]}" grep "${ga[@]}"
# A plain `git commit` hands its hook the real index (GIT_INDEX_FILE=.git/index,
# measured on git 2.43.0): with no object directories of its own, that pass would
# read the same file over the same objects as the --cached pass, so it is skipped.
if [[ -n "$hidx" && -z "$hobj" && -z "$halt" && "$hidx" -ef "$cwd_git/index" ]]; then hidx=''; fi
if [[ -n "$hidx" ]]; then
  hargs=(GIT_INDEX_FILE="$hidx")
  [[ -z "$hobj" ]] || hargs+=(GIT_OBJECT_DIRECTORY="$hobj")
  [[ -z "$halt" ]] || hargs+=(GIT_ALTERNATE_OBJECT_DIRECTORIES="$halt")
  grep_pass hfiles hrc env "${hargs[@]}" "${g[@]}" grep --cached "${ga[@]}"
  if [[ $hrc -gt 1 ]]; then
    echo "leak-check: git grep over the index named by GIT_INDEX_FILE failed ($(rcdesc "$hrc")), so nothing was checked — not a clean result. Check the blocklist (a bad regex?) and GIT_INDEX_FILE (error text suppressed: it can echo a pattern)." >&2
    exit 2
  fi
fi
# The hook pass reaches this with 0 or 1 only (its errors exited above).
for r in "$wrc" "$hrc"; do
  if [[ $rc -le 1 && $r -gt 1 ]]; then rc=$r
  elif [[ $rc -eq 1 && $r -eq 0 ]]; then rc=0; fi
done
files=$(printf '%s\n%s\n%s\n' "$files" "$wfiles" "$hfiles" | grep -v '^$' | sort -u || true)

# A match with no file name to show is not a result either way.
if [[ $rc -eq 0 && -z "$files" ]]; then
  echo "leak-check: git grep reported a match but named no file, so nothing could be checked — not a clean result." >&2
  exit 2
fi

# Names and symlink targets. git grep reads file content only: a secret in a
# tracked file's NAME, or in a symlink's TARGET (the link's blob, which git grep
# skips in the index and the work tree alike, measured on git 2.43.0), was never
# read. Both come from each index the passes above read; a link's work-tree
# target too, and a path whose type changed in the work tree (a file swapped for
# a link or back, which `git commit -a` carries and the passes above read by its
# index type). A name is matched whole and by each path component, so an
# anchored pattern (^...$) matches a name in a subdirectory too. A matching name
# is never printed, from any list: printing it would print the secret.

# name_hit NAME: true if the whole path or any component matches, or if grep
# fails (then the name is withheld: the safe side).
name_hit() {
  local r=0
  grep -qiE -f "$pats" <<< "$1"$'\n'"${1//\//$'\n'}" 2>/dev/null || r=$?
  [[ $r -ne 1 ]]
}
# unquote NAME: git's C-quoted form of a path ("a\"b", "t\td", "c\001x") back
# to the raw name, so name_hit sees what a pattern names (git quotes a path
# holding a quote, a backslash or a control character, even with
# core.quotepath=false). Octal \NNN becomes \0NNN, the form printf %b reads.
unquote() {
  local q=$1
  if [[ $q != \"*\" ]]; then printf '%s' "$q"; return; fi
  q=${q:1:${#q}-2}
  q=${q//\\\"/\"}
  q=$(printf '%s' "$q" | sed 's/\\\([0-7][0-7][0-7]\)/\\0\1/g')
  printf '%b' "$q"
}
# target_hit TEXT: 0 match, 1 none, 2 error
target_hit() {
  local r=0
  grep -qiE -f "$pats" <<< "$1" 2>/dev/null || r=$?
  return "$r"
}
# lk and tf hold raw paths (a name can hold a newline, so no joined string);
# "${lk[@]+"${lk[@]}"}" keeps an empty array legal under set -u in bash < 4.4.
nhit=0; lk=(); tf=()
# names_links [ENV-PREFIX...]: sets nhit, appends to links; 2 if anything could
# not be read.
names_links() {
  local rec path sha t r ps
  "$@" "${g[@]}" ls-files -s -z --full-name -- ':(top)' > "$lst" 2>/dev/null || return 2
  set +e
  # One grep for every name and every component (a name holding a newline is
  # split, and both halves are still matched). Not inside $(...): PIPESTATUS
  # would then hold the assignment's status. The count goes through $err, free
  # once the grep passes are done; it says only whether any name matched.
  tr '\0' '\n' < "$lst" | cut -f2- | awk '{ print; gsub("/", "\n"); print }' \
    | LANGUAGE=C LC_MESSAGES=C grep -ciE -f "$pats" > "$err" 2>/dev/null
  ps=("${PIPESTATUS[@]}")
  set -e
  [[ ${ps[0]} -eq 0 && ${ps[1]} -eq 0 && ${ps[2]} -eq 0 && ${ps[3]} -le 1 ]] || return 2
  r=$(< "$err")
  [[ $r =~ ^[0-9]+$ ]] || return 2
  if [[ $r -gt 0 ]]; then nhit=1; fi
  while IFS= read -r -d '' rec; do
    [[ $rec == "120000 "* ]] || continue
    path=${rec#*$'\t'}; sha=${rec#120000 }; sha=${sha%% *}
    t=$("$@" "${g[@]}" cat-file blob "$sha" 2>/dev/null) || return 2
    if [[ -L "$cwd_top/$path" ]]; then
      t+=$'\n'$(readlink -- "$cwd_top/$path" 2>/dev/null) || return 2
    elif [[ -f "$cwd_top/$path" ]]; then
      # core.symlinks=false (Git for Windows' default) checks a link out as a
      # plain file holding its target; `git commit -a` commits that file's text
      # as the target, and diff-files calls the edit M, not T.
      t+=$'\n'$(cat -- "$cwd_top/$path" 2>/dev/null) || return 2
    fi
    r=0; target_hit "$t" || r=$?
    [[ $r -le 1 ]] || return 2
    [[ $r -eq 0 ]] || continue
    if name_hit "$path"; then nhit=1; else lk+=("$path"); fi
  done < "$lst"
}
# type_changes: paths whose work-tree type differs from the index (diff-files
# names them relative to the top). A link is read as a link, a file as content.
type_changes() {
  local path p t r
  "${g[@]}" diff-files -z --name-only --diff-filter=T -- ':(top)' > "$lst" 2>/dev/null || return 2
  while IFS= read -r -d '' path; do
    p="$cwd_top/$path"
    if [[ -L "$p" ]]; then
      t=$(readlink -- "$p" 2>/dev/null) || return 2
      r=0; target_hit "$t" || r=$?
    elif [[ -f "$p" ]]; then
      r=0; grep -qiE -f "$pats" -- "$p" 2>/dev/null || r=$?
    else
      continue
    fi
    [[ $r -le 1 ]] || return 2
    [[ $r -eq 0 ]] || continue
    if name_hit "$path"; then nhit=1
    elif [[ -L "$p" ]]; then lk+=("$path")
    else tf+=("$path"); fi
  done < "$lst"
}
if [[ $rc -le 1 ]]; then
  rnl=0
  names_links || rnl=$?
  if [[ $rnl -eq 0 && -n "$hidx" ]]; then names_links env "${hargs[@]}" || rnl=$?; fi
  if [[ $rnl -eq 0 ]]; then type_changes || rnl=$?; fi
  if [[ $rnl -ne 0 ]]; then
    echo "leak-check: could not read the tracked file names, symlink targets or type changes of $cwd_top, so nothing was checked — not a clean result." >&2
    exit 2
  fi
  # Withhold every listed path whose name matches; the rest are printed, a raw
  # path holding a control character in %q form (a newline would otherwise
  # start a line of its own, which CI can read as a workflow command). git's
  # own list is quoted by git already (core.quotepath=false: only control
  # characters, quotes and backslashes).
  shown=''
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    if name_hit "$(unquote "$f")"; then nhit=1; else shown+="$f"$'\n'; fi
  done <<< "$files"
  for f in "${tf[@]+"${tf[@]}"}"; do
    if [[ "$f" == *[[:cntrl:]]* ]]; then f=$(printf '%q' "$f"); fi
    shown+="$f"$'\n'
  done
  files=$(printf '%s' "$shown" | sort -u)
  shown=''
  for f in "${lk[@]+"${lk[@]}"}"; do
    if [[ "$f" == *[[:cntrl:]]* ]]; then f=$(printf '%q' "$f"); fi
    shown+="$f"$'\n'
  done
  links=$(printf '%s' "$shown" | sort -u)
  if [[ $nhit -gt 0 || -n "$links" || -n "$files" ]]; then rc=0; fi
fi

case $rc in
  0)
    if [[ -n "$files" ]]; then
      echo "leak-check: BLOCKED content found in:" >&2
      echo "$files" >&2
    fi
    if [[ -n "$links" ]]; then
      echo "leak-check: BLOCKED symlink target in:" >&2
      echo "$links" >&2
    fi
    if [[ $nhit -gt 0 ]]; then
      echo "leak-check: BLOCKED: tracked file name(s) match (names not shown: a name can hold the secret)" >&2
    fi
    echo "leak-check: (matches not shown on purpose — run 'git grep -iE -f <blocklist>' locally to see them)" >&2
    exit 1
    ;;
  1)
    echo "leak-check: clean ($nfiles files, $npats patterns)"
    ;;
  *)
    echo "leak-check: git grep failed ($(rcdesc "$rc")), so nothing was checked — not a clean result. Check the blocklist (empty? a bad regex?) and that this runs inside a git work tree (error text suppressed: it can echo a pattern)." >&2
    exit 2
    ;;
esac
