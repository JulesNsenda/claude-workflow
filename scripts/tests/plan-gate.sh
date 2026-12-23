#!/usr/bin/env bash
#
# plan-gate.sh — fixture tests for the plan gate (skills/plan-gates/plan-gate.sh)
# and the hook fragment that wires it (plan-gate-hook.json, beside it). A gate
# that fails open looks exactly like one that was never needed, and one that
# fails shut blocks every edit of an opted-in project, so both directions are
# cases here.
#
# The matcher and the command line are extracted from the fragment, so what is
# tested is what ships. The command runs under `sh -c`: the fragment sets no
# `shell`, so on POSIX Claude Code runs the line with /bin/sh (measured on
# 2.1.356, where even `shell: bash` ran /bin/sh). Which shell Windows picks for a
# hook with no `shell` key is unmeasured: Git Bash is expected where it is
# installed; without it PowerShell fails to parse the line, exits 1, and Claude
# Code blocks (measured by the plan panel). The command gets a scratch HOME whose ~/.claude/skills/plan-gates/plan-gate.sh is a copy of the script,
# and a scratch project as CLAUDE_PROJECT_DIR. The suite's own `sh` runs the
# line; the line runs the script with the first `sh` on the case's PATH.
# PLAN_GATE=<file> tests another copy of the script and PLAN_GATE_HOOK=<file>
# another fragment — that is how a mutant is checked.
#
# git-foreign-owner does not build a repository owned by another user, which
# needs root or a second user. It sets git's own test switch,
# GIT_TEST_ASSUME_DIFFERENT_OWNER, from a `git` wrapper on PATH (the gate unsets
# GIT_*, so the variable cannot come in from outside). Where this git does not
# refuse the fixture with the switch set, the case is skipped and counted in the
# summary's `skipped`, not as passed or failed, so a CI run may skip it.
#
# An allow case is built so that only its own path can open it (usually: no
# approved plan anywhere), and a deny case so that only its own guard can shut it.
#
# Each case asserts the exit status AND the specific message, or silence. Mutants,
# each deleting or weakening one guard of the script unless said otherwise, with
# the case that fails ((msg): the call is still denied, so only the message tells):
#   M1  the override test removed from the command line           override-*
#   M2  the command line's missing-script test removed            script-missing
#   M2a (msg) the command line's failed-script branch removed     script-failing
#   M2b the command line accepts any verdict                      script-empty
#   M2c (msg) its "failed" message printed for a denial too       deny-one-line
#   M2d its PATH rebuild removed                                  path-relative-sh
#   M2e its PATH fallback removed                                 path-all-relative
#   M2f its absolute-HOME check removed                           home-relative
#   M3  (msg) no jq-not-found guard                               jq-not-on-path
#   M4  no absolute-path check of jq                              jq-relative
#   M5  (msg) no executable check of jq                           jq-missing
#   M5a (msg) ... the -x half only                                jq-not-executable
#   M6  a failed jq keeps its partial output                      stdin-trailing-garbage
#   M7  (msg) the unparseable branch allows                       stdin-not-json
#   M8  (msg) no string check on the path                         path-not-string
#   M9  no control-character check                                control-character
#   M10 (msg) no CLAUDE_PROJECT_DIR check                         project-dir-unset
#   M11 GIT_* not unset for the root lookup                       git-env-inherited
#   M12 no git lookup: the root is the start directory            subdirectory-start
#   M13 the root not resolved with cd -P                          root-symlinked-non-git
#   M14 the target directory not resolved with cd -P              root-reached-by-symlink
#   M15 no `unset CDPATH`                                         cdpath
#   M16 (msg) backslashes not normalised                          backslash-path
#   M16a every backslash normalised, drive path or not            literal-backslash-name
#   M16b (msg) a backslash drive path not taken for one           backslash-path, -relative
#   M17 a drive letter not absolute                               drive-absolute
#   M18 (msg) a relative path not joined to the cwd               relative-inside
#   M19 (msg) a relative path with no cwd not refused             relative-no-cwd
#   M20 (msg) trailing slashes kept                               symlink-trailing-slash
#   M21 a final symlink not refused                               symlink-final-*, -dir-leading-out
#   M21a a final symlink refused only after the outside test      symlink-final-outside
#   M22 a dangling symlink directory not refused                  symlink-dangling-dir
#   M23 no . / .. refusal in the tail                             dotdot-in-tail
#   M23a ... the `.` half only                                    dot-in-tail
#   M24 slashes not squeezed                                      double-slash-bash-sh
#   M25 no case folding                                           case-variant
#   M26 prefix compare without the `/`                            sibling-prefix
#   M27 the root itself not inside                                root-itself
#   M28 everything outside denied                                 outside-root
#   M29 no docs/plans allow                                       plans-dir-absent
#   M30 the plan glob takes every *.md                            marker-undated
#   M31 symlinked plan files read                                 marker-symlinked-plan
#   M32 non-regular plan paths read                               marker-directory-plan
#   M33 CR not stripped                                           marker-crlf
#   M34 header not ended by `## `                                 marker-after-heading
#   M35 a later Status: line can still open                       marker-first-line-wins
#   M36 the marker matched as a prefix                            marker-trailing-text
#   M37 the per-file state not reset                              marker-second-plan
#   M38 (msg) an awk failure read as "no plan"                    awk-failure
#   M39 the fragment's structure changed: matcher, handler type,
#       timeout, onFailure, an added key or a second handler      fragment-structure
#   M40 (msg) the deny text names docs/plans/ relatively          subdirectory-plans-dir
#   M41 an allow path of the script prints no verdict             verdict-*
#   M42 the script's PATH rebuild removed                         path-relative-awk-script
#   M43 (msg) the script's PATH fallback removed                  path-all-relative-script
#   M44 the docs/plans/ allow compared case-folded                plans-other-case
#   M45 file_path read for every tool, notebook_path as fallback  notebook-stray-file-path
#   M46 jq run with the real HOME                                 jq-home-override
#   M47 (msg) jq's CR not stripped                                jq-crlf
#   M48 the cwd not checked for control characters                cwd-newline
#   M49 an empty path accepted                                    path-empty
#   M50 a missing top-level directory not walked up to /          outside-missing-top
#   M51 git run with the real HOME and XDG_CONFIG_HOME            git-config-broken
#   M51a ... the real HOME only                                   git-home-broken
#   M51b ... the real XDG_CONFIG_HOME only                        git-xdg-broken
#   M52 no safe.directory on the root lookup                      git-foreign-owner
#   M53 no file test on jq: a directory accepted                  jq-directory
#   M54 DEL not counted as a control character                    control-character-del
#   M55 no guard after cat (msg), sed (msg)                       cat-failure, sed-failure
#   M56 no guard after a tr call                                  tr-failure-* (only the
#       two -target ones allow; the other three (msg))
#   M57 no guard after the cd into the target's directory         target-dir-unenterable
#   M58 the root keeps its trailing slash                         root-is-filesystem-root
#   M59 plans or the docs/plans/ allow read under the start dir   subdirectory-start-*
#   M60 the root not quoted in the inside pattern                 root-with-glob-chars
#   M61 (msg) a forward-slash drive path not taken for one        drive-cwd-forward-slash
#   M62 a mixed-separator drive path not normalised               drive-mixed-separators
#   M63 (msg) only one trailing slash dropped                     symlink-two-trailing-slashes
#   M64 the plan glob not ending in .md                           marker-not-md
#   M65 the command line takes `allow` anywhere in the output      script-noisy
#   M66 the plan list not rebuilt when a match is odd             marker-symlinked-plan
#   M67 the rebuilt plan list drops the regular plans             marker-odd-beside-approved
# target-dir-unenterable is skipped for a user who can enter a mode 000
# directory (root); `setpriv --bounding-set=-dac_override,-dac_read_search` runs
# it from a root shell.
# No mutant above fails for: the `[ "$#" -gt 0 ]` guard (stdin is already at EOF
# after the hook input is read, so awk without operands finds nothing and gives
# the same denial), the LC_ALL=C on the two seds (only BSD sed stops at bytes the locale cannot read),
# GIT_CONFIG_NOSYSTEM on the root lookup (a fixture cannot write the system
# config), core.fsmonitor=false there (this rev-parse reads no index, so git
# starts no monitor without it either), and this suite's own refusal to build fixtures inside a git work tree.
#
# Usage, from anywhere:  bash scripts/tests/plan-gate.sh

set -u

root=$(cd "$(dirname "$0")/../.." && pwd) || { echo "plan-gate fixtures: cannot find the repo root" >&2; exit 2; }
command -v jq >/dev/null || { echo "plan-gate fixtures: needs jq, which the gate reads its input with" >&2; exit 2; }
F=$(mktemp -d) || { echo "plan-gate fixtures: mktemp failed" >&2; exit 2; }
trap 'rm -rf "$F"' EXIT
# The paths below are compared with the gate's resolved ones (macOS's temp dir is
# behind a symlink).
F=$(cd -P "$F" && pwd -P) || exit 2
# Fixture setup must not inherit the caller's git state or global config, and the
# gate must not inherit a setting of its own from the shell that runs the suite.
for v in ${!GIT_@}; do unset "$v"; done
unset CDPATH CLAUDE_PLAN_GATE CLAUDE_WORKFLOW_JQ CLAUDE_PROJECT_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
# The gate unsets the ceiling below before it looks for a root, so inside a work
# tree every non-git fixture would get that tree as its root and pass for that.
if git -C "$F" rev-parse --show-toplevel > /dev/null 2>&1; then
  echo "plan-gate fixtures: the temp dir $F is inside a git work tree; set TMPDIR outside one" >&2; exit 2
fi
export GIT_CEILING_DIRECTORIES="$F"

src=${PLAN_GATE:-$root/skills/plan-gates/plan-gate.sh}
fragment=${PLAN_GATE_HOOK:-$root/skills/plan-gates/plan-gate-hook.json}
# tr: a Windows jq ends its lines with CRLF.
command_line=$(jq -r '.hooks.PreToolUse[0].hooks[0].command // empty' "$fragment" | tr -d '\r')
[ -n "$command_line" ] || { echo "plan-gate fixtures: no hook command in $fragment — extraction is broken" >&2; exit 2; }

home="$F/home"; mkdir -p "$home/.claude/skills/plan-gates" "$F/nohome" "$F/cwd"
cp "$src" "$home/.claude/skills/plan-gates/plan-gate.sh" || exit 2
# Absolute, so that a case can give the hook a PATH that would find another sh.
SH=$(command -v sh)

pass=0; fail=0; skip=0
ok() { echo "ok   $1"; pass=$((pass + 1)); }
ko() { echo "FAIL $1: $2"; fail=$((fail + 1)); }
skipped() { echo "skip $1: $2"; skip=$((skip + 1)); }
# stub FILE BODY: an executable sh script standing in for a tool.
stub() {
  if ! { mkdir -p "${1%/*}" && printf '#!/bin/sh\n%s\n' "$2" > "$1" && chmod +x "$1"; }; then
    echo "plan-gate fixtures: cannot build $1" >&2; exit 2
  fi
}

# new_repo NAME: a fresh git project with one source file and no docs/plans; sets
# $p, and $proj to it.
new_repo() {
  p="$F/$1"; proj=$p
  if ! { mkdir -p "$p/src" && printf 'x\n' > "$p/src/a.c" && git init -q "$p"; }; then
    echo "plan-gate fixtures: cannot build $p" >&2; exit 2
  fi
}
# plan FILE LINE...: writes those lines to $p/docs/plans/FILE.
plan() {
  local f=$1; shift
  mkdir -p "$p/docs/plans/$(dirname "$f")" && printf '%s\n' "$@" > "$p/docs/plans/$f"
}
approved() { plan 2026-01-01-ok.md '# Plan' '' 'Status: approved' '' '## Goal'; }
# use_main: back to the first project.
use_main() { p="$F/main"; proj=$p; }

# input PATH [CWD] [KEY]: the hook's stdin for an Edit of PATH.
input() {
  jq -cn --arg p "$1" --arg c "${2-$p}" --arg k "${3:-file_path}" \
    '{tool_name: (if $k == "notebook_path" then "NotebookEdit" else "Edit" end), cwd: $c, tool_input: {($k): $p}}'
}

# run STDIN ARG...: runs sh with ARGs under env, with CLAUDE_PROJECT_DIR=$proj and
# what the array `with` adds: NAME=VALUE settings, or `env -u NAME` to drop one.
# Sets rc, out, err. The hook's own cwd is not the project, so a relative path
# that is not joined to the input's cwd cannot resolve by luck.
with=()
run() {
  local stdin=$1; shift
  rc=0
  out=$(cd "$F/cwd" && printf '%s' "$stdin" | env HOME="$home" CLAUDE_PROJECT_DIR="$proj" \
    "${with[@]+"${with[@]}"}" "$SH" "$@" 2>"$F/err") || rc=$?
  err=$(cat "$F/err")
}
# hook STDIN: runs the shipped command line.
hook() { run "$1" -c "$command_line"; }
# script STDIN: runs the script itself, without the command line.
script() { run "$1" "$home/.claude/skills/plan-gates/plan-gate.sh"; }
# verdict NAME: the last script call gave the allow verdict and nothing else.
verdict() {
  if [ "$rc" -eq 0 ] && [ "$out" = allow ] && [ -z "$err" ]; then ok "$1"
  else ko "$1" "want exit 0 and allow, got exit $rc: $out $err"; fi
}
# allow NAME: the last hook call allowed, silently.
allow() {
  if [ "$rc" -eq 0 ] && [ -z "$out" ] && [ -z "$err" ]; then ok "$1"
  else ko "$1" "want a silent exit 0, got exit $rc: $out $err"; fi
}
# deny NAME TEXT: the last hook call denied with that message.
deny() {
  if [ "$rc" -ne 2 ]; then ko "$1" "want exit 2, got exit $rc: $out $err"; return; fi
  case $err in
    *"plan gate: $2"*) ok "$1" ;;
    *) ko "$1" "message not found: plan gate: $2: $err" ;;
  esac
}
no_plan='no open approved plan, so this edit is blocked'

# --- the fragment
# The whole structure, not chosen keys: another `type`, an `async`, a `shell` or a
# second handler each changes what the harness does with the line. Without
# onFailure a hook that times out ALLOWS the edit; with a `shell: bash` that
# cannot be spawned, onFailure is ignored and the edit passes. The command itself
# is what every case below runs.
if ! differs=$(jq -r '
  def want($what; $got; $need): if $got == $need then empty else "\($what) is \($got | tojson), want \($need | tojson)" end;
  [ want("the top-level keys"; keys; ["hooks"]),
    want("the keys under hooks"; .hooks | keys; ["PreToolUse"]),
    want("the number of PreToolUse entries"; .hooks.PreToolUse | length; 1),
    want("the keys of the entry"; .hooks.PreToolUse[0] | keys; ["hooks", "matcher"]),
    want("the matcher"; .hooks.PreToolUse[0].matcher; "Edit|Write|MultiEdit|NotebookEdit"),
    want("the number of handlers"; .hooks.PreToolUse[0].hooks | length; 1),
    want("the handler without its command"; .hooks.PreToolUse[0].hooks[0] | del(.command);
         {"type": "command", "timeout": 10, "onFailure": "block"})
  ] | join("; ")' "$fragment" 2>&1); then ko fragment-structure "jq cannot read it: $differs"
elif [ -n "$(printf '%s' "$differs" | tr -d '\r')" ]; then ko fragment-structure "$differs"
else ok fragment-structure; fi

# --- the command line: override and missing script
new_repo main
for h in "$home" "$F/nohome"; do
  n=override-on; [ "$h" = "$home" ] || n=override-script-absent
  with=(HOME="$h" CLAUDE_PLAN_GATE=off); hook "$(input "$p/src/a.c")"
  if [ "$rc" -eq 0 ] && [ ! -s "$F/err" ] \
    && [ "$(printf '%s' "$out" | jq -r .systemMessage 2>/dev/null | tr -d '\r')" = "plan gate OFF for this session (override set)" ]; then ok "$n"
  else ko "$n" "want exit 0 with the systemMessage JSON, got exit $rc: $out $err"; fi
done
with=(CLAUDE_PLAN_GATE=1); hook "$(input "$p/src/a.c")"; deny override-only-off "$no_plan"
with=(HOME="$F/nohome"); hook "$(input "$p/src/a.c")"; deny script-missing 'the gate script is missing; ask the user'
# A script that fails some other way must still block: any exit but 0 or 2 lets
# the call through.
mkdir -p "$F/badhome/.claude/skills/plan-gates"
printf 'exit 1\n' > "$F/badhome/.claude/skills/plan-gates/plan-gate.sh"
with=(HOME="$F/badhome"); hook "$(input "$p/src/a.c")"; deny script-failing 'the gate script failed (exit 1)'
# An empty script exits 0: without the verdict it would allow every edit.
: > "$F/badhome/.claude/skills/plan-gates/plan-gate.sh"
hook "$(input "$p/src/a.c")"; deny script-empty 'the gate script did not print the allow verdict'
# The verdict is the whole output, not a line or a substring of it.
printf 'echo noise; echo allow\n' > "$F/badhome/.claude/skills/plan-gates/plan-gate.sh"
hook "$(input "$p/src/a.c")"; deny script-noisy 'the gate script did not print the allow verdict'
with=()
# A relative HOME would look the script up under the hook's cwd; this one allows.
mkdir -p "$F/cwd/rel/.claude/skills/plan-gates"
printf 'echo allow\n' > "$F/cwd/rel/.claude/skills/plan-gates/plan-gate.sh"
with=(HOME=rel); hook "$(input "$p/src/a.c")"; deny home-relative 'HOME is not an absolute path'
with=(env -u HOME); hook "$(input "$p/src/a.c")"; deny home-unset 'HOME is not an absolute path'
with=()
# An ordinary denial says its own cause and nothing from the command line.
hook "$(input "$p/src/a.c")"
if [ "$rc" -eq 2 ] && [ "$(grep -c '' "$F/err")" -eq 1 ] && grep -q "^plan gate: no open approved plan" "$F/err"; then ok deny-one-line
else ko deny-one-line "want exit 2 and the script's one line, got exit $rc: $err"; fi

# --- jq
with=(CLAUDE_WORKFLOW_JQ=/nonexistent); hook "$(input "$p/src/a.c")"; deny jq-missing 'jq is not an executable file'
# A relative jq that would work, so that only the absolute-path check refuses it.
mkdir -p "$F/cwd/rel" && ln -s "$(command -v jq)" "$F/cwd/rel/jq"
with=(CLAUDE_WORKFLOW_JQ=rel/jq); hook "$(input "$p/src/a.c")"; deny jq-relative 'jq is not an absolute path'
: > "$F/noexec-jq"
with=(CLAUDE_WORKFLOW_JQ="$F/noexec-jq"); hook "$(input "$p/src/a.c")"; deny jq-not-executable 'jq is not an executable file'
# A directory passes -x, so only the file test refuses it.
with=(CLAUDE_WORKFLOW_JQ="$F/nohome"); hook "$(input "$p/src/a.c")"; deny jq-directory 'jq is not an executable file'
# A jq that ends its lines with CRLF, as jq.exe does.
stub "$F/crlfjq" "\"$(command -v jq)\" \"\$@\" | awk '{ printf \"%s\\r\\n\", \$0 }'"
with=(CLAUDE_WORKFLOW_JQ="$F/crlfjq"); hook "$(input "$p/src/a.c")"; deny jq-crlf "$no_plan"
# A ~/.jq that empties `explode` would turn the control-character test off.
printf 'def explode: [];\n' > "$home/.jq"
with=(); hook "$(input "$F/cwd/a
b")"; deny jq-home-override 'the target path holds a control character'
rm "$home/.jq"
# A PATH holding what the hook runs, and no jq.
mkdir -p "$F/nojq"
for t in sh cat tr env sed git awk; do ln -s "$(command -v "$t")" "$F/nojq/$t" || exit 2; done
with=(PATH="$F/nojq"); hook "$(input "$p/src/a.c")"; deny jq-not-on-path 'jq was not found'
with=()

# --- PATH. The hook's cwd holds tools that would open the gate; a draft plan only.
new_repo relpath; plan 2026-01-01-d.md '# P' 'Status: draft'
# This awk "finds" an approved plan.
stub "$F/cwd/awk" 'exit 0'
with=(PATH=".:$PATH"); hook "$(input "$p/src/a.c")"; deny path-relative-awk "$no_plan"
script "$(input "$p/src/a.c")"; deny path-relative-awk-script "$no_plan"
# This sh gives the verdict without looking.
stub "$F/cwd/sh" 'echo allow'
hook "$(input "$p/src/a.c")"; deny path-relative-sh "$no_plan"
# Nothing absolute left: an empty PATH would mean the current directory.
with=(PATH=. CLAUDE_WORKFLOW_JQ="$(command -v jq)"); hook "$(input "$p/src/a.c")"; deny path-all-relative "$no_plan"
script "$(input "$p/src/a.c")"; deny path-all-relative-script "$no_plan"
with=()
rm "$F/cwd/awk" "$F/cwd/sh"
use_main

# --- stdin. Each of these would be allowed if its guard were gone: the target is
# outside the project.
hook '{not json'; deny stdin-not-json 'cannot parse the hook input as one JSON object'
hook ''; deny stdin-empty 'cannot parse the hook input as one JSON object'
hook '[]'; deny stdin-not-object 'cannot parse the hook input as one JSON object'
hook "$(input "$F/cwd/x") {not json"; deny stdin-trailing-garbage 'cannot parse the hook input as one JSON object'
hook '{"tool_input":{"file_path":7}}'; deny path-not-string 'the tool input has no file_path or notebook_path string'
hook '{"tool_input":{}}'; deny path-absent 'the tool input has no file_path or notebook_path string'
# Joined to its cwd an empty path would be the cwd, outside the project.
hook "$(input '' "$F/cwd")"; deny path-empty 'the tool input has no file_path or notebook_path string'
hook "$(input "$F/cwd/a
b")"; deny control-character 'the target path holds a control character'
hook "$(input "$F/cwd/a"$'\177'b)"; deny control-character-del 'the target path holds a control character'

# --- a tool the script pipes through fails. Without the guard after each call the
# value is empty, and an empty resolved target counts as outside the project.
stub "$F/badcat/cat" 'exit 1'; stub "$F/badsed/sed" 'exit 1'
# This tr fails on call number TR_FAIL only.
stub "$F/badtr/tr" "n=\$((\$(cat \"$F/trn\" 2>/dev/null || echo 0) + 1)); echo \"\$n\" > \"$F/trn\"
[ \"\$n\" != \"\$TR_FAIL\" ] || exit 1
exec \"$(command -v tr)\" \"\$@\""
with=(PATH="$F/badcat:$PATH"); hook "$(input "$p/src/a.c")"; deny cat-failure 'cannot read the hook input'
with=(PATH="$F/badsed:$PATH"); hook "$(input "$p/src/a.c")"; deny sed-failure 'cannot read the hook input (sed failed)'
tr_fails() { # NAME CALL PATH TEXT
  rm -f "$F/trn"; with=(PATH="$F/badtr:$PATH" TR_FAIL="$2"); hook "$(input "$3")"; deny "$1" "$4"
}
tr_fails tr-failure-squeeze-root 1 "$p/src/a.c" 'cannot normalise the project root'
tr_fails tr-failure-squeeze-target 2 "$p/src/a.c" 'cannot normalise the resolved target'
tr_fails tr-failure-fold-root 3 "$p/src/a.c" 'cannot case-fold the project root'
tr_fails tr-failure-fold-target 4 "$p/src/a.c" 'cannot case-fold the resolved target'
tr_fails tr-failure-drive-path 1 'C:\nowhere\a.c' 'cannot normalise the target path'
with=()

# --- project root
with=(env -u CLAUDE_PROJECT_DIR); hook "$(input "$F/cwd/x")"; deny project-dir-unset 'CLAUDE_PROJECT_DIR is not set'
with=()
proj="$F/nope"; hook "$(input "$F/cwd/x")"; deny project-dir-gone 'cannot resolve the project root directory'
# `/` as the project directory: everything is inside it.
proj=/; hook "$(input /nonexistent-plan-gate-fixture/a.c)"; deny root-is-filesystem-root "$no_plan"
proj=$p

hook "$(input "$F/cwd/x")"; allow outside-root
script "$(input "$F/cwd/x")"; verdict verdict-outside
hook "$(input /nonexistent-plan-gate-fixture/a.c)"; allow outside-missing-top
mkdir -p "$F/main-other"; hook "$(input "$F/main-other/a.c")"; allow sibling-prefix
hook "$(input "$p/src/a.c")"; deny inside-no-plan "$no_plan"
case $err in
  *CLAUDE_PLAN_GATE*) ko no-plan-text-keeps-override-quiet "the deny text names the override variable: $err" ;;
  *"STOP and ask the user to approve it"*"with Bash or any other tool"*"never mark a plan approved without the user's own message"*) ok no-plan-text-keeps-override-quiet ;;
  *) ko no-plan-text-keeps-override-quiet "the deny text lacks its instructions: $err" ;;
esac
hook "$(input "$p")"; deny root-itself "$no_plan"
hook "$(input "$p/src/new/a.c")"; deny new-dir-inside "$no_plan"
# docs/ does not exist yet in this repo.
hook "$(input "$p/docs/plans/2026-01-01-x.md")"; allow plans-dir-absent
script "$(input "$p/docs/plans/2026-01-01-x.md")"; verdict verdict-plans
# The allow is case-sensitive, unlike the inside test.
hook "$(input "$p/DOCS/plans/x.c")"; deny plans-other-case "$no_plan"
hook "$(input "$p/docs/plans/sub/new/x.md")"; allow plans-new-subdir
hook "$(input "$p/docs/other.md")"; deny docs-outside-plans "$no_plan"
hook "$(input "$p/src/a.c" "$p" notebook_path)"; deny notebook-path "$no_plan"
# NotebookEdit writes notebook_path, whatever else the input carries.
hook "$(jq -cn --arg n "$p/src/n.ipynb" --arg f "$p/docs/plans/x.md" --arg c "$p" \
  '{tool_name: "NotebookEdit", cwd: $c, tool_input: {file_path: $f, notebook_path: $n}}')"
deny notebook-stray-file-path "$no_plan"

# Subdirectory start: the root is still the work tree's top.
proj="$p/src"; hook "$(input "$p/docs/x.md")"; deny subdirectory-start "$no_plan"
case $err in
  *"Write a plan under $p/docs/plans/ "*) ok subdirectory-plans-dir ;;
  *) ko subdirectory-plans-dir "the deny text does not name $p/docs/plans/: $err" ;;
esac
# Both allows are judged by the root's docs/plans/, not the start directory's.
hook "$(input "$p/docs/plans/2026-01-01-x.md")"; allow subdirectory-start-plan-write
new_repo subok; approved; proj="$p/src"; hook "$(input "$p/src/a.c")"; allow subdirectory-start-approved
use_main; proj="$p/src"
# Each of these, honoured, would move the root or lose it.
with=(GIT_DIR="$F/main-other" GIT_WORK_TREE="$F/main-other"); hook "$(input "$p/docs/x.md")"; deny git-env-inherited "$no_plan"
with=(GIT_CEILING_DIRECTORIES="$p"); hook "$(input "$p/docs/x.md")"; deny git-env-ceiling "$no_plan"
with=()
# A git config git cannot parse, where it would read one: the lookup must not.
# The file edited is outside the start directory, so a lost root would allow it.
mkdir -p "$p/sub" "$home/.config/git"; proj="$p/sub"
printf '[[[\n' > "$home/.gitconfig"
hook "$(input "$p/src/a.c")"; deny git-home-broken "$no_plan"
printf '[[[\n' > "$home/.config/git/config"
with=(XDG_CONFIG_HOME="$home/.config"); hook "$(input "$p/src/a.c")"; deny git-config-broken "$no_plan"
rm "$home/.gitconfig"
hook "$(input "$p/src/a.c")"; deny git-xdg-broken "$no_plan"
rm "$home/.config/git/config"
with=()
# A repository git takes for another user's, with no allowance it can read.
stub "$F/foreigngit/git" "GIT_TEST_ASSUME_DIFFERENT_OWNER=1 exec \"$(command -v git)\" \"\$@\""
refusal=$("$F/foreigngit/git" -C "$p/sub" rev-parse --show-toplevel 2>&1)
case $refusal in
  *"dubious ownership"*)
    with=(PATH="$F/foreigngit:$PATH"); hook "$(input "$p/src/a.c")"; deny git-foreign-owner "$no_plan"
    with=() ;;
  *) skipped git-foreign-owner "this git does not refuse a repository under GIT_TEST_ASSUME_DIFFERENT_OWNER: $refusal" ;;
esac
proj=$p

# A directory the gate cannot enter. Without the guard the target resolves to
# `/x.c`, outside the project. A user who can enter it anyway (root) skips.
mkdir -p "$p/locked" && chmod 000 "$p/locked" || exit 2
if (cd "$p/locked") 2>/dev/null; then
  skipped target-dir-unenterable "this user enters a mode 000 directory"
else
  hook "$(input "$p/locked/x.c")"; deny target-dir-unenterable "cannot resolve the target's directory"
fi
chmod 755 "$p/locked"
# A project path that reads as a glob pattern must be compared as text.
new_repo 'g [a] *'
hook "$(input "$p/src/a.c")"; deny root-with-glob-chars "$no_plan"
hook "$(input "$p/docs/plans/2026-01-01-x.md")"; allow root-with-glob-chars-plans
approved; hook "$(input "$p/src/a.c")"; allow root-with-glob-chars-approved
use_main

ln -s "$p" "$F/rootlink"
hook "$(input "$F/rootlink/src/a.c")"; deny root-reached-by-symlink "$no_plan"
mkdir -p "$F/plain/src"; ln -s "$F/plain" "$F/plainlink"
proj="$F/plainlink"; hook "$(input "$F/plain/src/a.c")"; deny root-symlinked-non-git "$no_plan"
# A relative project dir in a non-git tree, with a CDPATH that holds the same name.
mkdir -p "$F/cwd/relproj" "$F/elsewhere/relproj"
proj=relproj; with=(CDPATH="$F/elsewhere"); hook "$(input "$F/cwd/relproj/a.c")"; deny cdpath "$no_plan"
with=(); proj=$p

# A Windows drive path. Here `C:` is an ordinary directory name, relative to the
# hook's cwd, holding a project of its own.
win="$F/cwd/C:/proj"
if ! { mkdir -p "$win/src" && git init -q "$win"; }; then
  echo "plan-gate fixtures: cannot build $win (the filesystem must take a directory named C:)" >&2; exit 2
fi
proj=$win
hook "$(input 'C:\proj\src\a.c')"; deny backslash-path "$no_plan"
hook "$(input 'src\a.c' 'C:\proj')"; deny backslash-relative "$no_plan"
hook "$(input C:/proj/src/a.c "$F/main-other")"; deny drive-absolute "$no_plan"
hook "$(input src/a.c C:/proj)"; deny drive-cwd-forward-slash "$no_plan"
hook "$(input 'C:/proj\src\a.c')"; deny drive-mixed-separators "$no_plan"
proj=$p
# Outside a drive path a backslash is part of the name: this is a file in the
# root, not one under docs/plans/.
hook "$(input "$p/docs\\plans\\x.c")"; deny literal-backslash-name "$no_plan"
hook "$(input src/a.c "$p")"; deny relative-inside "$no_plan"
hook "$(input x "$F/main-other")"; allow relative-outside
hook "$(input src/a.c '')"; deny relative-no-cwd 'the target path is relative and the hook input has no absolute cwd'
hook "$(input x.c "$F/cwd/a
b")"; deny cwd-newline 'the target path is relative and the hook input has no absolute cwd'
hook "$(input Z:/nowhere/a.c "$p")"; deny drive-letter 'cannot resolve any directory of the target path'

hook "$(input "/$p/src/a.c")"; deny double-slash "$no_plan"
# dash (CI's sh) collapses a leading `//` by itself; bash, which is sh on macOS
# and under Git Bash, keeps it. So this one case runs with bash as sh.
stub "$F/bashsh/sh" "exec \"$(command -v bash)\" --posix \"\$@\""
with=(PATH="$F/bashsh:$PATH"); hook "$(input "/$p/src/a.c")"; deny double-slash-bash-sh "$no_plan"
with=()
# The prefix in another case. Where the filesystem folds case this is the same
# file; here it is a path that does not exist, and counts as inside all the same.
hook "$(input "$F/MAIN/src/a.c")"; deny case-variant "$no_plan"

# A directory is there for each `..` to start from, so without the refusal the
# tail would sit under docs/plans/ by its text and pass.
mkdir -p "$p/docs/plans"
hook "$(input "$p/docs/plans/new/../../../src/a.c")"; deny dotdot-in-tail 'the target path has a . or .. segment'
hook "$(input "$p/docs/plans/new/./a.md")"; deny dot-in-tail 'the target path has a . or .. segment'

# A final symlink is refused wherever it sits. Each would be allowed if it were
# judged by its place or its destination alone: under docs/plans/, leading
# outside the root, or sitting outside it.
ln -s ../../src/a.c "$p/docs/plans/link.c"
hook "$(input "$p/docs/plans/link.c")"; deny symlink-final-in-plans 'the target is a symbolic link and the gate does not follow links'
ln -s ../../src "$p/docs/plans/dirlink"
hook "$(input "$p/docs/plans/dirlink/")"; deny symlink-trailing-slash 'the target is a symbolic link'
hook "$(input "$p/docs/plans/dirlink//")"; deny symlink-two-trailing-slashes 'the target is a symbolic link'
ln -s "$F/main-other" "$p/extdir"
hook "$(input "$p/extdir")"; deny symlink-dir-leading-out 'the target is a symbolic link'
ln -s "$p/src/a.c" "$F/cwd/outlink.c"
hook "$(input "$F/cwd/outlink.c")"; deny symlink-final-outside 'the target is a symbolic link'
printf 'x\n' > "$F/cwd/real.md"; ln -s "$F/cwd/real.md" "$F/cwd/homelink.md"
hook "$(input "$F/cwd/homelink.md")"; deny symlink-outside-root 'the target is a symbolic link'
ln -s "$p/newdir" "$F/cwd/dangling"
hook "$(input "$F/cwd/dangling/a.c")"; deny symlink-dangling-dir 'the target path goes through a symlink that does not lead to a directory'

# --- the approval marker. A fresh repo per case, so each plan is the only one.
n=0
marker() { # NAME allow|deny FILE LINE...
  local name=$1 want=$2; shift 2
  n=$((n + 1)); new_repo "m$n"; plan "$@"
  hook "$(input "$p/src/a.c")"
  if [ "$want" = allow ]; then allow "$name"; else deny "$name" "$no_plan"; fi
}
d=2026-01-01-x.md
marker marker-approved allow "$d" '# P' '' 'Status: approved' 'Approved by: "go"' '' '## Goal'
marker marker-draft deny "$d" '# P' 'Status: draft'
marker marker-closed deny "$d" '# P' 'Status: closed'
marker marker-none deny "$d" '# P' 'text'
marker marker-trailing-text deny "$d" '# P' 'Status: approved later'
marker marker-indented deny "$d" '# P' '  Status: approved'
marker marker-after-heading deny "$d" '# P' '' '## Goal' '```' 'Status: approved' '```'
marker marker-first-line-wins deny "$d" '# P' 'Status: closed' 'Status: approved'
marker marker-crlf allow "$d" $'# P\r' $'\r' $'Status: approved\r'
marker marker-undated deny light-runs.md 'Status: approved'
marker marker-not-md deny "$d.bak" 'Status: approved'
marker marker-subdirectory deny "old/$d" 'Status: approved'
marker marker-directory-plan deny "2026-01-02-dir.md/inner.txt" 'Status: approved'
new_repo symplan; mkdir -p "$p/docs/plans"; printf 'Status: approved\n' > "$F/cwd/elsewhere.md"
ln -s "$F/cwd/elsewhere.md" "$p/docs/plans/$d"
hook "$(input "$p/src/a.c")"; deny marker-symlinked-plan "$no_plan"
# An odd match (here a directory) beside an approved plan: the rebuilt list
# must still hold the approved one (Gate 3 re-run found this path covered only
# by deny cases).
new_repo oddbeside; approved; mkdir -p "$p/docs/plans/2026-01-02-dir.md"
hook "$(input "$p/src/a.c")"; allow marker-odd-beside-approved
# A closed plan sorting first must not end the scan.
new_repo two; plan 2026-01-01-a.md '# P' 'Status: closed' '## Goal'; plan 2026-02-01-b.md '# P' 'Status: approved'
hook "$(input "$p/src/a.c")"; allow marker-second-plan
hook "$(input "$p/src/new/a.c")"; allow approved-new-dir
script "$(input "$p/src/a.c")"; verdict verdict-approved

# An awk that fails is not "no plan".
new_repo awkfail; approved
stub "$F/badawk/awk" 'exit 2'
with=(PATH="$F/badawk:$PATH"); hook "$(input "$p/src/a.c")"; deny awk-failure 'could not read the plan files'
with=()

echo "plan-gate: $pass passed, $fail failed, $skip skipped"
# A run that passed nothing proves nothing.
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
