#!/usr/bin/env bash
#
# steps-selftest.sh — fixtures for scripts/tests/steps.sh, the runner
# that the moved CI fixture suites share. The runner holds no assertions of its
# own, but it decides whether a failed step is seen at all, so a runner that
# quietly passes everything would turn every suite green. Each case below
# builds a toy step directory, runs it, and asserts its own message, never only
# an exit status. STEPS_RUNNER=<file> tests another copy of the runner — a
# relative path is taken from the directory the selftest is started in — and
# that is how a mutant is checked: each guard deleted must fail the case that
# names it.
#
# What is tested is what the runner guarantees about each STEP; the steps.sh
# header (TRUST BOUNDARY, GIT) owns the list. What is NOT tested, on purpose, is
# the runner defending itself against the shell that starts it: the suites trust
# their caller's shell (steps.sh says why), and a partial defence would only
# mislead.
#
# Every toy sits at <tmp>/<case>/scripts/tests/toy.d/, so the repo root the
# runner derives from it is the toy's own <tmp>/<case>, and the runner under
# test can live anywhere. A toy step has the guard line the real suites use.
# A toy does not unset CDPATH itself: it is the runner's own unset that is
# under test.
#
# Usage, from anywhere:  bash scripts/tests/steps-selftest.sh [--nested]
#
# --nested is internal, for the selftest's own nested runs, and is not for a person:
# it stops after the first cases (the relative-STEPS_RUNNER cases start it, so
# that they do not start themselves). It is an argument, not an environment
# variable: an exported one that shortened a run would be inherited by every run
# started under it.

# The guard line and the messages quoted below contain a literal ${RUNNER_TEMP:-}
# that must reach the step or the assertion as text, so they are single-quoted on purpose.
# shellcheck disable=SC2016
unset CDPATH
set -u

nested=
case ${1:-} in
  '') ;;
  --nested) nested=1 ;;
  *) echo "usage: steps-selftest.sh (no arguments; --nested is internal)" >&2; exit 2 ;;
esac

root=$(cd "$(dirname "$0")/../.." && pwd) || { echo "steps-selftest: cannot find the repo root" >&2; exit 2; }
self=$root/scripts/tests/${0##*/}
runner=${STEPS_RUNNER:-$root/scripts/tests/steps.sh}
[ -r "$runner" ] || { echo "steps-selftest: no runner at $runner" >&2; exit 2; }
# Absolute, because every toy runs from $T: a path relative to where this was
# started would stop resolving, every case would fail, and every mutant would
# read as caught.
runner_dir=$(cd "$(dirname "$runner")" && pwd -P) || { echo "steps-selftest: cannot resolve $runner" >&2; exit 2; }
runner=$runner_dir/${runner##*/}
T=$(mktemp -d) || { echo "steps-selftest: mktemp failed" >&2; exit 2; }
trap 'rm -rf "${T:?}"' EXIT
# The toys must not inherit the caller's git state (a hook exports GIT_DIR /
# GIT_INDEX_FILE) or global config, and git must not look above the temp dir.
for v in $(compgen -e); do case $v in GIT_*) unset "$v" ;; esac; done
# Nor may the toys' repos read the global excludes and attributes files or a
# template directory, so this selftest has a global config file of its own. Its
# setup deliberately copies the runner's (the GIT paragraph of the steps.sh
# header; git 2.32 or later) rather than sharing it, because the test must not
# depend on the code it tests. The prefix in gitcfg keeps the caller's own config
# out of the writes.
gitcfg() { GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git config --file "$T/gitconfig" "$1" "$2"; }
mkdir "$T/git-template" || { echo "steps-selftest: cannot create $T/git-template" >&2; exit 2; }
if ! { gitcfg core.excludesFile /dev/null \
  && gitcfg core.attributesFile /dev/null \
  && gitcfg init.templateDir "$T/git-template"; }; then
  echo "steps-selftest: cannot write $T/gitconfig" >&2; exit 2
fi
export GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_CONFIG_NOSYSTEM=1 GIT_ATTR_NOSYSTEM=1
export GIT_CEILING_DIRECTORIES="$T"

pass=0; fail=0
ok() { echo "ok   $1"; pass=$((pass + 1)); }
ko() { echo "FAIL $1: $2"; fail=$((fail + 1)); }

# mk CASE — an empty toy step directory for CASE
mk() { mkdir -p "$T/$1/scripts/tests/toy.d"; }
# line1 SUITE NAME — the guard line every step starts with
line1() {
  printf '[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/%s.sh %s" >&2; eval '"'"'return 2'"'"' 2>/dev/null || exit 2; }\n' "$1" "$2"
}
# step CASE NN NAME — a step file with the right line 1; its body arrives on stdin
step() {
  { line1 toy "$3"; cat; } > "$T/$1/scripts/tests/toy.d/$2-$3.sh"
}

# run CASE [ARGS...] — leaves the toy's combined output in $out, status in $rc.
# Runs from $T, with a relative directory, to prove the runner finds its own root.
run() {
  local c=$1; shift
  rc=0
  out=$(cd "$T" && bash "$runner" "$c/scripts/tests/toy.d" "$@" 2>&1) || rc=$?
}

# expect NAME WANT_RC WANT_TEXT [UNWANTED_TEXT] — against the last run
expect() {
  if [ "$rc" -ne "$2" ]; then ko "$1" "exit $rc, want $2: $out"; return; fi
  case $out in *"$3"*) ;; *) ko "$1" "message not found: $3: $out"; return ;; esac
  if [ -n "${4:-}" ]; then
    case $out in *"$4"*) ko "$1" "output has: $4: $out"; return ;; esac
  fi
  ok "$1"
}
# has NAME TEXT / lacks NAME TEXT — a further message check on the last run
has() { case $out in *"$2"*) ok "$1" ;; *) ko "$1" "message not found: $2: $out" ;; esac; }
lacks() { case $out in *"$2"*) ko "$1" "output has: $2: $out" ;; *) ok "$1" ;; esac; }

# ---- what a step's exit status means ----------------------------------------

# a step that exits non-zero fails, the others still run, the run fails
mk exit1
step exit1 01 a <<'EOF'
echo marker-a
exit 1
EOF
step exit1 02 b <<'EOF'
echo marker-b
EOF
run exit1
expect exit-1-is-fail 1 "FAIL (exit 1)"
has other-steps-still-run "marker-b"
has summary-counts-the-failure "toy: 1 passed, 1 failed"

# the exit status is the step's own
mk exit3
step exit3 01 a <<'EOF'
exit 3
EOF
run exit3
expect exit-3-reported 1 "FAIL (exit 3)"

# The nested run (the relative STEPS_RUNNER case, at the end) needs only the
# cases above, and stops here, so it does not run the whole selftest again. It is
# asked to by its --nested argument, never by the environment.
if [ -n "$nested" ]; then
  echo "steps-selftest (nested): $pass passed, $fail failed"
  [ "$fail" -eq 0 ]
  exit
fi

# CI semantics by construction: the step is `bash -e <file>`, so the shell is
# the one CI's step had, whatever the body does to it.
# a BARE failing command ends the step: errexit holds, as in CI. Without it,
# "reached" prints and the step passes.
mk errexit
step errexit 01 a <<'EOF'
echo before
false
echo reached
EOF
run errexit
expect bare-failure-ends-step 1 "FAIL (exit 1)" "reached"
has errexit-ran-the-body "before"

# `set +e` in the body turns errexit off for the rest of the file; a failing
# LAST command still decides the exit status, as it did in CI
mk set-plus-e
step set-plus-e 01 a <<'EOF'
set +e
echo before
false
echo reached
false
EOF
run set-plus-e
expect set-plus-e-then-failing-last-command 1 "FAIL (exit 1)"
has set-plus-e-ran-on-after-a-failure "reached"

# a top-level `return` is an error in a file run as `bash -e <file>`, as it was
# in CI's step script, and it ends the step as a failure
mk return
step return 01 a <<'EOF'
echo before
return
echo reached
EOF
run return
expect top-level-return-fails 1 "FAIL (exit" "reached"
has top-level-return-ran-the-body "before"

# the step runs with CI's shell: errexit on, no nounset, no pipefail
mk flags
step flags 01 a <<'EOF'
echo "status-at-start=$?"
case $- in *e*) echo errexit=on ;; *) echo errexit=off ;; esac
case $- in *u*) echo nounset=on ;; *) echo nounset=off ;; esac
case $(set +o) in *"set -o pipefail"*) echo pipefail=on ;; *) echo pipefail=off ;; esac
EOF
run flags
expect flags-pass 0 "errexit=on"
has line-1-leaves-the-status-at-zero "status-at-start=0"
has no-nounset "nounset=off"
has no-pipefail "pipefail=off"

# ---- the command line --------------------------------------------------------

# --list prints exactly the names, in file order (not alphabetical)
mk list
step list 01 zeta <<'EOF'
echo marker-zeta
EOF
step list 02 alpha-two <<'EOF'
echo marker-alpha
EOF
run list --list
if [ "$rc" -eq 0 ] && [ "$out" = "$(printf 'zeta\nalpha-two')" ]; then ok list-names-in-order; else ko list-names-in-order "exit $rc: $out"; fi
lacks list-runs-nothing "marker-"

# naming steps runs just those, in the order given
run list alpha-two zeta
expect select-steps 0 "marker-alpha" "FAIL"
case $out in *marker-alpha*marker-zeta*) ok select-keeps-given-order ;; *) ko select-keeps-given-order "$out" ;; esac
run list zeta
expect select-one-step 0 "toy: 1 passed, 0 failed" "marker-alpha"

# an all-pass run
run list
expect all-pass 0 "toy: 2 passed, 0 failed" "FAIL"
has step-header "== zeta"
has step-pass "PASS"

# an unknown name is an error, and nothing runs
run list nope
expect unknown-step 2 "unknown step: nope" "marker-"
run list zeta nope
expect unknown-step-among-known 2 "unknown step: nope" "marker-"
# --list is a mode of its own, not a name that can sit among others
run list --list zeta
expect list-with-a-name-is-not-a-listing 2 "unknown step: --list" "marker-"

# a name asked for twice would run one body twice and look like two steps
run list zeta zeta
expect cli-duplicate 2 "duplicate step: zeta" "marker-"
run list zeta alpha-two zeta
expect cli-duplicate-not-adjacent 2 "duplicate step: zeta" "marker-"

# ---- the step directory ------------------------------------------------------

# no steps: a run that ran nothing is not a pass, and neither is a listing of nothing
mk empty
run empty
expect no-steps 1 "no steps found"
run empty --list
expect no-steps-list 1 "no steps found"
# .shellcheckrc is the one file allowed beside the steps, and is not a step
printf 'shell=bash\n' > "$T/empty/scripts/tests/toy.d/.shellcheckrc"
run empty
expect shellcheckrc-is-not-a-step 1 "no steps found"
step empty 01 a <<'EOF'
echo marker-a
EOF
run empty
expect shellcheckrc-is-allowed 0 "toy: 1 passed, 0 failed"

# no directory, or not a directory
rc=0
out=$(cd "$T" && bash "$runner" 2>&1) || rc=$?
expect no-step-dir-argument 2 "usage: steps.sh"
rc=0
out=$(cd "$T" && bash "$runner" "$T/no-such-dir" 2>&1) || rc=$?
expect step-dir-missing 2 "usage: steps.sh"

# any other file is an error: it would never run, and nothing would say so
# stray NAME FILE... — put each FILE in the stray toy's step directory, run it,
# expect the refusal (the run stays in $out for a further has), then take the
# files out again
stray() {
  local name=$1 f; shift
  for f in "$@"; do printf 'echo marker-b\n' > "$T/stray/scripts/tests/toy.d/$f"; done
  run stray
  expect "$name" 2 "unexpected file in" "marker-"
  for f in "$@"; do rm "$T/stray/scripts/tests/toy.d/$f"; done
}
mk stray
step stray 01 a <<'EOF'
echo marker-a
EOF
stray unexpected-file notes.txt
has unexpected-file-names-it "notes.txt"
# a step-looking file without the NN- number
stray step-without-number b.sh
# a one-digit number
stray step-with-one-digit-number 1-b.sh
# a hidden file: a plain `*` does not see it
stray hidden-file .02-b.sh
has hidden-file-names-it ".02-b.sh"
# a step with no name
stray step-without-name 02-.sh
# a name with characters outside [A-Za-z0-9_-]
stray step-name-with-a-dot 02-b.c.sh
# a directory called like a step
mkdir "$T/stray/scripts/tests/toy.d/02-b.sh"
run stray
expect step-that-is-a-directory 2 "not a regular file" "marker-"
rmdir "$T/stray/scripts/tests/toy.d/02-b.sh"
run stray
expect strays-removed-run-is-clean 0 "toy: 1 passed, 0 failed"

# two steps with one name: --list would print it twice and a name could not pick one
mk dup
step dup 01 a <<'EOF'
echo marker-first
exit 1
EOF
step dup 02 a <<'EOF'
echo marker-second
EOF
run dup
expect duplicate-name 2 "duplicate step name: a" "marker-"
run dup --list
expect duplicate-name-list 2 "duplicate step name: a"

# two steps with one NN: the order would be left to the locale's collation, and
# nothing else says which of them is first
mk dupnum
step dupnum 01 a <<'EOF'
echo marker-first
exit 1
EOF
step dupnum 01 b <<'EOF'
echo marker-second
EOF
run dupnum
expect duplicate-number 2 "duplicate step number: 01" "marker-"
run dupnum --list
expect duplicate-number-list 2 "duplicate step number: 01"

# line 1 must be exactly the RUNNER_TEMP guard of that step: a step without it
# would run, by hand, with an empty RUNNER_TEMP
mk line1
printf 'echo marker-a\n' > "$T/line1/scripts/tests/toy.d/01-a.sh"
run line1
expect line-1-missing 2 "line 1 must be exactly" "marker-"
has line-1-says-what-it-wants '[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/toy.sh a" >&2; eval '"'"'return 2'"'"' 2>/dev/null || exit 2; }'
# bad_line1 NAME LINE — a step that is `echo marker-a` under the near miss LINE
# (a line 1 that is not exactly the guard) is refused, and does not run
bad_line1() {
  printf '%s\necho marker-a\n' "$2" > "$T/line1/scripts/tests/toy.d/01-a.sh"
  run line1
  expect "$1" 2 "line 1 must be exactly" "marker-"
}
bad_line1 line-1-names-another-step "$(line1 toy b)"
bad_line1 line-1-names-another-suite "$(line1 other a)"
# without the return, a sourced step would end the shell that sourced it
bad_line1 line-1-without-the-return '[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/toy.sh a" >&2; exit 2; }'
bad_line1 line-1-without-the-colon "$(line1 toy a | sed 's/:-}/-}/')"
# (the CR goes in through a variable: "$(...)"$'\r' is an "unexpected EOF" error in
# the bash 5.2.37 of Git Bash)
cr=$'\r'
bad_line1 line-1-with-a-cr "$(line1 toy a)$cr"
bad_line1 line-1-not-on-line-1 $'\n'"$(line1 toy a)"
{ line1 toy a; echo 'echo marker-a'; } > "$T/line1/scripts/tests/toy.d/01-a.sh"
run line1
expect line-1-right-runs 0 "toy: 1 passed, 0 failed"

# the suite name in line 1 is the step directory's own (other.d -> other.sh)
mkdir -p "$T/suite2/scripts/tests/other.d"
{ line1 other a; echo 'echo marker-a'; } > "$T/suite2/scripts/tests/other.d/01-a.sh"
rc=0
out=$(cd "$T" && bash "$runner" suite2/scripts/tests/other.d 2>&1) || rc=$?
expect suite-name-comes-from-the-directory 0 "other: 1 passed, 0 failed"
{ line1 toy a; echo 'echo marker-a'; } > "$T/suite2/scripts/tests/other.d/01-a.sh"
rc=0
out=$(cd "$T" && bash "$runner" suite2/scripts/tests/other.d 2>&1) || rc=$?
expect suite-name-in-line-1-must-match-the-directory 2 "line 1 must be exactly" "marker-"

# ---- line-1 behaviour (not a runner guard) ------------------------------------

# What line 1 does when a step is run by hand or sourced, and two other forms of
# it that the runner rejects (a colon guard and a plain return, below). These are
# not guards of the runner: the first group runs a toy step without the runner at
# all.

# a step run by hand has no RUNNER_TEMP, and stops on line 1 before it can
# touch anything. CI's own RUNNER_TEMP is removed from this one's environment.
mk direct
step direct 01 a <<'EOF'
echo marker-a
EOF
want_msg='run this through bash scripts/tests/toy.sh a'
rc=0
out=$(cd "$T" && env -u RUNNER_TEMP bash direct/scripts/tests/toy.d/01-a.sh 2>&1) || rc=$?
expect step-run-by-hand-without-runner-temp 2 "$want_msg" "marker-a"
rc=0
out=$(cd "$T" && env -u RUNNER_TEMP bash -e direct/scripts/tests/toy.d/01-a.sh 2>&1) || rc=$?
expect step-run-by-hand-with-errexit 2 "$want_msg" "marker-a"
rc=0
out=$(cd "$T" && RUNNER_TEMP='' bash -e direct/scripts/tests/toy.d/01-a.sh 2>&1) || rc=$?
expect step-run-by-hand-with-empty-runner-temp 2 "$want_msg" "marker-a"
# sourced, it returns from the file with 2 and the shell that sourced it goes on
rc=0
out=$(cd "$T" && env -u RUNNER_TEMP bash -c '. "$1"; echo "after-source rc=$?"' _ direct/scripts/tests/toy.d/01-a.sh 2>&1) || rc=$?
expect step-sourced-without-runner-temp 0 "after-source rc=2" "marker-a"
has step-sourced-says-why "$want_msg"
# with RUNNER_TEMP set, line 1 has no effect a moved body reads: the body runs, in either way
rc=0
out=$(cd "$T" && RUNNER_TEMP="$T/direct" bash -e direct/scripts/tests/toy.d/01-a.sh 2>&1) || rc=$?
expect step-run-by-hand-with-runner-temp 0 "marker-a" "$want_msg"
rc=0
out=$(cd "$T" && RUNNER_TEMP="$T/direct" bash -c '. "$1"; echo "after-source rc=$?"' _ direct/scripts/tests/toy.d/01-a.sh 2>&1) || rc=$?
expect step-sourced-with-runner-temp 0 "after-source rc=0" "$want_msg"
has step-sourced-with-runner-temp-ran-the-body "marker-a"

# a colon guard is rejected: it gives bash's own message, and does not return when sourced
bad_line1 line-1-is-the-colon-guard ': "${RUNNER_TEMP:?run this through bash scripts/tests/toy.sh a}"'
# a plain return is rejected: shellcheck reads the exit after it as unreachable
# (SC2317), which the eval in line 1 avoids
bad_line1 line-1-is-the-plain-return '[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/toy.sh a" >&2; return 2 2>/dev/null || exit 2; }'

# ---- RUNNER_TEMP and the working directory -----------------------------------

# one RUNNER_TEMP per run, shared by the steps in run order (CI shares one
# across a job's steps), fresh for each run, and cwd is the repo root
mk env
step env 01 a <<'EOF'
echo "temp-a=$RUNNER_TEMP"
echo "cwd=$(pwd -P)"
if [ -d "$RUNNER_TEMP" ] && [ -z "$(ls -A "$RUNNER_TEMP")" ]; then echo start-a=empty; else echo start-a=dirty; fi
touch "$RUNNER_TEMP/leftover"
EOF
step env 02 b <<'EOF'
echo "temp-b=$RUNNER_TEMP"
echo "cwd=$(pwd -P)"
if [ -e "$RUNNER_TEMP/leftover" ]; then echo leftover=seen; else echo leftover=absent; fi
EOF
run env
want_cwd=$(cd "$T/env" && pwd -P)
expect env-pass 0 "toy: 2 passed, 0 failed"
has runner-temp-starts-empty "start-a=empty"
has runner-temp-shared-in-run-order "leftover=seen"
temp_a=$(printf '%s\n' "$out" | sed -n 's/^temp-a=//p')
temp_b=$(printf '%s\n' "$out" | sed -n 's/^temp-b=//p')
if [ -n "$temp_a" ] && [ "$temp_a" = "$temp_b" ]; then ok runner-temp-same-path-in-one-run; else ko runner-temp-same-path-in-one-run "a=$temp_a b=$temp_b"; fi
if [ "$(printf '%s\n' "$out" | grep -cxF "cwd=$want_cwd")" -eq 2 ]; then ok cwd-is-repo-root; else ko cwd-is-repo-root "want $want_cwd: $out"; fi
if [ -n "$temp_a" ] && [ ! -e "$temp_a" ]; then ok temp-removed-afterwards; else ko temp-removed-afterwards "still there: $temp_a"; fi
run env
temp_a2=$(printf '%s\n' "$out" | sed -n 's/^temp-a=//p')
if [ -n "$temp_a2" ] && [ "$temp_a2" != "$temp_a" ]; then ok runner-temp-fresh-per-run; else ko runner-temp-fresh-per-run "first=$temp_a second=$temp_a2"; fi
has second-run-starts-empty "start-a=empty"
# a run of one selected step gets a fresh one: it must not see what another run left
run env b
expect single-step-run 0 "toy: 1 passed, 0 failed"
has single-step-run-gets-fresh-temp "leftover=absent"

# a RUNNER_TEMP that cannot be made must stop the run, not hand the steps a
# path that is not there, and neither may the runner's empty git template
# directory. A stand-in mkdir that fails for one path stands for a full or
# read-only TMPDIR; it passes every other call on to the real mkdir, so each
# of the two directories is the only one that fails in its case.
mk mkdir-fails
step mkdir-fails 01 a <<'EOF'
echo marker-a
EOF
real_mkdir=$(command -v mkdir)
mkdir -p "$T/failing-mkdir"
for what in runner-temp git-template; do
  printf '#!/bin/sh\ncase "$*" in *%s*) exit 1 ;; esac\nexec "%s" "$@"\n' "$what" "$real_mkdir" > "$T/failing-mkdir/mkdir"
  chmod +x "$T/failing-mkdir/mkdir"
  rc=0
  out=$(cd "$T" && env PATH="$T/failing-mkdir:$PATH" bash "$runner" mkdir-fails/scripts/tests/toy.d 2>&1) || rc=$?
  expect "$what-creation-failure-is-fatal" 2 "cannot create" "marker-a"
  has "$what-creation-failure-names-it" "$what"
done

# a mktemp that prints nothing and succeeds must stop the run. `cd ""` succeeds
# in bash and lands in the repo root, which the cleanup would then remove: the
# sentinel in the toy's root must survive.
mk mktemp-empty
step mktemp-empty 01 a <<'EOF'
echo marker-a
EOF
mkdir -p "$T/empty-mktemp"
printf '#!/bin/sh\nexit 0\n' > "$T/empty-mktemp/mktemp"
chmod +x "$T/empty-mktemp/mktemp"
printf 'keep\n' > "$T/mktemp-empty/sentinel"
rc=0
out=$(cd "$T" && env PATH="$T/empty-mktemp:$PATH" bash "$runner" mktemp-empty/scripts/tests/toy.d 2>&1) || rc=$?
expect empty-mktemp-result-is-fatal 2 "_s_tmp:" "marker-a"
if [ -e "$T/mktemp-empty/sentinel" ]; then ok empty-mktemp-result-keeps-the-repo-root; else ko empty-mktemp-result-keeps-the-repo-root "the toy's repo root was removed"; fi
# and it stops there: with no temp directory, `mkdir /runner-temp` would work for root
lacks empty-mktemp-result-stops-before-the-runner-temp "cannot create"

# a ':' in the temp directory's path would split GIT_CEILING_DIRECTORIES (git
# splits it on ':', and on ';' on Windows, and would stop at a part of the path),
# so the runner refuses both, and leaves nothing behind
mk colon
step colon 01 a <<'EOF'
echo marker-a
EOF
for sep in ':' ';'; do
  case $sep in ':') sepname='colon' ;; *) sepname='semicolon' ;; esac
  sepdir="$T/${sepname}${sep}tmp"
  mkdir -p "$sepdir"
  rc=0
  out=$(cd "$T" && TMPDIR=$sepdir bash "$runner" colon/scripts/tests/toy.d 2>&1) || rc=$?
  expect "$sepname-in-the-temp-path-is-fatal" 2 "splits GIT_CEILING_DIRECTORIES on ':' (on ';' on Windows)" "marker-a"
  if [ -z "$(ls -A "$sepdir")" ]; then ok "$sepname-in-the-temp-path-leaves-nothing-behind"; else ko "$sepname-in-the-temp-path-leaves-nothing-behind" "left: $(ls -A "$sepdir")"; fi
done

# a mktemp that fails is reported as such
mkdir -p "$T/failing-mktemp"
printf '#!/bin/sh\nexit 1\n' > "$T/failing-mktemp/mktemp"
chmod +x "$T/failing-mktemp/mktemp"
rc=0
out=$(cd "$T" && env PATH="$T/failing-mktemp:$PATH" bash "$runner" mktemp-empty/scripts/tests/toy.d 2>&1) || rc=$?
expect failing-mktemp-is-fatal 2 "mktemp failed" "marker-a"

# a runner-owned global git config that cannot be written must stop the run, not
# leave the steps with git's own defaults. A stand-in git that always fails stands
# for a full or read-only TMPDIR.
mkdir -p "$T/failing-git"
printf '#!/bin/sh\nexit 1\n' > "$T/failing-git/git"
chmod +x "$T/failing-git/git"
rc=0
out=$(cd "$T" && env PATH="$T/failing-git:$PATH" bash "$runner" mkdir-fails/scripts/tests/toy.d 2>&1) || rc=$?
expect git-config-write-failure-is-fatal 2 "cannot write" "marker-a"

# ---- the environment a step sees ---------------------------------------------

# the caller's git state does not reach a step, and the runner leaves a
# variable that belongs to one suite alone (that suite's wrapper unsets it)
mk isolate
step isolate 01 a <<'EOF'
echo "git-dir=${GIT_DIR-unset}"
echo "git-index=${GIT_INDEX_FILE-unset}"
echo "allow-untracked=${REF_CHECK_ALLOW_UNTRACKED-unset}"
if [ "${GIT_CONFIG_GLOBAL-unset}" = "${GIT_CEILING_DIRECTORIES-unset}/gitconfig" ]; then echo config-global=runner-file; else echo "config-global=${GIT_CONFIG_GLOBAL-unset}"; fi
echo "config-nosystem=${GIT_CONFIG_NOSYSTEM-unset}"
echo "attr-nosystem=${GIT_ATTR_NOSYSTEM-unset}"
echo "config-count=${GIT_CONFIG_COUNT-unset}"
echo "config-parameters=${GIT_CONFIG_PARAMETERS-unset}"
echo "template-dir=${GIT_TEMPLATE_DIR-unset}"
# the null device, which git for Windows stores as nul
case $(git config --global --get core.excludesFile) in /dev/null|nul) echo excludes=null-device ;; *) echo "excludes=$(git config --global --get core.excludesFile)" ;; esac
case $(git config --global --get core.attributesFile) in /dev/null|nul) echo attributes=null-device ;; *) echo "attributes=$(git config --global --get core.attributesFile)" ;; esac
if [ "${GIT_CEILING_DIRECTORIES-unset}/runner-temp" = "$RUNNER_TEMP" ]; then echo ceiling=temp-parent; else echo "ceiling=${GIT_CEILING_DIRECTORIES-unset}"; fi
EOF
rc=0
out=$(cd "$T" && GIT_DIR=/nonexistent GIT_INDEX_FILE=/nonexistent REF_CHECK_ALLOW_UNTRACKED=1 GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.excludesFile GIT_CONFIG_VALUE_0=/caller-ignore GIT_CONFIG_PARAMETERS="'core.excludesfile'='/caller-ignore'" GIT_TEMPLATE_DIR=/caller-template GIT_ATTR_NOSYSTEM=0 bash "$runner" isolate/scripts/tests/toy.d 2>&1) || rc=$?
expect git-dir-unset 0 "git-dir=unset"
has git-index-unset "git-index=unset"
has runner-leaves-suite-variables-alone "allow-untracked=1"
has git-config-global-is-the-runners-file "config-global=runner-file"
has git-config-nosystem "config-nosystem=1"
has git-attr-nosystem-reaches-the-step "attr-nosystem=1"
has git-config-count-not-passed-on "config-count=unset"
has git-config-parameters-not-passed-on "config-parameters=unset"
has git-template-dir-not-passed-on "template-dir=unset"
has runner-file-sets-the-global-excludes-file "excludes=null-device"
has runner-file-sets-the-global-attributes-file "attributes=null-device"
has git-ceiling-is-temp-parent "ceiling=temp-parent"

# git's global ignore and attributes files are still read when HOME or
# XDG_CONFIG_HOME names them, GIT_CONFIG_GLOBAL=/dev/null or not, so a fixture
# repo's `git add -A` would skip a file the global ignore matches. The runner
# sets core.excludesFile and core.attributesFile in its own global config. Both
# default locations are tried: $XDG_CONFIG_HOME/git, and $HOME/.config/git when
# XDG_CONFIG_HOME is unset.
mk global-git
step global-git 01 a <<'EOF'
git init -q "$RUNNER_TEMP/repo"
cd "$RUNNER_TEMP/repo"
: > ignored-by-global.tmp
git add -A
if git ls-files | grep -qxF ignored-by-global.tmp; then echo tracked=yes; else echo tracked=no; fi
if git check-ignore -q ignored-by-global.tmp; then echo ignored=yes; else echo ignored=no; fi
echo "$(git check-attr eol -- ignored-by-global.tmp)"
EOF
mkdir -p "$T/gg-xdg/git" "$T/gg-home/.config/git" "$T/gg-pre"
for d in "$T/gg-xdg/git" "$T/gg-home/.config/git"; do
  printf '*.tmp\n' > "$d/ignore"
  printf '*.tmp eol=crlf\n' > "$d/attributes"
done
# the precondition: without the runner's override, git does read them (the global
# config is /dev/null for these calls, so no core.excludesFile is set and git
# falls back to the default files that XDG_CONFIG_HOME / HOME name)
git init -q "$T/gg-pre/repo" >/dev/null 2>&1
: > "$T/gg-pre/repo/ignored-by-global.tmp"
if [ "$(cd "$T/gg-pre/repo" && env GIT_CONFIG_GLOBAL=/dev/null XDG_CONFIG_HOME="$T/gg-xdg" git check-ignore ignored-by-global.tmp 2>&1)" = ignored-by-global.tmp ] \
  && [ "$(cd "$T/gg-pre/repo" && env GIT_CONFIG_GLOBAL=/dev/null XDG_CONFIG_HOME="$T/gg-xdg" git check-attr eol -- ignored-by-global.tmp)" = "ignored-by-global.tmp: eol: crlf" ]; then
  ok global-git-precondition-xdg-files-are-read
else
  ko global-git-precondition-xdg-files-are-read "git did not read $T/gg-xdg/git"
fi
if [ "$(cd "$T/gg-pre/repo" && env -u XDG_CONFIG_HOME GIT_CONFIG_GLOBAL=/dev/null HOME="$T/gg-home" git check-ignore ignored-by-global.tmp 2>&1)" = ignored-by-global.tmp ]; then
  ok global-git-precondition-home-config-file-is-read
else
  ko global-git-precondition-home-config-file-is-read "git did not read $T/gg-home/.config/git"
fi
rc=0
out=$(cd "$T" && XDG_CONFIG_HOME="$T/gg-xdg" bash "$runner" global-git/scripts/tests/toy.d 2>&1) || rc=$?
expect global-xdg-ignore-does-not-reach-a-step 0 "tracked=yes" "tracked=no"
has global-xdg-ignore-does-not-ignore "ignored=no"
has global-xdg-attributes-do-not-reach-a-step "eol: unspecified"
rc=0
out=$(cd "$T" && env -u XDG_CONFIG_HOME HOME="$T/gg-home" bash "$runner" global-git/scripts/tests/toy.d 2>&1) || rc=$?
expect global-home-ignore-does-not-reach-a-step 0 "tracked=yes" "tracked=no"
has global-home-ignore-does-not-ignore "ignored=no"
has global-home-attributes-do-not-reach-a-step "eol: unspecified"

# GIT_CONFIG_COUNT and GIT_CONFIG_PARAMETERS are GIT_* too: a caller that
# exports an ignore file through either must not reach the step. The precondition:
# git does take it, with the global config off.
printf '*.tmp\n' > "$T/count-ignore"
: > "$T/gg-pre/repo/ignored-by-global.tmp"
if [ "$(cd "$T/gg-pre/repo" && env GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.excludesFile GIT_CONFIG_VALUE_0="$T/count-ignore" git check-ignore ignored-by-global.tmp 2>&1)" = ignored-by-global.tmp ]; then
  ok global-git-precondition-config-count-is-read
else
  ko global-git-precondition-config-count-is-read "git did not take GIT_CONFIG_COUNT"
fi
rc=0
out=$(cd "$T" && GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.excludesFile GIT_CONFIG_VALUE_0="$T/count-ignore" bash "$runner" global-git/scripts/tests/toy.d 2>&1) || rc=$?
expect caller-git-config-count-does-not-reach-a-step 0 "tracked=yes" "tracked=no"
has caller-git-config-count-does-not-ignore "ignored=no"
rc=0
out=$(cd "$T" && GIT_CONFIG_PARAMETERS="'core.excludesfile'='$T/count-ignore'" bash "$runner" global-git/scripts/tests/toy.d 2>&1) || rc=$?
expect caller-git-config-parameters-do-not-reach-a-step 0 "tracked=yes" "tracked=no"

# The runner's file is a GLOBAL config, so a fixture repo's own config still wins
# over it, as it did in CI (GIT_CONFIG_COUNT would sit above it, at command-line
# scope, and override the repo). A repo-local core.excludesFile and
# core.attributesFile are honoured.
mk repo-local
step repo-local 01 a <<'EOF'
git init -q "$RUNNER_TEMP/repo"
cd "$RUNNER_TEMP/repo"
printf '*.keep\n' > local-ignore
printf '*.keep eol=crlf\n' > local-attributes
git config core.excludesFile "$PWD/local-ignore"
git config core.attributesFile "$PWD/local-attributes"
: > a.keep
git add -A
if git check-ignore -q a.keep; then echo ignored=yes; else echo ignored=no; fi
if git ls-files | grep -qxF a.keep; then echo tracked=yes; else echo tracked=no; fi
echo "$(git check-attr eol -- a.keep)"
EOF
run repo-local
expect repo-local-excludes-file-is-honoured 0 "ignored=yes" "ignored=no"
has repo-local-excludes-file-keeps-the-file-out "tracked=no"
has repo-local-attributes-file-is-honoured "eol: crlf"

# git's template directory: the runner's file points it at an empty directory, so
# a fixture's `git init` copies nothing from the machine's own template (here
# .git/info/exclude and .git/description, which a plain git init has). A caller's
# GIT_TEMPLATE_DIR is GIT_* and is removed; init.templateDir in a caller's own
# ~/.gitconfig is not read, since GIT_CONFIG_GLOBAL names the runner's file.
mk template
step template 01 a <<'EOF'
git init -q "$RUNNER_TEMP/repo"
cd "$RUNNER_TEMP/repo"
: > planted-by-template.tmp
git add -A
if git ls-files | grep -qxF planted-by-template.tmp; then echo tracked=yes; else echo tracked=no; fi
if [ -e .git/info/exclude ]; then echo info-exclude=present; else echo info-exclude=absent; fi
if [ -e .git/description ]; then echo description=present; else echo description=absent; fi
EOF
mkdir -p "$T/tpl-planted/info" "$T/tpl-home" "$T/tpl-pre"
printf '*.tmp\n' > "$T/tpl-planted/info/exclude"
printf 'planted\n' > "$T/tpl-planted/description"
git config --file "$T/tpl-home/.gitconfig" init.templateDir "$T/tpl-planted"
# the preconditions: with the global config off, a plain git init has a default
# template (the one that init.templateDir keeps out), and a planted one is taken
if (cd "$T/tpl-pre" && env GIT_CONFIG_GLOBAL=/dev/null git init -q plain >/dev/null 2>&1) \
  && { [ -e "$T/tpl-pre/plain/.git/info/exclude" ] || [ -e "$T/tpl-pre/plain/.git/description" ]; }; then
  ok template-precondition-default-template-is-copied
else
  ko template-precondition-default-template-is-copied "a plain git init made neither info/exclude nor description"
fi
if (cd "$T/tpl-pre" && env GIT_CONFIG_GLOBAL=/dev/null GIT_TEMPLATE_DIR="$T/tpl-planted" git init -q planted >/dev/null 2>&1) \
  && [ "$(cd "$T/tpl-pre/planted" && git check-ignore x.tmp 2>&1)" = x.tmp ]; then
  ok template-precondition-planted-template-is-copied
else
  ko template-precondition-planted-template-is-copied "git did not copy $T/tpl-planted"
fi
run template
expect step-git-init-copies-no-template 0 "info-exclude=absent" "info-exclude=present"
has step-git-init-copies-no-description "description=absent"
has step-git-init-tracks-the-file "tracked=yes"
lacks step-git-init-finds-its-empty-template-dir "templates not found"
rc=0
out=$(cd "$T" && GIT_TEMPLATE_DIR="$T/tpl-planted" bash "$runner" template/scripts/tests/toy.d 2>&1) || rc=$?
expect caller-git-template-dir-does-not-reach-a-step 0 "tracked=yes" "tracked=no"
has caller-git-template-dir-plants-no-exclude "info-exclude=absent"
rc=0
out=$(cd "$T" && env -u XDG_CONFIG_HOME HOME="$T/tpl-home" bash "$runner" template/scripts/tests/toy.d 2>&1) || rc=$?
expect caller-init-template-dir-does-not-reach-a-step 0 "tracked=yes" "tracked=no"
has caller-init-template-dir-plants-no-exclude "info-exclude=absent"

# the ceiling, behaviourally: with TMPDIR inside a git repo, git run from
# RUNNER_TEMP must not find that repo (the variable's text alone proves nothing)
mk ceiling
step ceiling 01 a <<'EOF'
if git -C "$RUNNER_TEMP" rev-parse --git-dir >/dev/null 2>&1; then echo git=found; else echo git=none; fi
EOF
mkdir -p "$T/ceiling-repo/tmp"
if git init -q "$T/ceiling-repo" >/dev/null 2>&1 && git -C "$T/ceiling-repo/tmp" rev-parse --git-dir >/dev/null 2>&1; then ok ceiling-precondition-repo-is-visible; else ko ceiling-precondition-repo-is-visible "no git repo at $T/ceiling-repo"; fi
rc=0
out=$(cd "$T" && TMPDIR="$T/ceiling-repo/tmp" bash "$runner" ceiling/scripts/tests/toy.d 2>&1) || rc=$?
expect git-does-not-ascend-out-of-temp 0 "git=none" "git=found"

# the same with a RELATIVE TMPDIR: it is resolved against the repo root (the
# runner's cwd when it makes the directory), so ../ceiling-repo/tmp from the
# toy's root is the repo above. git ignores a relative ceiling, so the runner
# must hand it an absolute one.
mk ceiling-relative
step ceiling-relative 01 a <<'EOF'
echo "temp=$RUNNER_TEMP"
if git -C "$RUNNER_TEMP" rev-parse --git-dir >/dev/null 2>&1; then echo git=found; else echo git=none; fi
EOF
rc=0
out=$(cd "$T" && TMPDIR=../ceiling-repo/tmp bash "$runner" ceiling-relative/scripts/tests/toy.d 2>&1) || rc=$?
want_tmp=$(cd "$T/ceiling-repo/tmp" && pwd -P)
expect git-does-not-ascend-out-of-a-relative-temp 0 "git=none" "git=found"
has relative-tmpdir-is-resolved-against-the-repo-root "temp=$want_tmp/"

# the runner's own temp directory is its own variable: not the F that a step
# or the caller may use, and not exported (a caller's export of either name does
# not turn the runner's value into part of the step's environment). Nor is any
# other name of the runner's: every _s_ name is unset on entry.
mk private
step private 01 a <<'EOF'
echo "f=${F-unset}"
echo "s-tmp=${_s_tmp-unset}"
echo "s-rt=${_s_rt-unset}"
echo "s-exported=$(env | grep -c '^_s_' || true)"
EOF
rc=0
out=$(cd "$T" && env -u F -u _s_tmp bash "$runner" private/scripts/tests/toy.d 2>&1) || rc=$?
expect temp-variable-is-not-exported 0 "f=unset" "f=/"
has runner-private-variable-is-not-exported "s-tmp=unset"
rc=0
out=$(cd "$T" && F=/caller-f bash "$runner" private/scripts/tests/toy.d 2>&1) || rc=$?
expect caller-f-reaches-the-step-as-its-own 0 "f=/caller-f"
rc=0
out=$(cd "$T" && _s_tmp=/caller-s bash "$runner" private/scripts/tests/toy.d 2>&1) || rc=$?
expect caller-export-of-the-private-name-is-dropped 0 "s-tmp=unset" "s-tmp=/"
has caller-export-of-the-runner-temp-name-is-dropped "s-rt=unset"
has no-private-name-reaches-the-step "s-exported=0"
rc=0
out=$(cd "$T" && _s_rt=/caller-rt _s_tmp=/caller-s _s_pass=7 bash "$runner" private/scripts/tests/toy.d 2>&1) || rc=$?
expect caller-export-of-several-private-names-is-dropped 0 "s-rt=unset" "s-rt=/"
has caller-export-of-an-unnamed-private-name-is-dropped "s-exported=0"

# CDPATH makes a relative `cd` print and resolve elsewhere; the runner finds its
# own directory regardless. The decoy only matches the relative path the runner
# is given.
mk cdpath
step cdpath 01 a <<'EOF'
echo "cwd=$(pwd -P)"
echo "cdpath=${CDPATH-unset}"
EOF
mkdir -p "$T/cdpath-decoy/cdpath/scripts/tests/toy.d"
rc=0
out=$(cd "$T" && CDPATH="$T/cdpath-decoy" bash "$runner" cdpath/scripts/tests/toy.d 2>&1) || rc=$?
want_cwd=$(cd "$T/cdpath" && pwd -P)
expect cdpath-ignored 0 "toy: 1 passed, 0 failed"
has cdpath-step-cwd-is-toy-root "cwd=$want_cwd"
has cdpath-not-passed-on "cdpath=unset"

# a step sees the shell CI's `bash -e` step had, not the caller's: BASH_ENV,
# SHELLOPTS, BASHOPTS, POSIXLY_CORRECT and exported functions do not reach it
mk shellstate
step shellstate 01 a <<'EOF'
case $- in *u*) echo nounset=on ;; *) echo nounset=off ;; esac
case $(set +o) in *"set -o pipefail"*) echo pipefail=on ;; *) echo pipefail=off ;; esac
case $(set +o) in *"set -o posix"*) echo posix=on ;; *) echo posix=off ;; esac
if shopt -q lastpipe; then echo lastpipe=on; else echo lastpipe=off; fi
echo "posixly-correct=${POSIXLY_CORRECT-unset}"
echo "bash-env=${BASH_ENV-unset}"
echo "env-var=${ENV-unset}"
if declare -F fx_probe >/dev/null; then echo fn=defined; else echo fn=absent; fi
echo "bash-func-entries=$(env | grep -c '^BASH_FUNC_' || true)"
echo "child-functions=$(declare -F | grep -c . || true)"
if shopt -q compat31; then echo compat31=on; else echo compat31=off; fi
echo "bash-compat=${BASH_COMPAT-unset}"
echo "funcnest=${FUNCNEST-unset}"
echo "oldpwd=${OLDPWD-unset}"
EOF
printf 'set -u\n' > "$T/shellstate-bashenv.sh"
rc=0
out=$(cd "$T" && env BASH_ENV="$T/shellstate-bashenv.sh" bash "$runner" shellstate/scripts/tests/toy.d 2>&1) || rc=$?
expect bash-env-not-read-by-step 0 "nounset=off" "nounset=on"
has bash-env-not-passed-on "bash-env=unset"
rc=0
out=$(cd "$T" && env ENV="$T/shellstate-bashenv.sh" bash "$runner" shellstate/scripts/tests/toy.d 2>&1) || rc=$?
expect env-var-not-passed-on 0 "env-var=unset" "env-var=$T"
rc=0
out=$(cd "$T" && env SHELLOPTS=pipefail bash "$runner" shellstate/scripts/tests/toy.d 2>&1) || rc=$?
expect shellopts-not-passed-on 0 "pipefail=off" "pipefail=on"
rc=0
out=$(cd "$T" && env BASHOPTS=lastpipe bash "$runner" shellstate/scripts/tests/toy.d 2>&1) || rc=$?
expect bashopts-not-passed-on 0 "lastpipe=off" "lastpipe=on"
rc=0
out=$(cd "$T" && env POSIXLY_CORRECT=1 bash "$runner" shellstate/scripts/tests/toy.d 2>&1) || rc=$?
expect posixly-correct-not-passed-on 0 "posixly-correct=unset" "posixly-correct=1"
has posix-mode-not-passed-on "posix=off"
# BASH_COMPAT would put the step's bash in an older version's mode, FUNCNEST would
# cap its call depth, and OLDPWD is the caller's last directory, not a CI step's
rc=0
out=$(cd "$T" && env BASH_COMPAT=31 bash "$runner" shellstate/scripts/tests/toy.d 2>&1) || rc=$?
expect bash-compat-not-passed-on 0 "compat31=off" "compat31=on"
has bash-compat-variable-not-passed-on "bash-compat=unset"
rc=0
out=$(cd "$T" && env FUNCNEST=1 bash "$runner" shellstate/scripts/tests/toy.d 2>&1) || rc=$?
expect funcnest-not-passed-on 0 "funcnest=unset" "funcnest=1"
rc=0
out=$(cd "$T" && env OLDPWD=/caller-oldpwd bash "$runner" shellstate/scripts/tests/toy.d 2>&1) || rc=$?
expect oldpwd-not-passed-on 0 "oldpwd=unset" "oldpwd=/"
# GREP_OPTIONS: an older grep (Git Bash's 3.0, BSD) adds it to every call, so a
# caller's `-v` would turn every `grep -q` assertion in a step around. A newer
# grep ignores it, so the variable itself is asserted too.
mk grep-options
step grep-options 01 a <<'EOF'
echo "grep-options=${GREP_OPTIONS-unset}"
if echo abc | grep -qF abc; then echo grep=matched; else echo grep=no-match; fi
EOF
rc=0
out=$(cd "$T" && env GREP_OPTIONS=-v bash "$runner" grep-options/scripts/tests/toy.d 2>&1) || rc=$?
expect grep-options-not-passed-on 0 "grep-options=unset" "grep-options=-v"
has grep-options-does-not-turn-a-grep-around "grep=matched"
# an exported function, and an environment entry that only looks like one
# (a malformed value is not a function, so bash keeps it as a plain string)
rc=0
# shellcheck disable=SC2317,SC2329
out=$(cd "$T" && { fx_probe() { :; }; export -f fx_probe; bash "$runner" shellstate/scripts/tests/toy.d 2>&1; }) || rc=$?
expect exported-function-not-passed-on 0 "fn=absent" "fn=defined"
has no-bash-func-entries-reach-the-step "bash-func-entries=0"
has no-function-reaches-the-step "child-functions=0"
rc=0
out=$(cd "$T" && env 'BASH_FUNC_zz%%=junk' bash "$runner" shellstate/scripts/tests/toy.d 2>&1) || rc=$?
expect junk-bash-func-entry-not-passed-on 0 "bash-func-entries=0" "bash-func-entries=1"
# a value that spans lines, one of them looking like an exported function with
# words after its name, must not name HOME or PATH for removal
mk bashfunc-ws
step bashfunc-ws 01 a <<'EOF'
echo "home=${HOME-unset}"
if [ -n "${PATH-}" ]; then echo path=set; else echo path=unset; fi
EOF
rc=0
out=$(cd "$T" && env "$(printf 'X=a\nBASH_FUNC_x HOME PATH=1')" bash "$runner" bashfunc-ws/scripts/tests/toy.d 2>&1) || rc=$?
expect whitespace-in-a-bash-func-line-keeps-home 0 "home=$HOME" "home=unset"
has whitespace-in-a-bash-func-line-keeps-path "path=set"
# an entry whose NAME holds a glob character is named as it is, not expanded
# against the files in the repo root, where one is waiting to match it
mk bashfunc-glob
step bashfunc-glob 01 a <<'EOF'
echo "bash-func-entries=$(env | grep -c '^BASH_FUNC_' || true)"
EOF
: > "$T/bashfunc-glob/BASH_FUNC_zz"
rc=0
out=$(cd "$T" && env 'BASH_FUNC_*=junk' bash "$runner" bashfunc-glob/scripts/tests/toy.d 2>&1) || rc=$?
expect bash-func-name-with-a-glob-character-is-not-expanded 0 "bash-func-entries=0" "bash-func-entries=1"

# ---- STEPS_RUNNER as a relative path ----------------------------------------

# The toys run from $T, so a runner path used as given would stop resolving: every
# case would fail, and every mutant would read as caught. A nested run of this
# file, started in a directory of its own with a RELATIVE path to a mutant of the
# real runner (a step's status ignored), must reach that mutant: it fails the case
# that names the guard, and the cases that need a working runner still pass. A
# runner that was never reached would fail them all.
mkdir -p "$T/relpath"
sed 's/|| _s_rc=\$?/|| _s_rc=0/' "$root/scripts/tests/steps.sh" > "$T/relpath/mut.sh"
if cmp -s "$root/scripts/tests/steps.sh" "$T/relpath/mut.sh"; then
  ko relative-runner-precondition-mutant-differs "the sed changed nothing"
else
  rc=0
  out=$(cd "$T/relpath" && STEPS_RUNNER=mut.sh bash "$self" --nested 2>&1) || rc=$?
  expect relative-runner-path-reaches-the-mutant 1 "FAIL exit-1-is-fail:"
  has relative-runner-path-runs-the-cases "ok   other-steps-still-run"
fi
# And the REAL runner, given as a relative path, passes every case: from the repo
# root, and from scripts/tests (a path that only resolves from the directory it was
# given in). The nested run is the first cases only, so that this does not start
# itself; the full run with a relative STEPS_RUNNER is the same code (run it by
# hand from both directories to see every case pass).
rc=0
out=$(cd "$root" && STEPS_RUNNER=scripts/tests/steps.sh bash "$self" --nested 2>&1) || rc=$?
expect relative-real-runner-from-the-repo-root 0 "steps-selftest (nested): 4 passed, 0 failed" "FAIL "
rc=0
out=$(cd "$root/scripts/tests" && STEPS_RUNNER=steps.sh bash "$self" --nested 2>&1) || rc=$?
expect relative-real-runner-from-scripts-tests 0 "steps-selftest (nested): 4 passed, 0 failed" "FAIL "

echo "steps-selftest: $pass passed, $fail failed"
# A run that passed nothing proves nothing.
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
