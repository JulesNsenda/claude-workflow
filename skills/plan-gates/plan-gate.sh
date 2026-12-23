#!/bin/sh
#
# plan-gate.sh — PreToolUse gate: in a project that opted in, deny a file edit
# inside the project unless an open approved plan exists. Wired per project by
# plan-gate-hook.json, beside this file; run as `sh <path>`, so POSIX only.
# Fixtures: scripts/tests/plan-gate.sh.
#
# THE APPROVAL MARKER (this header is its one owner; the plan-gates skill writes
# what it says and points here):
#
#   - A plan is docs/plans/YYYY-MM-DD-*.md under the project root: a regular
#     file, not a symlink, directly in that directory (no subdirectory).
#   - Its marker is the FIRST line starting `Status:` that comes before the first
#     `## ` heading. Lines after that heading never count, so a fenced example or
#     a quoted marker in the body opens nothing. A trailing CR is ignored.
#   - The gate is open when ANY plan's marker is exactly `Status: approved`.
#     `Status: draft`, `Status: closed`, any other value, trailing text, or no
#     marker does not open it.
#
# THE PROJECT ROOT is the git work tree top of $CLAUDE_PROJECT_DIR (which is the
# session's start directory, so a subdirectory launch must not narrow the gate),
# else $CLAUDE_PROJECT_DIR itself. Edits outside it pass; edits under
# <root>/docs/plans/ pass, so that a plan can be written while the gate is shut.
# A symlink as the last component is refused wherever it sits: the gate does not
# follow links and the write does, so one outside the root can land in a source
# file. The cost: to edit a symlinked file (one of the installer's ~/.claude
# links, say) from an opted-in project, edit the link's target by its own path,
# which is gated only if that target is inside the root.
#
# VERDICT. Allow is `allow` on stdout with exit 0; the hook's command line
# requires that word, so an empty or truncated script blocks instead of passing
# silently. Exit 2 with one `plan gate:` line on stderr denies, and every cause
# has its own text. Whenever this cannot decide, it denies.
#
# The marker is written by the model, so this forces the "stop and ask the user"
# step in front of an unplanned edit; it is not proof that a human approved. It
# sees only the file tools: a write through a shell command never reaches it.

set -u
# A cd that CDPATH resolves goes elsewhere and prints the directory, so a
# relative CLAUDE_PROJECT_DIR would yield a root nobody asked about.
unset CDPATH

# Only absolute PATH entries: a `.`, empty or relative one would run whatever the
# project holds under the name of awk, git, tr or jq. An empty PATH means the
# current directory too, hence the fallback.
clean=
set -f
IFS=:
for e in ${PATH:-}; do
  case $e in /*) clean=$clean${clean:+:}$e ;; esac
done
unset IFS
set +f
PATH=${clean:-/usr/bin:/bin}

allow() { echo allow; exit 0; }
deny() { printf 'plan gate: %s\n' "$1" >&2; exit 2; }
# A Windows drive path (either separator), and any absolute path.
is_drive() { case $1 in [A-Za-z]:/* | [A-Za-z]:\\*) ;; *) return 1 ;; esac; }
is_abs() { case $1 in /*) ;; *) is_drive "$1" ;; esac; }

# CLAUDE_WORKFLOW_JQ must be absolute too.
jq=${CLAUDE_WORKFLOW_JQ:-$(command -v jq)}
case $jq in
  '') deny "jq was not found, so the hook input cannot be read; install jq (guide/install.md, Plan gate)" ;;
  /*) ;;
  *) deny "jq is not an absolute path, so it is not run; put jq's directory on PATH as an absolute path" ;;
esac
{ [ -f "$jq" ] && [ -x "$jq" ]; } || deny "jq is not an executable file; install jq (guide/install.md, Plan gate)"

input=$(cat) || deny "cannot read the hook input"

# Three lines out: a verdict tag, the target path, the cwd. Control characters
# are refused here, before the values pass through command substitution (which
# drops NULs and trailing newlines, so the gate would judge another path than the
# tool writes). `explode`, not test(): it needs no regex support in the jq build.
# shellcheck disable=SC2016 # $p is jq's variable
filter='
  def ctrl: explode | any(. < 32 or . == 127);
  if type != "object" then "bad"
  else
    # The key the tool itself reads: a stray other one must not be judged instead.
    (if .tool_name == "NotebookEdit" then .tool_input.notebook_path else .tool_input.file_path end) as $p
    | if ($p | type) != "string" or $p == "" then "nopath"
      elif ($p | ctrl) then "ctrl"
      else "ok", $p, (.cwd | strings | select(ctrl | not)) // ""
      end
  end'
# Any jq failure discards the output: a valid object followed by garbage prints a
# verdict first and fails afterwards.
# HOME is moved because jq loads ~/.jq, which can redefine what the filter calls.
out=$(printf '%s\n' "$input" | HOME=/nonexistent "$jq" -r "$filter" 2>/dev/null) || out=
# jq.exe on Windows ends its lines with CRLF; only that CR is stripped. A literal
# CR, because BSD sed reads `\r` as the letter.
cr=$(printf '\r')
out=$(printf '%s\n' "$out" | LC_ALL=C sed "s/$cr\$//") || deny "cannot read the hook input (sed failed)"
nl='
'
case ${out%%"$nl"*} in
  ok) ;;
  nopath) deny "the tool input has no file_path or notebook_path string, so the target is unknown" ;;
  ctrl) deny "the target path holds a control character" ;;
  *) deny "cannot parse the hook input as one JSON object" ;;
esac
rest=${out#*"$nl"}
path=${rest%%"$nl"*}
cwd=
case $rest in *"$nl"*) cwd=${rest#*"$nl"} ;; esac

[ -n "${CLAUDE_PROJECT_DIR:-}" ] || deny "CLAUDE_PROJECT_DIR is not set, so the project root is unknown"

# Every GIT_* is unset for this one call: an inherited GIT_DIR, GIT_WORK_TREE or
# GIT_CEILING_DIRECTORIES would move or lose the root, and a root that moves
# leaves real project files "outside". The names come from env rather than a list
# that would age; a false name from a multi-line value only unsets nothing. The
# global and system configs are switched off too: the global one sits outside the
# root, where a broken one could be written to fail this call and narrow the root
# to the start directory.
#
# That also drops the user's safe.directory allowances, so every directory is
# trusted for this one call: it is read-only and runs no hooks, trust here only
# finds the root, and without it a repository owned by another user (containers,
# shared volumes) falls back to the start directory, which fails open from a
# subdirectory start. fsmonitor is off so that the call never starts a monitor
# command.
root=$(
  for v in $(env | LC_ALL=C sed -n 's/^\(GIT_[A-Za-z0-9_]*\)=.*/\1/p'); do unset "$v"; done
  HOME=/nonexistent XDG_CONFIG_HOME=/nonexistent GIT_CONFIG_NOSYSTEM=1 \
    git -c safe.directory='*' -c core.fsmonitor=false -C "$CLAUDE_PROJECT_DIR" rev-parse --show-toplevel 2>/dev/null
) || root=
[ -n "$root" ] || root=$CLAUDE_PROJECT_DIR
# Root and target go through the same `cd -P && pwd -P`, so they are comparable:
# symlinks resolved, and under Git Bash both in the /c/... form.
root=$(cd -P -- "$root" 2>/dev/null && pwd -P) || deny "cannot resolve the project root directory"

if ! is_abs "$path"; then
  is_abs "$cwd" || deny "the target path is relative and the hook input has no absolute cwd to resolve it"
  path=$cwd/$path
fi
# Backslashes are separators only in a Windows path, which carries a drive letter.
# Elsewhere one is part of a file name, and reading `docs\plans\x.c` as a path
# under docs/plans/ would open the gate. (\134 is tr's octal for a backslash.)
if is_drive "$path"; then
  path=$(printf '%s\n' "$path" | tr '\134' '/') || deny "cannot normalise the target path (tr failed)"
fi
# `link/` passes -L as false, so drop trailing slashes before asking.
while :; do
  case $path in
    ?*/) path=${path%/} ;;
    *) break ;;
  esac
done

# Before the root comparison, so that no link is allowed for sitting outside.
[ ! -L "$path" ] || deny "the target is a symbolic link and the gate does not follow links; edit the file it points to by its own path"

# Walk up to the nearest existing directory; the missing part is kept as `tail`.
dir=$path
tail=
while [ ! -d "$dir" ]; do
  # A dangling link would be judged by its own place, not by where it leads.
  [ ! -L "$dir" ] || deny "the target path goes through a symlink that does not lead to a directory"
  case $dir in
    */*) ;;
    *) deny "cannot resolve any directory of the target path" ;;
  esac
  seg=${dir##*/}
  dir=${dir%/*}
  tail=$seg${tail:+/$tail}
  [ -n "$dir" ] || dir=/
done
# `.` and `..` under a directory that does not exist cannot be resolved, and
# would make a textual prefix test lie.
case /$tail/ in
  */./* | */../*) deny "the target path has a . or .. segment below a directory that does not exist" ;;
esac
base=$(cd -P -- "$dir" 2>/dev/null && pwd -P) || deny "cannot resolve the target's directory"

# pwd -P keeps a leading `//` in bash (sh on macOS and Git Bash), which would put
# `//path/to/project/x` "outside". Squeeze both sides the same way.
squeeze() { printf '%s\n' "$1" | tr -s /; }
r=$(squeeze "$root") || deny "cannot normalise the project root (tr failed)"
r=${r%/}
res=$(squeeze "$base${tail:+/$tail}") || deny "cannot normalise the resolved target (tr failed)"

# Case-folded, for case-insensitive filesystems. Folding can only widen what
# counts as inside, so it errs shut.
fold() { printf '%s\n' "$1" | tr '[:upper:]' '[:lower:]'; }
low_r=$(fold "$r") || deny "cannot case-fold the project root (tr failed)"
low_res=$(fold "$res") || deny "cannot case-fold the resolved target (tr failed)"
case $low_res in
  "$low_r" | "$low_r"/*) ;;
  *) allow ;;
esac
# Case-sensitive on purpose: this one allows.
case $res in
  "$r"/docs/plans/*) allow ;;
esac

# The glob fills "$@" directly, and the list is rebuilt one by one only if a
# match is not a regular non-symlink file: appending each plan to "$@" is
# quadratic (measured 1.2 s at 2000 plans), and the hook has a timeout.
# The glob's own no-match result is a literal pattern, which -f rejects.
plan_file() { [ -f "$1" ] && [ ! -L "$1" ]; }
set -- "$r"/docs/plans/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-*.md
odd=
for f in "$@"; do plan_file "$f" || { odd=1; break; }; done
if [ -n "$odd" ]; then
  set --
  for f in "$r"/docs/plans/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-*.md; do
    if plan_file "$f"; then set -- "$@" "$f"; fi
  done
fi

# The directory is named in full: the root can be above the directory the session
# started in, where a relative docs/plans/ would not count.
no_plan="no open approved plan, so this edit is blocked. Write a plan under $r/docs/plans/ (the plan-gates skill), then STOP and ask the user to approve it. Do not write this file with Bash or any other tool, and never mark a plan approved without the user's own message."
# With no operand awk would read stdin instead of failing.
[ "$#" -gt 0 ] || deny "$no_plan"
# One awk pass over all of them: a shell loop forking per plan was some 45 times
# slower at 500 plans, and the hook has a timeout.
awk '
  FNR == 1 { done = 0 }
  done { next }
  { sub(/\r$/, "") }
  /^## / { done = 1; next }
  /^Status:/ { if ($0 == "Status: approved") { found = 1; exit } done = 1 }
  END { exit !found }
' "$@" 2>/dev/null
case $? in
  0) allow ;;
  1) deny "$no_plan" ;;
  *) deny "could not read the plan files under docs/plans/, so approval cannot be checked" ;;
esac
