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
# The skill-* cases bind the writer to the reader: the plan header that the
# plan-gates SKILL.md ships in step 5 is fed to the gate as written, then with
# each marker line the skill says to set (steps 4, 6, 9, 10 and 12, and the
# opening paragraph of each phase). Two sentences that no marker carries are held
# to a fixed phrase: step 12 closes BEFORE it commits, and step 6's "a standing
# instruction to work unattended is not one". The skill-stage-* cases bind the
# reviewers that step 3 and Gate 2 always spawn to the ones review-verdict.sh
# requires at those stages (its header, under STAGES), skill-verdict-path the
# script path in step 3's command to the one review-capture-hook.json runs, and
# skill-reason-words the two substrings step 4 routes a BLOCKED pass on to
# review-verdict.sh's `reason:` messages and to step 4's first BLOCKED bullet.
# The skill-link-* cases run step 3's command line itself, with a plan name for
# `<plan>`, under `sh -c` in scratch HOMEs, where the script it may run is a stub:
# what it answers with no plan-gates link, a dangling one, one with no script, and
# a relative HOME; that it probes the directory it runs the script from; and that
# step 3's prose names its `no plan-gates link` line. That is all that is bound:
# the marker spans, those two phrases, those two lists, that command line and that
# phrase, and those two substrings, not what every instruction around them means. SKILL_MD=<file> reads
# another copy of it, REVIEW_VERDICT=<file> another copy of review-verdict.sh,
# REVIEW_CAPTURE_HOOK=<file> another copy of its fragment, and INSTALL_MD=<file>
# another copy of guide/install.md, whose "Plan gate" heading the deny messages
# name.
#
# The opt-in-* cases run that file's block under "Opt a project in", as shipped
# but for its `p=` line, the way bug-hunter-recipe.sh runs the agent's block: it
# rewrites a project's own settings file.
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
# Of SKILL.md (M68-M76, M78-M85) and guide/install.md (M77), not of the script:
#   M68 step 5's skeleton removed, doubled or not `# <title>`     skill-skeleton
#   M69 (msg) the skeleton's marker `Draft`, or trailing text     skill-skeleton-status
#   M70 the skeleton ships `Status: approved`                     skill-skeleton-as-written
#   M71 step 6 says `Status: Approved`, or adds trailing text     skill-step6-status, -approves
#   M72 the skeleton's marker below its first `## `               skill-step6-approves
#   M73 step 6 names no marker, or two                            skill-step6-status
#   M74 step 6 drops the `Approved by:` line                      skill-step6-approved-by
#   M75 step 12 names no marker, or two                           skill-step12-status
#   M76 step 12 says `Status: approved`                           skill-step12-status, -closes
#   M77 the "Plan gate" heading renamed or removed                install-heading
# For each other place that sets a marker, the marker removed or reworded fails
# its -status case, and `Status: approved` there fails that and the gate case:
#   M78 the abort clause of step 4                                skill-abort-*
#   M79 step 9's reset on a re-plan                               skill-replan-*
#   M80 step 10's offer of a re-plan or split                     skill-split-*
#   M81 Phase 2's opening: a run that stops early                 skill-stopped-*
#   M82 Phase 1's opening: a deny on a Skip or Light change       skill-light-*
#   M83 step 9 no longer names `Approved by:` (the span only)     skill-replan-approved-by
#   M84 step 6 loses the unattended-instruction clause            skill-step6-unattended
#   M85 step 12 closes after the commit                           skill-step12-order
# Of the opt-in block in guide/install.md:
#   M86 the block gone, or its `p=` line changed                  opt-in-block
#   M87 the exclude line not written                              opt-in-fresh
#   M88 the merge replaces the project's PreToolUse entries       opt-in-merge
#   M89 the temp file not from mktemp (umask mode)                opt-in-merge-mode
#   M90 the newline guard on info/exclude removed                 opt-in-exclude-append
#   M91 the merge no longer subtracts before it adds, or the
#       exclude line appended without looking                     opt-in-rerun
#   M92 a failed merge's temp file left, or (msg) reworded        opt-in-unparseable
#   M93 the empty-result guard removed                            opt-in-empty
#   M94 a dangling link written through                           opt-in-dangling
#   M95 (msg) either off-switch warning gone                      opt-in-warn-*
# Of the reviewer lists:
#   M96 step 3 drops a mandatory critic's bullet, or bolds one    skill-stage-plan
#       more, or the header's `plan` line differs
#   M97 Gate 2 drops a reviewer's bullet, or the header's         skill-stage-diff
#       `diff` line differs or is gone
#   M98 step 3's command, or the capture fragment, runs           skill-verdict-path
#       review-verdict.sh by another path, or either names none
# Of the reason words:
#   M99 no `reason:` message of review-verdict.sh says            skill-reason-words
#       `not reviewed`, or none says `lost stop`
#   M100 step 4's first BLOCKED bullet drops `not reviewed`       skill-reason-words
#       or `lost stop`
# Of step 3's command line:
#   M101 no-link answered with another status, `(exit 0)`         skill-link-absent, -dangling
#   M102 the probed path differs from the script's directory      skill-link-probe-dir, -runs,
#                                                                 -no-script
#   M103 (msg) the no-link line reworded in the command           skill-link-absent, -dangling
#   M104 (msg) step 3's prose no longer names that line           skill-link-phrase
#   M105 a relative HOME taken for an absolute one                skill-link-home-relative
#   M106 a failed or missing script read as exit 0 or 3           skill-link-no-script
#   M107 step 3's block gone, of two lines, or without `<plan>`   skill-link-command
#   M108 a dangling plan-gates link taken for a link              skill-link-dangling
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
shipped=$root/skills/plan-gates/plan-gate-hook.json
fragment=${PLAN_GATE_HOOK:-$shipped}
skill=${SKILL_MD:-$root/skills/plan-gates/SKILL.md}
install_md=${INSTALL_MD:-$root/guide/install.md}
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

# --- the plan-gates skill writes what the gate reads. Extraction is strict: the
# step is found by its title (both phases have a step 6), and the header is fed
# to the gate as shipped, so a marker the gate would not read fails here.
# step TITLE: that numbered step of SKILL.md.
step() {
  tr -d '\r' < "$skill" | awk -v title="$1" '/^[0-9]+\. / || /^## / { on = index($0, ". **" title) > 0 } on'
}
# opening HEADING: what stands between that `## ` heading and its first step.
opening() {
  tr -d '\r' < "$skill" | awk -v head="$1" '/^## / { on = index($0, head) == 1; next } /^[0-9]+\. / { on = 0 } on'
}
# spans PREFIX: the distinct `backticked` spans on stdin that start with PREFIX.
spans() {
  awk -v want="$1" '{ n = split($0, part, "`"); for (i = 2; i <= n; i += 2) if (index(part[i], want) == 1) print part[i] }' | sort -u
}
# one_line TEXT: TEXT is a single non-empty line.
one_line() { case $1 in '' | *$'\n'*) return 1 ;; esac; }
# says CASE TEXT PHRASE: TEXT holds PHRASE, however its lines are wrapped.
says() {
  if printf '%s\n' "$2" | tr '\n' ' ' | tr -s ' ' | grep -qF -- "$3"; then ok "$1"
  else ko "$1" "the step must say, in these words: $3"; fi
}
says skill-step6-unattended "$(step 'Stop for approval')" 'a standing instruction to work unattended is not one'
# Anchored to the step's title, so that the close cannot move behind the commit.
says skill-step12-order "$(step 'Commit the record')" "**Commit the record.** First set the plan's marker to \`Status: closed\`"

# The one fenced block of step 5, without the list item's indentation.
if skeleton=$(step 'Write the plan file' | awk '
    !fence && /^ *```/ { fence = 1; blocks++; match($0, /^ */); pad = substr($0, 1, RLENGTH); next }
    fence && /^ *```$/ { fence = 0; next }
    fence { if (substr($0, 1, length(pad)) == pad) $0 = substr($0, length(pad) + 1); print }
    END { exit (blocks != 1 || fence) }') && [ "${skeleton%%$'\n'*}" = '# <title>' ]; then
  ok skill-skeleton
  seeded=$(grep '^Status:' <<<"$skeleton")
  if [ "$seeded" = 'Status: draft' ]; then ok skill-skeleton-status
  else ko skill-skeleton-status "step 5's header must hold one unindented marker, Status: draft, not: $seeded"; fi
  marker skill-skeleton-as-written deny "$d" "$skeleton"
  # with_marker LINES: the header with its marker line replaced by LINES.
  with_marker() {
    local line
    while IFS= read -r line; do
      case $line in Status:*) printf '%s\n' "$1" ;; *) printf '%s\n' "$line" ;; esac
    done <<<"$skeleton"
  }
  # marker_line CASE WHERE WANT TEXT: TEXT names one marker line, exactly WANT; sets
  # $got to what it names.
  marker_line() {
    got=$(spans 'Status:' <<<"$4")
    if [ "$got" = "$3" ]; then ok "$1"; else ko "$1" "$2 must name one marker line, $3, not: $got"; fi
  }
  # shuts CASE WHERE WANT TEXT: that, and the header with the named marker in it
  # leaves the gate shut.
  shuts() {
    marker_line "skill-$1-status" "$2" "$3" "$4"
    one_line "$got" || return 0
    marker "skill-$1-closes" deny "$d" "$(with_marker "$got")"
  }
  approval=$(step 'Stop for approval')
  marker_line skill-step6-status 'step 6' 'Status: approved' "$approval"
  words=$(spans 'Approved by:' <<<"$approval")
  if one_line "$words"; then ok skill-step6-approved-by
  else ko skill-step6-approved-by "step 6 must name one Approved by: line, not: $words"; fi
  if one_line "$got"; then
    marker skill-step6-approves allow "$d" "$(with_marker "$got${words:+$'\n'$words}")"
  fi
  shuts step12 'step 12' 'Status: closed' "$(step 'Commit the record')"
  shuts abort "step 4's abort clause" 'Status: closed' "$(step 'Reconcile critiques')"
  shuts stopped "Phase 2's opening" 'Status: closed' "$(opening '## Phase 2')"
  shuts light "Phase 1's opening" 'Status: closed' "$(opening '## Phase 1')"
  shuts split 'step 10' 'Status: closed' "$(step 'Commit per plan-item')"
  replan=$(step 'Fix loop')
  shuts replan 'step 9' 'Status: draft' "$replan"
  if [ "$(spans 'Approved by:' <<<"$replan")" = 'Approved by:' ]; then ok skill-replan-approved-by
  else ko skill-replan-approved-by "step 9 must say to remove the Approved by: line on a re-plan"; fi
else
  ko skill-skeleton "step 5 of $skill must ship exactly one fenced plan header starting '# <title>'"
fi
# --- the reviewers the skill always spawns at a stage are the ones
# review-verdict.sh requires there: one it does not require goes unjudged, and one
# the skill does not spawn blocks every pass.
verdict_sh=${REVIEW_VERDICT:-$root/skills/plan-gates/review-verdict.sh}
# required STAGE: the header's list for it under STAGES, a name a line, sorted.
required() {
  tr -d '\r' < "$verdict_sh" | awk -v stage="$1" '/^# STAGES,/ { on = 1 } /^#$/ { on = 0 }
    on && $2 == stage { for (i = 3; i <= NF; i++) { sub(/,$/, "", $i); print $i } }' | sort
}
# bulleted: the names bolded on the reviewer bullets on stdin, sorted.
# shellcheck disable=SC2016 # the backticks are the markdown's
bulleted() { grep '^ *- \*\*`' | grep -o '\*\*`[^`]*`\*\*' | tr -d '*`' | sort; }
# stage_list CASE STAGE TITLE: that step's bullets name the header's list for STAGE.
stage_list() {
  local want got
  want=$(required "$2")
  got=$(step "$3" | bulleted)
  if [ -n "$want" ] && [ "$got" = "$want" ]; then ok "$1"
  else ko "$1" "the '$3' step's bullets must bold what review-verdict.sh requires at $2 (${want//$'\n'/ }), not: ${got//$'\n'/ }"; fi
}
stage_list skill-stage-plan plan 'Adversarial panel'
stage_list skill-stage-diff diff 'Gate 2'

# --- step 3 runs review-verdict.sh by the path the capture hooks run it by, so
# that the script open asks is the one that stores the records.
capture_hook=${REVIEW_CAPTURE_HOOK:-$root/skills/plan-gates/review-capture-hook.json}
# script_paths: the distinct words on stdin that end in review-verdict.sh.
script_paths() { grep -o '[^ ]*review-verdict\.sh' | sort -u; }
panel=$(step 'Adversarial panel')
# open_line: step 3's fenced line, its indent stripped.
open_line=$(awk '/^ *```/ { fence = !fence; next } fence { sub(/^ +/, ""); print }' <<<"$panel")
ran=$(script_paths <<<"$open_line")
wired=$(jq -r '.hooks[][].hooks[].command' "$capture_hook" | tr -d '\r' | script_paths)
if one_line "$wired" && [ "$ran" = "$wired" ]; then ok skill-verdict-path
else ko skill-verdict-path "step 3's command must run review-verdict.sh by the capture fragment's path (${wired//$'\n'/ }), not: ${ran//$'\n'/ }"; fi

# --- and that line itself, as shipped but for `<plan>`. Exit 3 with no plan-gates
# link is "not opted in", which step 3 runs on past; a link with no script, or a
# HOME that is not absolute, must not read as that or as an opened pass.
no_link='review-verdict: no plan-gates link: not opted in'
# verdict_home NAME: a scratch HOME with a ~/.claude/skills; sets $h.
verdict_home() { h="$F/verdict-$1"; mkdir -p "$h/.claude/skills" || exit 2; }
# verdict_stub DIR: DIR holds a review-verdict.sh that only says what it was given.
# shellcheck disable=SC2016 # "$*" is the stub's
verdict_stub() { stub "$1/review-verdict.sh" 'echo "stub: $*"'; }
# gates_link TARGET: $h's plan-gates link.
gates_link() { ln -s "$1" "$h/.claude/skills/plan-gates" || { echo "plan-gate fixtures: cannot link $h" >&2; exit 2; }; }
# open_in HOME: runs the line with that HOME.
open_in() { with=(HOME="$1"); run '' -c "${open_line//<plan>/2026-01-01-x}"; with=(); }
# not_opted NAME: the line said there is no link, with exit 3.
not_opted() {
  if [ "$rc" -eq 3 ] && [ -z "$out" ] && [ "$err" = "$no_link" ]; then ok "$1"
  else ko "$1" "want exit 3 and only '$no_link', got exit $rc: $out $err"; fi
}
if one_line "$open_line" && [[ $open_line == *'<plan>'* ]]; then
  ok skill-link-command
  verdict_home absent; open_in "$h"; not_opted skill-link-absent
  verdict_home dangling; gates_link "$F/verdict-gone"; open_in "$h"; not_opted skill-link-dangling
  # The other direction: with the link and the script, the script is what answers.
  verdict_home linked; verdict_stub "$F/verdict-clone"; gates_link "$F/verdict-clone"; open_in "$h"
  if [ "$rc" -eq 0 ] && [ "$out" = 'stub: open plan --plan 2026-01-01-x' ] && [ -z "$err" ]; then ok skill-link-runs
  else ko skill-link-runs "want the linked script run with open plan --plan 2026-01-01-x, got exit $rc: $out $err"; fi
  verdict_home noscript; mkdir -p "$F/verdict-emptyclone" || exit 2; gates_link "$F/verdict-emptyclone"; open_in "$h"
  if [ "$rc" -ne 0 ] && [ "$rc" -ne 3 ] && [[ $err != *"$no_link"* ]]; then ok skill-link-no-script
  else ko skill-link-no-script "a link with no script must exit neither 0 nor 3, got exit $rc: $out $err"; fi
  # The script a relative HOME would reach under the hook's cwd answers 0.
  verdict_stub "$F/cwd/vrel/.claude/skills/plan-gates"; open_in vrel
  if [ "$rc" -ne 0 ] && [ "$rc" -ne 3 ] && [ -z "$out" ] && [ "$err" = 'HOME is not absolute' ]; then ok skill-link-home-relative
  else ko skill-link-home-relative "want a failure other than 3 and only 'HOME is not absolute', got exit $rc: $out $err"; fi
  probe=$(grep -o '\[ -e [^ ]* \]' <<<"$open_line" | awk '{ print $3 }')
  if [ -n "$probe" ] && [ "${probe%/.}" = "${ran%/*}" ]; then ok skill-link-probe-dir
  else ko skill-link-probe-dir "step 3's command must probe the directory of the script it runs (${ran%/*}), not: $probe"; fi
  says skill-link-phrase "$(awk '/^ *```/ { fence = !fence; next } !fence' <<<"$panel")" 'no plan-gates link'
else
  ko skill-link-command "step 3 of $skill must ship one fenced command line naming <plan>, not: $open_line"
fi

# --- step 4 offers the waive-or-abort stop for a `reason:` line that says `not
# reviewed` or `lost stop`, so the script's messages must still say both.
# reasons: the lines of review-verdict.sh that quote a `reason:` message.
reasons() { tr -d '\r' < "$verdict_sh" | grep -v '^ *#' | grep -E '(against|carry|no_pass) "'; }
# The first bullet under step 4's "On `BLOCKED`" is the one that routes on them.
# shellcheck disable=SC2016 # the backticks are the markdown's
route=$(step 'Reconcile critiques' | awk '/On `BLOCKED`, the first that applies:/ { on = 1; next } on && /^ *- / { n++ } n == 1' | tr '\n' ' ' | tr -s ' ')
unsaid=; unrouted=
for words in 'not reviewed' 'lost stop'; do
  reasons | grep -qF -- "$words" || unsaid="$unsaid '$words'"
  [[ $route == *"$words"* ]] || unrouted="$unrouted '$words'"
done
if [ -n "$unsaid" ]; then ko skill-reason-words "no reason: message of $verdict_sh says$unsaid, which step 4 routes a BLOCKED pass on"
elif [ -n "$unrouted" ]; then ko skill-reason-words "step 4's first BLOCKED bullet does not say$unrouted, on which it must stop for waive-or-abort"
else ok skill-reason-words; fi

# The deny messages send the user to this heading.
if tr -d '\r' < "$install_md" | grep -qx '## Plan gate'; then ok install-heading
else ko install-heading "$install_md has no '## Plan gate' heading, which the deny messages name"; fi

# --- the opt-in block of guide/install.md, as shipped: its first bash block
# under "Opt a project in". It reads the fragment by a path relative to the clone.
optin=$(tr -d '\r' < "$install_md" | awk '
    /^### / { on = ($0 == "### Opt a project in") }
    on && !seen && /^```bash$/ { fence = 1; next }
    fence && /^```$/ { fence = 0; seen = 1 }
    fence')
# opt_repo NAME [SETTINGS]: a fresh repo, $settings its settings file, which is
# written, with its directory, only when SETTINGS is given: the block has to make
# the directory itself.
opt_repo() {
  new_repo "$1"; settings="$p/.claude/settings.local.json"
  if [ "$#" -gt 1 ]; then mkdir -p "$p/.claude" && printf '%s' "$2" > "$settings"; fi
}
# run_optin: the block with $p as its project; sets $out to all it printed.
run_optin() {
  out=$(cd "$root" && HOME="$home" bash -c "${optin/p=\/path\/to\/project/p=\"\$1\"}" optin "$p" 2>&1)
}
# matches FILTER: FILTER is true of $settings; $h is the fragment as shipped.
matches() { jq -e --slurpfile h "$shipped" "$1" "$settings" > /dev/null 2>&1; }
excluded() { grep -cxF '.claude/settings.local.json' "$p/.git/info/exclude"; }
# refused CASE BEFORE: the block said it did not opt in, and left the file as it
# was, with nothing beside it and no exclude line.
refused() {
  if [[ $out == *"NOT opted in: $settings was not changed"* ]] && [ "$(cat "$settings" 2>/dev/null)" = "$2" ] &&
     [ "$(ls -A "$p/.claude")" = settings.local.json ] && [ "$(excluded)" = 0 ]; then ok "$1"
  else ko "$1" "want the file untouched, alone and not excluded, and NOT opted in: $out; $(ls -A "$p/.claude")"; fi
}
if [ "$(grep -cx 'p=/path/to/project' <<<"$optin")" != 1 ]; then
  ko opt-in-block "$install_md must ship, under '### Opt a project in', a bash block with one p=/path/to/project line"
else
  ok opt-in-block
  opt_repo optin-fresh; run_optin
  # shellcheck disable=SC2016  # $h is jq's, not the shell's.
  if matches '. == $h[0]' && [ "$(excluded)" = 1 ]; then ok opt-in-fresh
  else ko opt-in-fresh "want the fragment as the settings file and its line in info/exclude: $out"; fi

  opt_repo optin-merge '{"model":"m","hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[]}]}}'
  # No trailing newline: a bare append would join the two rules.
  printf 'userrule' > "$p/.git/info/exclude"
  run_optin
  # shellcheck disable=SC2016  # $h is jq's, not the shell's.
  if matches '.model == "m" and .hooks.PreToolUse == [{"matcher":"Bash","hooks":[]}] + $h[0].hooks.PreToolUse'; then ok opt-in-merge
  else ko opt-in-merge "want the project's own key and entry kept and the gate's entry added: $out"; fi
  mode=$(ls -l "$settings"); mode=${mode:0:10}
  if [ "$mode" = -rw------- ]; then ok opt-in-merge-mode
  else ko opt-in-merge-mode "a merged file must be readable by its owner only, not $mode"; fi
  if grep -qx userrule "$p/.git/info/exclude" && [ "$(excluded)" = 1 ]; then ok opt-in-exclude-append
  else ko opt-in-exclude-append "want the user's last rule and the new line apart: $(tail -n 2 "$p/.git/info/exclude")"; fi
  cp "$settings" "$F/optin-first.json"
  run_optin
  if cmp -s "$settings" "$F/optin-first.json" && [ "$(excluded)" = 1 ]; then ok opt-in-rerun
  else ko opt-in-rerun "a second run must add nothing: $out"; fi

  opt_repo optin-bad '{nope'; run_optin; refused opt-in-unparseable '{nope'
  opt_repo optin-empty ''; run_optin; refused opt-in-empty ''

  opt_repo optin-link
  mkdir -p "$p/.claude"
  ln -s "$F/optin-link-target" "$settings" || { echo "plan-gate fixtures: cannot link $settings" >&2; exit 2; }
  run_optin
  if [ -L "$settings" ] && [ ! -e "$F/optin-link-target" ] && [[ $out == *"NOT opted in: "* ]]; then ok opt-in-dangling
  else ko opt-in-dangling "want the dangling link left, its target not created, and NOT opted in: $out"; fi

  opt_repo optin-disabled '{"disableAllHooks":true}'; run_optin
  if [[ $out == *'WARNING: disableAllHooks is true'* ]]; then ok opt-in-warn-disabled
  else ko opt-in-warn-disabled "no warning that disableAllHooks stops the gate: $out"; fi
  opt_repo optin-off '{"env":{"CLAUDE_PLAN_GATE":"off"}}'; run_optin
  if [[ $out == *'WARNING: env.CLAUDE_PLAN_GATE is off'* ]]; then ok opt-in-warn-override
  else ko opt-in-warn-override "no warning that the settings override the gate: $out"; fi
fi

# An awk that fails is not "no plan".
new_repo awkfail; approved
stub "$F/badawk/awk" 'exit 2'
with=(PATH="$F/badawk:$PATH"); hook "$(input "$p/src/a.c")"; deny awk-failure 'could not read the plan files'
with=()

echo "plan-gate: $pass passed, $fail failed, $skip skipped"
# A run that passed nothing proves nothing.
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
