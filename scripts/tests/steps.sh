#!/usr/bin/env bash
#
# steps.sh — runs the step files of a fixture suite that was moved out of
# .github/workflows/ci.yml. It is executed, never sourced, and holds NO
# assertion logic: every check stays in the step file that makes it, so one
# edit here cannot weaken a suite.
#
# Why it exists. CI runs each fixture step as `bash -e {0}`: errexit on, no
# pipefail, cwd = the repo root. Under that shell every bare command in a step
# is also an implicit "exited 0" assertion (a fixture write, a `run` call that
# is not wrapped in an `if`). A shared helper plus "carry on after a failure"
# would silently drop all of those. So a step is a file, the step's `run:` block
# as it was in ci.yml byte for byte, and this runs it as `bash -e <file>`,
# exactly as CI did. `return`, `set +e`, `exit` and the like then behave as they
# did in CI by construction, and one step cannot leak shell state into the next.
# The steps of one run share one RUNNER_TEMP, as a job's steps do (see below).
#
# Usage:  bash scripts/tests/steps.sh <step-dir> [<name>... | --list]
#
#   <step-dir>  <suite>.d, three levels below the repo root (scripts/tests/<suite>.d).
#               The suite wrapper scripts/tests/<suite>.sh passes it; it holds no
#               assertions either. Run this directly only from a toy suite, as
#               steps-selftest.sh does.
#   no names    every step, in file order
#   <name>...   just those, in the order given
#   --list      print the step names, one per line, and run nothing
#
# A step is <step-dir>/NN-<name>.sh. Order is the plain glob order of the file
# names: NN is two digits and unique in the directory (a second step with the
# same NN is an error), so it decides the order, whatever the caller's locale.
# Line 1 of every step is exactly
#
#   [ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/<suite>.sh <name>" >&2; eval 'return 2' 2>/dev/null || exit 2; }
#
# so a step run by hand, or sourced, with no runner stops there with that
# message instead of going on to `rm -rf "$RUNNER_TEMP/..."` with an empty
# RUNNER_TEMP. The return is inside eval so that shellcheck does not read the
# exit after it as unreachable (SC2317) and no directory-wide disable has to
# hide genuinely unreachable code. This runner refuses a step whose line 1
# differs.
#
# SHELLCHECK. A suite's <step-dir>/.shellcheckrc sets shell=bash (a step has no
# shebang) and any disable a moved body needs, each with its reason. A warning
# on a moved body is silenced there and never fixed by rewriting the body: the
# byte-identity proof of the move depends on the body being unchanged, and a
# "fix" such as quoting a printf format can silently weaken an assertion. By
# review convention, not by anything CI checks, a step added later must lint
# clean without any directory-wide disable, with any suppression it needs on its
# own line.
#
# Exit status. 2 for anything wrong with the directory or the command line, each
# with its own message:
#   - a file in <step-dir> that is neither a step nor .shellcheckrc
#   - two steps with the same NN, or with the same <name> (the NN differs)
#   - a step whose line 1 is not the line above
#   - an unknown <name>, or one given twice
# 1 if <step-dir> holds no step, if any step failed, or if none ran. 0 otherwise.
#
# TRUST BOUNDARY (this header owns it in full; the docs carry one sentence and
# point here). This suite trusts the shell that starts it. Bash lets an
# inherited function shadow even `builtin` and `exec`, so no script can be made
# immune to the shell it is started from, and every guard added to try was
# broken by the next review. What the runner DOES guarantee is that each STEP
# starts the way a CI step did: without BASH_ENV, ENV, SHELLOPTS, BASHOPTS,
# POSIXLY_CORRECT, BASH_COMPAT, FUNCNEST, OLDPWD, GREP_OPTIONS (an older grep
# adds it to every call, and `-v` in it turns every grep assertion around) and
# without inherited functions (BASH_FUNC_*), none of which a CI step saw. A
# developer's normal environment can have any of them, which is why that part
# is kept. The rest of the environment goes through (PATH, HOME, TMPDIR,
# LANG ...), as a CI step had it. KNOWN DELTA: SHLVL is not reset, so a step
# sees the runner's depth, not the one a CI step had; nothing a moved body reads
# depends on it. For a run as clean as CI's, start it from a clean shell (`env -i`
# with HOME, PATH, TMPDIR and LANG kept); the command is in .claude/CLAUDE.md,
# under "What a local suite run trusts".
#
# GIT. The steps' git is cut off from the caller's. GIT_* is unset first (a hook
# exports GIT_DIR and GIT_INDEX_FILE; GIT_CONFIG_COUNT, GIT_CONFIG_PARAMETERS and
# GIT_TEMPLATE_DIR go with them). GIT_CONFIG_NOSYSTEM=1 and GIT_ATTR_NOSYSTEM=1
# then switch off the system config and the system attributes file, and
# GIT_CONFIG_GLOBAL names a file of the runner's own (in the run's temp
# directory) in place of the caller's ~/.gitconfig and XDG config. That file sets:
#   - core.excludesFile and core.attributesFile to /dev/null: without them git
#     still reads $XDG_CONFIG_HOME/git/ignore and ~/.config/git/ignore (and the
#     attributes beside them), and a pattern there would make a fixture's
#     `git add -A` skip a file the fixture means to track;
#   - init.templateDir to an empty directory, so a fixture's `git init` copies
#     none of the template that the caller's machine happens to have (hooks,
#     info/exclude).
# It is a global file, so a fixture repo's own config wins over it, as it did in
# CI. Setting these through GIT_CONFIG_COUNT would not do that: its scope is the
# command line, which beats a repo's own config. GIT_CONFIG_GLOBAL needs git 2.32
# or later; an older git ignores it and the isolation is quietly off.
#
# GIT_CEILING_DIRECTORIES is this run's mktemp directory, so git never looks
# above it and a TMPDIR inside some checkout cannot change a case. That directory
# is made absolute first: a TMPDIR that is relative is resolved against the repo
# root (the cwd by then), and git ignores a relative ceiling. A path with a ':' or
# a ';' in it is refused (exit 2), because git splits the ceiling list on ':' (on
# ';' on Windows) and would stop at a part of the path, not at the directory.
#
# NO `set -u`, no `set -o pipefail` anywhere, the child included: CI's steps had
# neither, and a body that leans on an unset variable or an unchecked pipe
# must behave as it did in CI.
#
# RUNNER_TEMP. CI gives every step of a job the one $RUNNER_TEMP, so a later
# step can lean on what an earlier one left there. The runner does the same:
# ONE directory per run, shared by the steps in order, removed when the run
# ends. A run of selected steps gets a fresh, empty one. STATE-SHARING RULE (this
# header owns it in full; the docs carry one sentence and point here): a job
# moves ALL of its state-sharing steps here, or none of them, because a step left
# inline in ci.yml would see CI's own RUNNER_TEMP, not this one. A step that
# hands state on through GITHUB_ENV, GITHUB_OUTPUT or GITHUB_PATH stays inline,
# as does any step with a `shell:` key: only the default `bash -e {0}` steps
# qualify. A job-level `env:` is not carried over (a local run has none), so a
# suite whose steps read one must set those variables in its wrapper.
#
# Isolation, as scripts/tests/leak-check.sh does it: CDPATH unset, cwd = the repo
# root, and git cut off as the GIT paragraph above says. The runner's variables
# are private: the temp directory's is never F (a name a step may use), none is
# exported, and every name starting _s_ is unset on entry, so a caller's export
# of one cannot reach a step. Anything specific to one suite (e.g. a variable it
# must not inherit) is unset by that suite's wrapper, never here. No process
# substitution is used, so a POSIXLY_CORRECT parent on an older bash still parses
# this file.
#
# Known residual: a TERM sent to this runner's PID alone (not the process group)
# ends the runner but not a step that is running, which can go on writing into
# TMPDIR. Ctrl-C reaches the whole group and is clean. Catching TERM would mean
# running the child in the background plus a signal trap, more moving parts in
# the one file every suite depends on, for a leftover that sits in TMPDIR.

unset CDPATH
# Every runner-private name starts _s_: one the caller exported would hand the
# steps its export attribute along with the runner's value.
unset "${!_s_@}"

if [ "$#" -lt 1 ] || [ ! -d "$1" ]; then
  echo "usage: steps.sh <step-dir> [<name>... | --list]" >&2
  exit 2
fi
_s_dir=$(cd "$1" && pwd -P) || { echo "steps: cannot resolve $1" >&2; exit 2; }
shift
_s_suite=${_s_dir##*/}
_s_suite=${_s_suite%.d}
_s_root=$(cd "$_s_dir/../../.." && pwd -P) || { echo "$_s_suite: cannot find the repo root" >&2; exit 2; }

# Discovery, in plain glob order. dotglob so a stray `.foo.sh` is seen;
# nullglob so an empty directory is an empty list.
shopt -s nullglob dotglob
_s_files=("$_s_dir"/*)
shopt -u nullglob dotglob

_s_names=(); _s_paths=(); _s_nums=()
for _s_f in "${_s_files[@]}"; do
  _s_b=${_s_f##*/}
  if [ "$_s_b" = .shellcheckrc ]; then continue; fi
  _s_n=; _s_nn=
  case $_s_b in
    [0-9][0-9]-*.sh) _s_nn=${_s_b%%-*}; _s_n=${_s_b#??-}; _s_n=${_s_n%.sh} ;;
  esac
  case $_s_n in
    ''|*[!A-Za-z0-9_-]*) echo "$_s_suite: unexpected file in $_s_dir: $_s_b (a step is NN-<name>.sh)" >&2; exit 2 ;;
  esac
  if [ ! -f "$_s_f" ]; then echo "$_s_suite: unexpected file in $_s_dir: $_s_b (not a regular file)" >&2; exit 2; fi
  for _s_a in "${_s_nums[@]}"; do
    if [ "$_s_a" = "$_s_nn" ]; then echo "$_s_suite: duplicate step number: $_s_nn" >&2; exit 2; fi
  done
  for _s_a in "${_s_names[@]}"; do
    if [ "$_s_a" = "$_s_n" ]; then echo "$_s_suite: duplicate step name: $_s_n" >&2; exit 2; fi
  done
  # The ${RUNNER_TEMP:-} in the line is text to compare with, not to expand, and
  # so are the quotes round return 2 (written '"'"' inside this single-quoted string).
  # shellcheck disable=SC2016
  _s_want='[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/'"$_s_suite"'.sh '"$_s_n"'" >&2; eval '"'"'return 2'"'"' 2>/dev/null || exit 2; }'
  _s_l1=
  IFS= read -r _s_l1 < "$_s_f" || true
  if [ "$_s_l1" != "$_s_want" ]; then
    echo "$_s_suite: $_s_b: line 1 must be exactly: $_s_want" >&2
    exit 2
  fi
  _s_names+=("$_s_n"); _s_paths+=("$_s_f"); _s_nums+=("$_s_nn")
done
if [ "${#_s_names[@]}" -eq 0 ]; then echo "$_s_suite: no steps found in $_s_dir" >&2; exit 1; fi

if [ "${1:-}" = "--list" ] && [ "$#" -eq 1 ]; then
  printf '%s\n' "${_s_names[@]}"
  exit 0
fi

# Which steps: all, or the names given. Resolve every name before running any.
_s_run=(); _s_run_paths=()
if [ "$#" -gt 0 ]; then
  for _s_n in "$@"; do
    _s_i=0; _s_hit=
    for _s_a in "${_s_names[@]}"; do
      if [ "$_s_a" = "$_s_n" ]; then _s_hit=$_s_i; fi
      _s_i=$((_s_i + 1))
    done
    if [ -z "$_s_hit" ]; then echo "unknown step: $_s_n" >&2; exit 2; fi
    for _s_a in "${_s_run[@]}"; do
      if [ "$_s_a" = "$_s_n" ]; then echo "duplicate step: $_s_n" >&2; exit 2; fi
    done
    _s_run+=("$_s_n"); _s_run_paths+=("${_s_paths[$_s_hit]}")
  done
else
  _s_run=("${_s_names[@]}"); _s_run_paths=("${_s_paths[@]}")
fi

cd "$_s_root" || exit 2

_s_tmp=$(mktemp -d) || { echo "$_s_suite: mktemp failed" >&2; exit 2; }
# Absolute and non-empty: `cd ""` succeeds in bash and would hand back the repo
# root, which the trap below would then remove; a relative path would be
# ignored by git as a ceiling. The ${_s_tmp:?} here is what the selftest's
# empty-mktemp case asserts. The trap is armed after this, so an empty value
# exits 2 here and never reaches a cleanup; the ${_s_tmp:?} in the trap is a
# second guard against `rm -rf ""` or a wider path, which nothing can reach
# today (a mutant without it survives).
_s_tmp=$(cd "${_s_tmp:?}" && pwd -P) || exit 2
trap 'rm -rf "${_s_tmp:?}"' EXIT
case $_s_tmp in
  *:*|*\;*) echo "$_s_suite: the temp directory $_s_tmp has a ':' or a ';' in it, and git splits GIT_CEILING_DIRECTORIES on ':' (on ';' on Windows); set TMPDIR to a path without one" >&2; exit 2 ;;
esac
# GIT_CONFIG_COUNT, _KEY_n, _VALUE_n and GIT_CONFIG_PARAMETERS are GIT_* too.
for _s_v in $(compgen -e); do case $_s_v in GIT_*) unset "$_s_v" ;; esac; done
# The runner's own global config (see the GIT paragraph of the header), written
# with `git config` so that each path is converted the way git.exe needs it
# (Git Bash) and quoted the way the file needs it. The prefix in _s_cfg keeps the
# caller's own config out of these writes: a malformed ~/.gitconfig would
# otherwise exit 2.
_s_cfg() { GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git config --file "$_s_tmp/gitconfig" "$1" "$2"; }
_s_tpl=$_s_tmp/git-template
mkdir "$_s_tpl" || { echo "$_s_suite: cannot create $_s_tpl" >&2; exit 2; }
if ! { _s_cfg core.excludesFile /dev/null \
  && _s_cfg core.attributesFile /dev/null \
  && _s_cfg init.templateDir "$_s_tpl"; }; then
  echo "$_s_suite: cannot write $_s_tmp/gitconfig" >&2; exit 2
fi
export GIT_CONFIG_GLOBAL="$_s_tmp/gitconfig" GIT_CONFIG_NOSYSTEM=1 GIT_ATTR_NOSYSTEM=1
export GIT_CEILING_DIRECTORIES="$_s_tmp"

# One RUNNER_TEMP for the whole run, as CI shares one across a job's steps.
_s_rt=$_s_tmp/runner-temp
mkdir "$_s_rt" || { echo "$_s_suite: cannot create $_s_rt" >&2; exit 2; }

# Strip from the child what a CI step never had. Exported functions arrive in
# the environment as BASH_FUNC_<name>%%= entries and nothing else removes them
# from the child, so each is named here. The name is read from a line that
# starts with BASH_FUNC_ and runs to the first `=`, with no whitespace in it: a
# function body, or any other value, spans lines, and a line of one that merely
# looks like an entry (`BASH_FUNC_x HOME=1`) must not split into two names, one
# of them HOME. A line of a value that does match only ever adds a harmless -u
# for a name that is not there. `set -f` so a name is never globbed.
_s_unset=(-u BASH_ENV -u ENV -u SHELLOPTS -u BASHOPTS -u POSIXLY_CORRECT -u BASH_COMPAT -u FUNCNEST -u OLDPWD -u GREP_OPTIONS)
set -f
for _s_v in $(env | sed -n 's/^\(BASH_FUNC_[^=[:space:]]*\)=.*/\1/p'); do _s_unset+=(-u "$_s_v"); done
set +f

_s_pass=0; _s_fail=0
_s_i=0
for _s_n in "${_s_run[@]}"; do
  echo "== $_s_n"
  _s_rc=0
  env "${_s_unset[@]}" RUNNER_TEMP="$_s_rt" bash -e "${_s_run_paths[$_s_i]}" || _s_rc=$?
  if [ "$_s_rc" -eq 0 ]; then
    echo "PASS"; _s_pass=$((_s_pass + 1))
  else
    echo "FAIL (exit $_s_rc)"; _s_fail=$((_s_fail + 1))
  fi
  _s_i=$((_s_i + 1))
done

echo "$_s_suite: $_s_pass passed, $_s_fail failed"
# A run that ran nothing proves nothing.
if [ "$_s_fail" -eq 0 ] && [ "$_s_pass" -gt 0 ]; then exit 0; fi
exit 1
