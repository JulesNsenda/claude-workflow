#!/usr/bin/env bash
#
# review-verdict.sh — fixture tests for the computed review verdict
# (skills/plan-gates/review-verdict.sh) and the hook fragment that wires its
# capture (review-capture-hook.json, beside it). A capture that stores too little
# reads as a blocked pass; one that stores what it should not, blocks a session,
# or an `open` that calls an opted-in session "not opted in", is the failure that
# goes unseen. So both directions are cases here.
#
# One file, as the plan gate's suite is, and not a <suite>.d for steps.sh: that
# runner carries steps moved out of ci.yml byte for byte, with no shared helper
# between them (its header says why), while these cases are new and share the
# helpers below.
#
# The cases that need root to give a directory another owner are skipped without
# it (so CI skips those).
#
# The command line is extracted from the fragment, so what is tested is what
# ships. It runs under `sh -c`, with a scratch HOME whose
# ~/.claude/skills/plan-gates/review-verdict.sh is a copy of the script.
# REVIEW_VERDICT=<file> tests another copy of the script and
# REVIEW_CAPTURE_HOOK=<file> another fragment — that is how a mutant is checked.
#
# The SessionStart, SubagentStart and SubagentStop inputs are ones recorded from
# Claude Code 2.1.356 with the ids and paths replaced; the others are made from
# them with jq.
#
# Each case asserts the exit status AND a message, silence or a file. Mutants,
# each deleting or weakening one guard of the script unless said otherwise, with
# a case that fails:
#   both capture and open
#   M1  the PATH rebuild removed                                  path-relative
#   M2  the PATH fallback removed                                 path-all-relative
#   M3  umask 077 removed                                         capture-modes
#   M4  no absolute-path check of jq                              capture-jq-relative
#   M5  the id check takes `/` and `.`                            capture-bad-agent-id*,
#                                                                 capture-env-id-bad, -dot
#   M6  the id length not limited                                 capture-long-agent-id,
#                                                                 capture-env-id-long
#   M7  HOME not required to be absolute                          capture-home-relative
#   M9  XDG_STATE_HOME used                                       capture-xdg-ignored
#   M10 the highest pass taken in glob order                      pass-order-*
#   M11 a p<x> that is no number taken                            pass-stray-name
#   M12 a p<k> that is no directory taken                         open-stray-file
#   M13 a leading zero taken                                      pass-leading-zero, open-pass-p08
#   M14 a long number taken, or the cap one short                 open-pass-long, -nine-digits
#   M15 pass 0, that is none, written to                          pass-zero-*
#   M16 a directory's type or mode not asked for: a link taken    dir-link-*
#   M17 ... group-writable taken                                  dir-group-*
#   M18 ... other-writable taken                                  dir-other-*
#   M19 ... another owner's taken (root only)                     dir-owner-*
#   M20 capture not checking claude-workflow/, reviews/ or the
#       session's                                                 capture-dir-*
#   M21 open not checking one of them                             open-dir-*
#   the marker
#   M110 none written                                             capture-marker
#   M111 written only once jq is found                            capture-marker-no-jq
#   M112 keyed on the input's session_id                          capture-env-id
#   M113 the environment's session id not checked                 capture-env-id-*
#   M114 written over what is there, or through a link to nothing capture-marker-kept,
#                                                                 capture-wired-dangling, -link
#   M115 a level made before the one above it is checked          capture-unsafe-makes-nothing
#   capture
#   M22 its output not discarded                                  capture-mktemp-fails
#   M23 no `exit 0` at the end                                    capture-mktemp-fails
#   M24 jq run with the real HOME, for the ids or the record      capture-jq-home-*
#   M25 jq's CR not stripped, from the ids or the probe           capture-jq-crlf
#   M26 a failed jq keeps its partial output, ids or record       capture-trailing-garbage,
#                                                                 capture-record-fails
#   M27 no control-character check, ids or type                   capture-control-character*
#   M28 the reviewer type not checked at the start                capture-non-reviewer
#   M29 ... nor at the stop                                       capture-stop-other-type
#   M30 registered with no open pass, or one with a verdict       capture-no-open-pass,
#                                                                 -after-verdict
#   M31 registered in a p<k> without pass.json                    pass-no-json
#   M32 a stop stored in the open pass, registered or not         capture-stop-unregistered,
#                                                                 capture-straggler
#   M33 a stop stored in the first pass that registered it        capture-reregistered
#   M34 any event treated as a stop                               capture-other-event
#   M35 `read` without -r                                         capture-backslash-agent-id
#   M36 the whole hook input stored                               capture-reviewer
#   M37 a missing value stored as absent or as a non-string       capture-null-*
#   M38 one number per agent, not per pass                        capture-second-stop
#   M39 a claim that fails not told from one that cannot be made  capture-cannot-claim
#   M40 claimed after the record is made                          capture-record-fails
#   M42 a failed write leaves its temp file                       capture-mv-fails
#   M43 written in place, not through mv                          capture-mv-fails
#   the fragment's command line
#   M44 its output not discarded                                  hook-script-failing
#   M45 no `exit 0`                                               hook-script-failing, -missing
#   M46 no absolute-HOME check                                    hook-home-relative
#   M47 $HOME not quoted                                          hook-home-with-space
#   M48 its PATH rebuild removed                                  hook-path-relative-sh
#   M49 its PATH fallback removed                                 hook-path-all-relative
#   M50 its structure changed: an event dropped, timeout,
#       onFailure, a matcher, a second handler, another command   fragment-structure
#   open
#   M51 any stage name taken                                      open-unknown-stage
#   M52 plan or diff requiring other reviewers                    open-plan, open-diff
#   M53 recheck without --require accepted                        open-recheck-no-require, -empty
#   M54 an unknown --require or --waived name accepted            open-recheck-unknown, -waived-unknown
#   M55 --require accepted on plan and diff                       open-require-on-plan, -diff
#   M56 names not deduplicated                                    open-recheck, open-waived
#   M57 --waived not stored, or an empty one accepted             open-waived, open-waived-empty
#   M58 --effort takes any value, or lowers the floor             open-effort-*
#   M59 --plan not checked, or not for length                     open-plan-slug-*
#   M60 `.` not allowed in a slug                                 open-plan-slug-dot
#   M61 an unknown argument or a missing value accepted           open-unknown-argument, open-no-value
#   M62 the arguments checked before the opt-in                   open-not-opted-in-bad-args
#   M63 no session id refused, not "not opted in"                 open-not-opted-in-no-session
#   M64 the session id not checked                                open-session-bad, -long
#   M65 no HOME check                                             open-home-relative, -unset
#   M78 jq not probed, or by exit status alone                    open-jq-broken, open-jq-silent
#   M79 jq run with the real HOME: the probe, or pass.json        open-jq-home-*
#   M116 the session's directory taken for the marker             open-no-marker
#   M117 another session's marker taken                           open-other-session
#   M118 a link taken as the marker                               open-wired-link
#   M119 anything else that is no file taken                      open-wired-dir
#   M120 a link to nothing read as no marker                      open-wired-dangling
#   M121 no "wired marker lost"                                   open-marker-lost
#   M122 ... a p<k> without pass.json counted for it              open-empty-pass-no-marker
#   M123 the directories checked only where the marker is         open-unsafe-unmarked
#   M124 a level that is a link to nothing not checked            open-dir-dangling
#   M125 jq not asked for where the marker is                     open-jq-missing
#   M126 ... asked for before the marker is                       open-jq-missing-not-opted-in
#   M84 the open pass not abandoned                               open-abandons
#   M85 the abandoned verdict's lines changed                     open-abandons
#   M86 a closed pass's verdict overwritten                       open-after-verdict
#   M87 the highest p<k> abandoned, though it has no pass.json    open-empty-pass
#   M88 k counted over passes with a pass.json only               open-empty-pass
#   M89 a new pass after the abandon failed                       open-abandon-fails
#   M90 (msg) a failed store not refused                          open-store-fails, open-meta-fails
#   M91 a p<k> left behind by a failed store                      open-store-fails
#   M93 an unknown command succeeds                               usage
#   M107 no refusal past 9 digits                                 open-pass-full
#   M108 ... or one pass early                                    open-pass-last
# No mutant above fails for: LC_ALL=C in the script (the locales that widen
# [A-Za-z] are not on a CI runner). On CI,
# which does not run as root, M19 has no case.
#
# Usage, from anywhere:  bash scripts/tests/review-verdict.sh

# The jq filters and the report text hold `$` names that must arrive as written,
# in the whole file.
# shellcheck disable=SC2016

set -u
# The cases make records directories of their own, which the script refuses if
# the caller's umask leaves them group-writable; and capture-modes must see the
# script's umask, not the caller's.
umask 022

root=$(cd "$(dirname "$0")/../.." && pwd) || { echo "review-verdict fixtures: cannot find the repo root" >&2; exit 2; }
command -v jq >/dev/null || { echo "review-verdict fixtures: needs jq, which the script reads its input with" >&2; exit 2; }
F=$(mktemp -d) || { echo "review-verdict fixtures: mktemp failed" >&2; exit 2; }
trap 'rm -rf "$F"' EXIT
F=$(cd -P "$F" && pwd -P) || exit 2
# Neither the fixtures nor the script may see the session this suite is run from.
unset CDPATH CLAUDE_WORKFLOW_JQ CLAUDE_CODE_SESSION_ID XDG_STATE_HOME

src=${REVIEW_VERDICT:-$root/skills/plan-gates/review-verdict.sh}
fragment=${REVIEW_CAPTURE_HOOK:-$root/skills/plan-gates/review-capture-hook.json}
# tr: a Windows jq ends its lines with CRLF.
command_line=$(jq -r '.hooks.SubagentStop[0].hooks[0].command // empty' "$fragment" | tr -d '\r')
[ -n "$command_line" ] || { echo "review-verdict fixtures: no hook command in $fragment — extraction is broken" >&2; exit 2; }

home="$F/home"; installed="$home/.claude/skills/plan-gates/review-verdict.sh"
mkdir -p "$home/.claude/skills/plan-gates" "$F/cwd"
cp "$src" "$installed" || exit 2
state="$home/.local/state/claude-workflow/reviews"
SH=$(command -v sh)
SID=00000000-0000-4000-8000-000000000001

pass=0; fail=0; skip=0
ok() { echo "ok   $1"; pass=$((pass + 1)); }
ko() { echo "FAIL $1: $2"; fail=$((fail + 1)); }
skipped() { echo "skip $1: $2"; skip=$((skip + 1)); }
# stub FILE BODY: an executable sh script standing in for a tool.
stub() {
  if ! { mkdir -p "${1%/*}" && printf '#!/bin/sh\n%s\n' "$2" > "$1" && chmod +x "$1"; }; then
    echo "review-verdict fixtures: cannot build $1" >&2; exit 2
  fi
}
# run DIR STDIN ARG...: runs sh with ARGs in DIR under env, with the scratch HOME,
# the session id $sid and what the array `with` adds: NAME=VALUE settings, or
# `env -u NAME` to drop one. Sets rc, out, err.
with=()
sid=$SID
run() {
  local dir=$1 stdin=$2; shift 2
  rc=0
  out=$(cd "$dir" && printf '%s' "$stdin" | env HOME="$home" CLAUDE_CODE_SESSION_ID="$sid" \
    "${with[@]+"${with[@]}"}" "$SH" "$@" 2>"$F/err") || rc=$?
  err=$(cat "$F/err")
}
# open_ ARG...: `open`.
open_() { run "$F/cwd" '' "$installed" open "$@"; }
capture() { run "$F/cwd" "$1" "$installed" capture; }
hook() { run "$F/cwd" "$1" -c "$command_line"; }

A=a0000000000000001
# The inputs, as Claude Code 2.1.356 sent them, ids and paths replaced.
recorded=$(cat <<'EOF'
{
  "session_id": "00000000-0000-4000-8000-000000000001",
  "transcript_path": "/home/u/.claude/projects/p/s.jsonl",
  "cwd": "/home/u/proj",
  "prompt_id": "00000000-0000-4000-8000-0000000000ff",
  "permission_mode": "acceptEdits",
  "agent_id": "a0000000000000001",
  "agent_type": "security-critic",
  "effort": {
    "level": "high"
  },
  "model": "claude-sonnet-5-6",
  "context_window": {
    "context_window_size": 1000000
  },
  "hook_event_name": "SubagentStop",
  "stop_hook_active": false,
  "agent_transcript_path": "/home/u/.claude/projects/p/s/subagents/a.jsonl",
  "last_assistant_message": "model: sonnet\nn/a — test stand-in, read nothing\nend — 0 findings",
  "background_tasks": [],
  "session_crons": []
}
EOF
)
starting=$(cat <<'EOF'
{
  "session_id": "00000000-0000-4000-8000-000000000001",
  "transcript_path": "/home/u/.claude/projects/p/s.jsonl",
  "cwd": "/home/u/proj",
  "hook_event_name": "SessionStart",
  "source": "fork",
  "seconds_since_last_response": 5375,
  "context_tokens": 25019,
  "prompt_cache_likely_expired": true,
  "estimated_cache_write_usd": 0.2002
}
EOF
)
begun=$(cat <<'EOF'
{
  "session_id": "00000000-0000-4000-8000-000000000001",
  "cwd": "/home/u/proj",
  "prompt_id": "00000000-0000-4000-8000-0000000000ff",
  "agent_id": "a0000000000000001",
  "agent_type": "security-critic",
  "hook_event_name": "SubagentStart"
}
EOF
)
# variant FILTER [ARG...]: the stop input changed by a jq filter; started the
# same of the start input.
variant() { local f=$1; shift; printf '%s' "$recorded" | jq -c "$@" "$f"; }
started() { local f=$1; shift; printf '%s' "$begun" | jq -c "$@" "$f"; }
# agent AID TYPE: that reviewer's start and stop inputs.
start_of() { started '.agent_id = $i | .agent_type = $t' --arg i "$1" --arg t "$2"; }
stop_of() { variant '.agent_id = $i | .agent_type = $t' --arg i "$1" --arg t "$2"; }

# mark [SID]: the session's marker, as its start leaves it. Made here and not by
# capture, so that a capture mutant does not take open's cases with it.
mark() { mkdir -p "$state/${1:-$SID}" && : > "$state/${1:-$SID}/wired"; }
# reset: no records, and the session marked.
reset() { rm -rf "$home/.local"; mark; }
# passes [NAME...]: the same, with these entries of the session, each a pass with
# a pass.json.
passes() {
  reset
  local k
  for k in "$@"; do mkdir -p "$state/$SID/$k" && echo '{}' > "$state/$SID/$k/pass.json"; done
}
# decoy BASE: an open pass with A registered, under BASE/claude-workflow.
decoy() {
  local d="$1/claude-workflow/reviews/$SID/p1"
  mkdir -p "$d" && echo '{}' > "$d/pass.json" && echo security-critic > "$d/.start-$A"
}
# fresh: no records but one open plan pass, p1, with A registered. A mutant that
# cannot make it fails the cases that follow.
fresh() {
  local w=("${with[@]+"${with[@]}"}") s=$sid
  with=(); sid=$SID; reset; open_ plan --plan demo; capture "$begun"
  with=("${w[@]+"${w[@]}"}"); sid=$s
}
# records: every stored record, oldest path first; starts: every registration.
records() { find "$state" -type f -name '*.*.json' 2>/dev/null | LC_ALL=C sort; }
starts() { find "$state" -type f -name '.start-*' 2>/dev/null | sed "s|^$state/$SID/||" | LC_ALL=C sort; }
count() { records | grep -c . || true; }
# dump: what the records hold, for a failure's message.
dump() { records | while IFS= read -r f; do cat "$f"; done; }
# snapshot: every path under the scratch directory, to catch a write anywhere.
snapshot() { (cd "$F" && find . ! -path ./err | LC_ALL=C sort); }
quiet() { [ "$rc" -eq 0 ] && [ -z "$out" ] && [ -z "$err" ]; }
# untouched NAME INPUT: capture exits 0, silently, and writes nothing anywhere.
untouched() {
  local before; before=$(snapshot)
  capture "$2"
  if quiet && [ "$(snapshot)" = "$before" ]; then ok "$1"
  else ko "$1" "want exit 0, silence and no write, got exit $rc: $out $err; records: $(records); starts: $(starts)"; fi
}
# stored NAME RECORD...: the last call was silent and the records of the session
# are exactly these, as p<k>/name.
stored() {
  local n=$1; shift
  local want got
  want=$(printf '%s\n' "$@" | LC_ALL=C sort)
  got=$(records | sed "s|^$state/$SID/||")
  if quiet && [ "$got" = "$want" ]; then ok "$n"
  else ko "$n" "want exit 0, silence and records [$want], got exit $rc: $out $err; records: $got"; fi
}
# registered NAME START...: the same for the registrations.
registered() {
  local n=$1; shift
  local want
  want=$(printf '%s\n' "$@" | LC_ALL=C sort)
  if quiet && [ "$(starts)" = "$want" ]; then ok "$n"
  else ko "$n" "want exit 0, silence and registrations [$want], got exit $rc: $out $err; $(starts)"; fi
}

# --- the fragment
# The whole structure: a changed type, an added matcher or onFailure, or a second
# handler each changes what the harness does with the line.
if ! differs=$(jq -r '
  def want($what; $got; $need): if $got == $need then empty else "\($what) is \($got | tojson), want \($need | tojson)" end;
  [ want("the top-level keys"; keys; ["hooks"]),
    want("the keys under hooks"; .hooks | keys; ["SessionStart", "SubagentStart", "SubagentStop"]),
    (.hooks | to_entries[] |
      want("the number of \(.key) entries"; .value | length; 1),
      want("the keys of the \(.key) entry"; .value[0] | keys; ["hooks"]),
      want("the number of \(.key) handlers"; .value[0].hooks | length; 1),
      want("the \(.key) handler without its command"; .value[0].hooks[0] | del(.command);
           {"type": "command", "timeout": 10})),
    want("the SessionStart command"; .hooks.SessionStart[0].hooks[0].command; .hooks.SubagentStop[0].hooks[0].command),
    want("the SubagentStart command"; .hooks.SubagentStart[0].hooks[0].command; .hooks.SubagentStop[0].hooks[0].command)
  ] | join("; ")' "$fragment" 2>&1); then ko fragment-structure "jq cannot read it: $differs"
elif [ -n "$(printf '%s' "$differs" | tr -d '\r')" ]; then ko fragment-structure "$differs"
else ok fragment-structure; fi

# --- the command line
# A whole session, from no records: its start opts it in.
rm -rf "$home/.local"; hook "$starting"; open_ plan --plan demo; hook "$begun"; hook "$recorded"; stored hook-stores "p1/$A.1.json"
rm -rf "$home/.local"
mkdir -p "$F/nohome"
with=(HOME="$F/nohome"); before=$(snapshot); hook "$recorded"
if quiet && [ "$(snapshot)" = "$before" ]; then ok hook-script-missing
else ko hook-script-missing "want exit 0 and silence, got exit $rc: $out $err"; fi
# A script that fails loudly with 2 is what keeps a subagent running.
stub "$F/badhome/.claude/skills/plan-gates/review-verdict.sh" 'echo out; echo err >&2; exit 2'
with=(HOME="$F/badhome"); hook "$recorded"
if quiet; then ok hook-script-failing
else ko hook-script-failing "want exit 0 and silence, got exit $rc: $out $err"; fi
# A relative HOME would look the script up under the hook's cwd.
stub "$F/cwd/rel/.claude/skills/plan-gates/review-verdict.sh" ": > '$F/planted-home'"
with=(HOME=rel); hook "$recorded"
if quiet && [ ! -e "$F/planted-home" ]; then ok hook-home-relative
else ko hook-home-relative "a script under the cwd ran, or it was not silent: exit $rc: $out $err"; fi
rm -rf "$F/cwd/rel"
with=(env -u HOME); hook "$recorded"
if quiet; then ok hook-home-unset
else ko hook-home-unset "want exit 0 and silence, got exit $rc: $out $err"; fi
space="$F/home with space"
mkdir -p "$space/.claude/skills/plan-gates"; cp "$src" "$space/.claude/skills/plan-gates/review-verdict.sh" || exit 2
decoy "$space/.local/state"
with=(HOME="$space"); hook "$recorded"
if quiet && [ -f "$space/.local/state/claude-workflow/reviews/$SID/p1/$A.1.json" ]; then ok hook-home-with-space
else ko hook-home-with-space "want a record, got exit $rc: $out $err"; fi
with=()
# This sh in the hook's cwd must not be the one that runs the script.
stub "$F/cwd/sh" ": > '$F/planted-sh'"
fresh; with=(PATH=".:$PATH"); hook "$recorded"
if [ ! -e "$F/planted-sh" ]; then stored hook-path-relative-sh "p1/$A.1.json"
else ko hook-path-relative-sh "the sh under the cwd ran"; fi
rm -f "$F/planted-sh"
with=(); fresh; with=(PATH=. CLAUDE_WORKFLOW_JQ="$(command -v jq)"); hook "$recorded"
if [ ! -e "$F/planted-sh" ]; then stored hook-path-all-relative "p1/$A.1.json"
else ko hook-path-all-relative "the sh under the cwd ran"; fi
with=(); rm -f "$F/cwd/sh" "$F/planted-sh"

# --- capture: what is stored
fresh; registered capture-start "p1/.start-$A"
report='a\b "q" $(x) `y` *z* 100%
- finding

end — 1 finding'
capture "$(variant '.last_assistant_message = $r' --arg r "$report")"
if quiet && [ "$(records)" = "$state/$SID/p1/$A.1.json" ] \
  && [ "$(jq -r 'keys | join(",")' "$(records)")" = effort,model,report,type ] \
  && [ "$(jq -r '"\(.type) \(.model) \(.effort)"' "$(records)")" = 'security-critic claude-sonnet-5-6 high' ] \
  && [ "$(jq -r .report "$(records)")" = "$report" ]; then ok capture-reviewer
else ko capture-reviewer "want one record of four keys with the report as sent, got exit $rc: $out $err; $(dump)"; fi
# Modes: the reports of a session are its user's alone.
rm -rf "$home/.local"; capture "$starting"; open_ plan --plan demo; capture "$begun"; capture "$recorded"
modes=
for f in "${state%/*}" "$state" "$state/$SID" "$state/$SID/wired" "$state/$SID/p1" "$state/$SID/p1/pass.json" \
  "$state/$SID/p1/.start-$A" "$state/$SID/p1/$A.1.json"; do
  # shellcheck disable=SC2012 # one known path, and stat is not portable
  modes="$modes $(ls -ld "$f" 2>/dev/null | cut -c1-10)"
done
if [ "$modes" = ' drwx------ drwx------ drwx------ -rw------- drwx------ -rw------- -rw------- -rw-------' ]; then ok capture-modes
else ko capture-modes "got$modes"; fi

# The other reviewers, and a second stop of one agent: numbers run over the pass.
capture "$recorded"
capture "$(start_of b2 architecture-critic)"; capture "$(stop_of b2 architecture-critic)"
capture "$(start_of c3 bug-hunter)"; capture "$(stop_of c3 bug-hunter)"
stored capture-second-stop "p1/$A.1.json" "p1/$A.2.json" p1/b2.3.json p1/c3.4.json

fresh
for t in general-purpose implementer Explore test-runner claude-workflow:security-critic security-critics ''; do
  untouched "capture-non-reviewer '$t'" "$(start_of b9 "$t")"
done
untouched capture-stop-unregistered "$(stop_of b2 architecture-critic)"
untouched capture-other-event "$(variant '.hook_event_name = "PreToolUse"')"
untouched capture-no-event "$(variant 'del(.hook_event_name)')"
# Registered as a reviewer, stopping as something else: a lost stop, not a record.
capture "$(variant '.agent_type = "general-purpose"')"
if quiet && [ "$(count)" -eq 0 ] && [ -d "$state/$SID/p1/.seq-1" ]; then ok capture-stop-other-type
else ko capture-stop-other-type "want a claim and no record, got exit $rc: $out $err; $(dump)"; fi

# A missing value, or one that is no string, is null: never dropped, never guessed.
for c in 'del(.model)' '.model = 7' '.model = {"id":"x"}'; do
  fresh; capture "$(variant "$c")"
  if quiet && [ "$(jq -c '[has("model"), .model]' "$(records)" 2>/dev/null)" = '[true,null]' ]; then ok "capture-null-model $c"
  else ko "capture-null-model $c" "got exit $rc: $(dump)"; fi
done
for c in 'del(.effort)' '.effort = "high"' '.effort.level = 3' '.effort = {}'; do
  fresh; capture "$(variant "$c")"
  if quiet && [ "$(jq -c '[has("effort"), .effort]' "$(records)" 2>/dev/null)" = '[true,null]' ]; then ok "capture-null-effort $c"
  else ko "capture-null-effort $c" "got exit $rc: $(dump)"; fi
done
for c in 'del(.last_assistant_message)' '.last_assistant_message = ["a"]'; do
  fresh; capture "$(variant "$c")"
  if quiet && [ "$(jq -c '[has("report"), .report]' "$(records)" 2>/dev/null)" = '[true,null]' ]; then ok "capture-null-report $c"
  else ko "capture-null-report $c" "got exit $rc: $(dump)"; fi
done

# --- capture: the marker
# marked NAME: the last call was silent and left the empty marker, and no other
# file.
marked() {
  local m="$state/$sid/wired"
  if quiet && [ -f "$m" ] && [ ! -L "$m" ] && [ ! -s "$m" ] && [ "$(find "$home/.local" -type f)" = "$m" ]; then ok "$1"
  else ko "$1" "want exit 0, silence and the marker alone, got exit $rc: $out $err; $(find "$home/.local" 2>/dev/null)"; fi
}
# From no state root at all, as the first session start of a user finds it.
rm -rf "$home/.local"; capture "$starting"; marked capture-marker
rm -rf "$home/.local"; with=(CLAUDE_WORKFLOW_JQ=/nonexistent); capture "$starting"; marked capture-marker-no-jq
with=()
# A second start of the session (a resume) leaves what is there.
reset; echo kept > "$state/$SID/wired"; capture "$starting"
if quiet && [ "$(cat "$state/$SID/wired")" = kept ]; then ok capture-marker-kept
else ko capture-marker-kept "want the marker as it was, got exit $rc: $out $err"; fi
echo kept > "$F/victim"
reset; ln -sf "$F/victim" "$state/$SID/wired"; capture "$starting"
if quiet && [ "$(cat "$F/victim")" = kept ]; then ok capture-wired-link
else ko capture-wired-link "the file the link leads to was written"; fi
reset; ln -sf "$F/nothing" "$state/$SID/wired"; capture "$starting"
if quiet && [ ! -e "$F/nothing" ]; then ok capture-wired-dangling
else ko capture-wired-dangling "the file the link leads to was made"; fi
rm -rf "$F/victim" "$F/nothing"
# Nothing is made through claude-workflow/ when it is a link to elsewhere.
rm -rf "$home/.local"; mkdir -p "$home/.local/state" "$F/target"; ln -s "$F/target" "${state%/*}"
untouched capture-unsafe-makes-nothing "$starting"
rm -rf "$F/target"
# The session id is the environment's: without a good one, nothing at all.
long=$(printf 'a%.0s' {1..65}); ok64=${long%a}
# Each from no records: what an earlier one wrongly made must not hide the next.
# no_id NAME: with $sid and `with` as they are, a session start writes nothing.
no_id() { rm -rf "$home/.local"; untouched "$1" "$starting"; }
with=(env -u CLAUDE_CODE_SESSION_ID); no_id capture-env-id-absent
with=(); sid=; no_id capture-env-id-empty
sid=../x; no_id capture-env-id-bad
sid=a.b; no_id capture-env-id-dot
sid=$long; no_id capture-env-id-long
rm -rf "$home/.local"; sid=$ok64; capture "$starting"; marked capture-env-id-64
sid=$SID
# The input's session_id is not read.
fresh; capture "$(variant '.session_id = "other"')"
if [ ! -e "$state/other" ]; then stored capture-env-id "p1/$A.1.json"
else ko capture-env-id "a directory was made for the input's session_id"; fi
fresh; capture "$(variant 'del(.session_id)')"; stored capture-no-input-session-id "p1/$A.1.json"

# --- capture: nothing is stored
reset
untouched capture-no-open-pass "$begun"
passes p1; printf 'verdict: PASS\n' > "$state/$SID/p1/verdict"
untouched capture-after-verdict "$begun"
fresh
untouched capture-not-json '{not json'
untouched capture-empty-stdin ''
untouched capture-not-object '[]'
untouched capture-trailing-garbage "$recorded {not json"
untouched capture-no-agent-id "$(variant 'del(.agent_id)')"
untouched capture-agent-id-not-string "$(started '.agent_id = 7')"
# Each of these leads to the open pass, or out of it, if the id is not checked.
untouched capture-bad-agent-id "$(started '.agent_id = "../../evil"')"
untouched capture-bad-agent-id-dot "$(started '.agent_id = "a.b"')"
untouched capture-empty-agent-id "$(started '.agent_id = ""')"
# `read` without -r would eat the backslash and leave a good id.
untouched capture-backslash-agent-id "$(started '.agent_id = "a\\b"')"
untouched capture-long-agent-id "$(started '.agent_id = $i' --arg i "$long")"
# Lines shifted by this id would read its second half as the reviewer type.
untouched capture-control-character "$(started '.agent_id = "x\nsecurity-critic" | .agent_type = "general-purpose"')"
# Command substitution would drop this newline and leave a reviewer's name.
untouched capture-control-character-type "$(started '.agent_id = "b9" | .agent_type = "security-critic\n"')"
fresh; capture "$(start_of "$ok64" security-critic)"; capture "$(stop_of "$ok64" security-critic)"
stored capture-agent-id-64 "p1/$ok64.1.json"

# --- capture: the pass it writes to
passes p9 p10; printf 'verdict: PASS\n' > "$state/$SID/p9/verdict"
capture "$begun"; registered pass-order-open "p10/.start-$A"
passes p9 p10; printf 'verdict: PASS\n' > "$state/$SID/p10/verdict"
untouched pass-order-closed "$begun"
passes p1 p99x; capture "$begun"; registered pass-stray-name "p1/.start-$A"
passes p1 p08; capture "$begun"; registered pass-leading-zero "p1/.start-$A"
passes p1; mkdir "$state/$SID/p2"; capture "$begun"; registered pass-no-json "p1/.start-$A"
passes p0; untouched pass-zero-start "$begun"
echo security-critic > "$state/$SID/p0/.start-$A"; untouched pass-zero-stop "$recorded"
# A reviewer still running when its pass is replaced reports into its own.
fresh; open_ diff --plan demo; capture "$recorded"; stored capture-straggler "p1/$A.1.json"
fresh; open_ diff --plan demo; capture "$(start_of b2 architecture-critic)"
registered capture-newest-pass "p1/.start-$A" p2/.start-b2
capture "$begun"; capture "$recorded"; stored capture-reregistered "p2/$A.1.json"

# --- capture: where the records are
fresh
with=(XDG_STATE_HOME="$F/xdg"); decoy "$F/xdg"
capture "$recorded"; stored capture-xdg-ignored "p1/$A.1.json"
rm -rf "$F/xdg"
decoy "$F/cwd/rel/.local/state"
with=(HOME=rel); untouched capture-home-relative "$recorded"
rm -rf "$F/cwd/rel"
with=(env -u HOME); untouched capture-home-unset "$recorded"

# --- the records directories: real, this user's, and nobody else's to write
two='"required":["security-critic","architecture-critic"]'
# private NAME: capture stores nothing and open refuses.
private() {
  untouched "capture-$1" "$recorded"
  refuses "open-$1" 'state dir unsafe: not a private directory of this user' plan --plan demo
}
# refuses NAME TEXT ARG...: exit 2 with that message, and nothing written.
refuses() {
  local n=$1 text=$2; shift 2
  local before; before=$(snapshot)
  open_ "$@"
  if [ "$rc" -ne 2 ]; then ko "$n" "want exit 2, got exit $rc: $out $err"; return; fi
  if [ -n "$out" ] || [ "$(snapshot)" != "$before" ]; then ko "$n" "refused, but printed or wrote: $out"; return; fi
  case $err in
    *"review-verdict: $text"*) ok "$n" ;;
    *) ko "$n" "message not found: review-verdict: $text: $err" ;;
  esac
}
with=()
for level in workflow reviews session; do
  case $level in
    workflow) d=${state%/*} ;;
    reviews) d=$state ;;
    session) d=$state/$SID ;;
  esac
  # A link to a directory that is otherwise in order.
  fresh; rm -rf "$F/target"; mv "$d" "$F/target"; ln -s "$F/target" "$d"; private "dir-link-$level"
  fresh; chmod g+w "$d"; private "dir-group-$level"
  fresh; chmod o+w "$d"; private "dir-other-$level"
  if [ "$(id -u)" -eq 0 ]; then
    fresh; chown 65534 "$d"; private "dir-owner-$level"
  else
    skipped "dir-owner-$level" "only root can give a directory another owner"
  fi
done
rm -rf "$F/target"
# Unsafe is said with no marker too, and of a level that is a link to nothing.
rm -rf "$home/.local"; mkdir -p "$state"; chmod g+w "$state"
refuses open-unsafe-unmarked 'state dir unsafe' plan --plan demo
rm -rf "$home/.local"; mkdir -p "${state%/*}"; ln -s "$F/nowhere" "$state"
private dir-dangling
rm -rf "$home/.local"; mkdir -p "$state"; : > "$state/$SID"
private dir-file

# --- capture: tools
fresh
with=(CLAUDE_WORKFLOW_JQ=/nonexistent); untouched capture-jq-missing "$recorded"
mkdir -p "$F/cwd/rel" && ln -s "$(command -v jq)" "$F/cwd/rel/jq"
with=(CLAUDE_WORKFLOW_JQ=rel/jq); untouched capture-jq-relative "$recorded"
# A jq that ends its lines with CRLF, as jq.exe does.
stub "$F/crlfjq" "\"$(command -v jq)\" \"\$@\" | awk '{ printf \"%s\\r\\n\", \$0 }'"
with=(); fresh
with=(CLAUDE_WORKFLOW_JQ="$F/crlfjq"); capture "$recorded"
if quiet && [ "$(jq -r .type "$(records)" 2>/dev/null | tr -d '\r')" = security-critic ]; then ok capture-jq-crlf
else ko capture-jq-crlf "want a record, got exit $rc: $out $err; $(records)"; fi
# A ~/.jq that redefines what the filters call: the record's, then the ids'.
with=(); fresh
printf 'def strings: "x";\n' > "$home/.jq"
capture "$recorded"
rm "$home/.jq"
if quiet && [ "$(jq -r .model "$(records)" 2>/dev/null)" = claude-sonnet-5-6 ]; then ok capture-jq-home-record
else ko capture-jq-home-record "got exit $rc: $(dump)"; fi
fresh
printf 'def explode: [];\n' > "$home/.jq"
untouched capture-jq-home-ids "$(started '.agent_id = "b9" | .agent_type = "security-critic\n"')"
rm "$home/.jq"
# A jq that gets the ids out and then fails on the record: the stop is seen lost.
stub "$F/halfjq" "case \"\$*\" in *last_assistant_message*) printf '{\"half'; exit 1 ;; esac
exec \"$(command -v jq)\" \"\$@\""
fresh
with=(CLAUDE_WORKFLOW_JQ="$F/halfjq"); capture "$recorded"
if quiet && [ "$(count)" -eq 0 ] && [ -d "$state/$SID/p1/.seq-1" ]; then ok capture-record-fails
else ko capture-record-fails "want a claim and no record, got exit $rc: $out $err; $(dump)"; fi

# A claim that cannot be made must end. The stub kills the script after 20 tries,
# so that a loop that never ends fails instead of hanging the suite.
stub "$F/badmkdir/mkdir" "n=\$((\$(cat '$F/tries' 2>/dev/null || echo 0) + 1)); echo \"\$n\" > '$F/tries'
[ \"\$n\" -lt 20 ] || kill \$PPID
echo boom >&2; exit 1"
with=(); fresh; rm -f "$F/tries"
with=(PATH="$F/badmkdir:$PATH"); capture "$recorded"
if quiet && [ "$(count)" -eq 0 ]; then ok capture-cannot-claim
else ko capture-cannot-claim "want exit 0 and no record, got exit $rc: $out $err"; fi
stub "$F/badmktemp/mktemp" 'echo boom; echo boom >&2; exit 1'
with=(); fresh
with=(PATH="$F/badmktemp:$PATH"); capture "$recorded"
# The claim stays with no record: that is how a lost stop is seen.
if quiet && [ "$(count)" -eq 0 ] && [ -d "$state/$SID/p1/.seq-1" ]; then ok capture-mktemp-fails
else ko capture-mktemp-fails "want exit 0, silence, a claim and no record, got exit $rc: $out $err"; fi
stub "$F/badmv/mv" 'exit 1'
with=(); fresh
with=(PATH="$F/badmv:$PATH"); capture "$recorded"
left=$(find "$state/$SID/p1" -type f ! -name pass.json ! -name '.start-*')
if quiet && [ -z "$left" ]; then ok capture-mv-fails
else ko capture-mv-fails "want exit 0 and no file left behind, got exit $rc: $left"; fi
# The records directory cannot exist: capture is silent, exit 0.
mkdir -p "$F/filehome"; : > "$F/filehome/.local"
with=(HOME="$F/filehome"); untouched capture-unwritable "$recorded"

# --- PATH. The cwd holds tools that fail.
tools='cat mktemp mkdir mv ls tr'
for t in $tools; do stub "$F/cwd/$t" 'exit 1'; done
with=(); fresh
with=(PATH=".:$PATH"); capture "$recorded"; stored path-relative "p1/$A.1.json"
with=(); fresh
with=(PATH=. CLAUDE_WORKFLOW_JQ="$(command -v jq)"); capture "$recorded"; stored path-all-relative "p1/$A.1.json"
with=()
for t in $tools; do rm "$F/cwd/$t"; done

# --- open
# printed PASS: the last open said it made that pass.
printed() { [ "$rc" -eq 0 ] && [ "$out" = "pass: $1" ] && [ -z "$err" ]; }
# opened NAME PASS
opened() {
  if printed "$2"; then ok "$1"
  else ko "$1" "want exit 0 and pass: $2, got exit $rc: $out $err"; fi
}
# meta NAME PASS JSON: opened, with that pass.json.
meta() {
  local got want
  got=$(jq -S -c . "$state/$SID/$2/pass.json" 2>/dev/null | tr -d '\r')
  want=$(printf '%s' "$3" | jq -S -c . | tr -d '\r')
  if printed "$2" && [ "$got" = "$want" ]; then ok "$1"
  else ko "$1" "want pass: $2 and $want, got exit $rc: $out $err; $got"; fi
}
# not_opted NAME [ARG...]: exit 3 with its one line, nothing written.
not_opted() {
  local n=$1 before; before=$(snapshot)
  shift
  [ "$#" -gt 0 ] || set -- plan --plan demo
  open_ "$@"
  if [ "$rc" -eq 3 ] && [ -z "$out" ] && [ "$err" = 'review-verdict: not opted in' ] && [ "$(snapshot)" = "$before" ]; then ok "$n"
  else ko "$n" "want exit 3 and 'not opted in', got exit $rc: $out $err"; fi
}
base="{\"floor\":\"high\",\"plan\":\"demo\",\"stage\":\"plan\",$two,\"waived\":[]}"

reset; open_ plan --plan demo; meta open-plan p1 "$base"
reset; open_ diff --plan demo
meta open-diff p1 '{"floor":"high","plan":"demo","required":["security-critic","architecture-critic","bug-hunter"],"stage":"diff","waived":[]}'
reset; open_ recheck --plan demo --require bug-hunter,security-critic,bug-hunter
meta open-recheck p1 '{"floor":"high","plan":"demo","required":["bug-hunter","security-critic"],"stage":"recheck","waived":[]}'
reset; open_ plan --plan demo --waived bug-hunter,security-critic,bug-hunter
meta open-waived p1 "{\"floor\":\"high\",\"plan\":\"demo\",\"stage\":\"plan\",$two,\"waived\":[\"bug-hunter\",\"security-critic\"]}"
reset; open_ plan --plan demo --effort xhigh
meta open-effort-xhigh p1 "{\"floor\":\"xhigh\",\"plan\":\"demo\",\"stage\":\"plan\",$two,\"waived\":[]}"
reset; open_ plan --plan 2026-01-01-demo_x.v2
meta open-plan-slug-dot p1 "{\"floor\":\"high\",\"plan\":\"2026-01-01-demo_x.v2\",\"stage\":\"plan\",$two,\"waived\":[]}"

passes
refuses open-no-stage 'open needs a stage'
refuses open-unknown-stage 'unknown stage: the stages are plan, diff and recheck' final --plan demo
for e in max high medium low '' XHIGH; do
  refuses "open-effort-refused '$e'" '--effort takes xhigh' plan --plan demo --effort "$e"
done
refuses open-recheck-no-require 'recheck needs --require' recheck --plan demo
refuses open-recheck-empty 'recheck needs --require' recheck --plan demo --require ''
refuses open-recheck-gap '--require takes only security-critic, architecture-critic and bug-hunter' recheck --plan demo --require ,bug-hunter
refuses open-recheck-unknown '--require takes only security-critic' recheck --plan demo --require bug-hunter,implementer
refuses open-recheck-spaces '--require takes only security-critic' recheck --plan demo --require 'bug-hunter security-critic'
refuses open-require-on-plan '--require is for recheck only' plan --plan demo --require security-critic
refuses open-require-on-diff '--require is for recheck only' diff --plan demo --require ''
refuses open-waived-unknown '--waived takes only security-critic' plan --plan demo --waived implementer
refuses open-waived-empty '--waived needs the reviewers it waives' plan --plan demo --waived ''
refuses open-waived-no-value '--waived needs a value' plan --plan demo --waived
refuses open-plan-slug-missing '--plan needs a slug' plan
refuses open-plan-slug-path '--plan needs a slug' plan --plan ../demo
refuses open-plan-slug-quote '--plan needs a slug' plan --plan 'a"b'
refuses open-plan-slug-backslash '--plan needs a slug' plan --plan 'a\b'
refuses open-plan-slug-long '--plan needs a slug' plan --plan "$long"
refuses open-unknown-argument 'unknown argument to open' plan --plan demo --force yes
refuses open-no-value '--effort needs a value' plan --plan demo --effort
mkdir -p "$F/cwd/rel/.local/state/claude-workflow/reviews/$SID"; : > "$F/cwd/rel/.local/state/claude-workflow/reviews/$SID/wired"
with=(HOME=rel); refuses open-home-relative 'HOME is not an absolute path' plan --plan demo
with=(env -u HOME); refuses open-home-unset 'HOME is not an absolute path' plan --plan demo
rm -rf "$F/cwd/rel/.local"
nojq='opted in, but jq does not run'
with=(CLAUDE_WORKFLOW_JQ=/nonexistent); refuses open-jq-missing "$nojq" plan --plan demo
with=(CLAUDE_WORKFLOW_JQ=rel/jq); refuses open-jq-relative "$nojq" plan --plan demo
# An executable that cannot run, or says nothing, is no jq.
stub "$F/brokenjq" 'exit 1'; stub "$F/silentjq" 'exit 0'
with=(CLAUDE_WORKFLOW_JQ="$F/brokenjq"); refuses open-jq-broken "$nojq" plan --plan demo
with=(CLAUDE_WORKFLOW_JQ="$F/silentjq"); refuses open-jq-silent "$nojq" plan --plan demo
# A jq that fails only where pass.json is written.
stub "$F/metajq" "case \"\$*\" in *'--arg stage'*) exit 1 ;; esac
exec \"$(command -v jq)\" \"\$@\""
with=(CLAUDE_WORKFLOW_JQ="$F/metajq"); refuses open-meta-fails 'cannot store the new pass' plan --plan demo
with=()

# The pass before: abandoned if it is open, left alone if it has a verdict.
reset; open_ plan --plan demo; open_ diff --plan demo
if [ "$(cat "$state/$SID/p1/verdict" 2>/dev/null)" = 'reason: abandoned
verdict: BLOCKED' ]; then opened open-abandons p2
else ko open-abandons "p1's verdict is: $(cat "$state/$SID/p1/verdict" 2>&1)"; fi
printf 'verdict: PASS\n' > "$state/$SID/p2/verdict"
open_ plan --plan demo
if [ "$(cat "$state/$SID/p2/verdict")" = 'verdict: PASS' ]; then opened open-after-verdict p3
else ko open-after-verdict "p2's verdict is now: $(cat "$state/$SID/p2/verdict")"; fi
passes p9 p10; printf 'verdict: PASS\n' > "$state/$SID/p9/verdict"; printf 'verdict: PASS\n' > "$state/$SID/p10/verdict"
open_ plan --plan demo; opened pass-order-next p11
# A p<k> with no pass.json is no pass, but its number is taken.
passes p1; mkdir "$state/$SID/p2"; open_ plan --plan demo
if [ -f "$state/$SID/p1/verdict" ] && [ ! -e "$state/$SID/p2/verdict" ]; then opened open-empty-pass p3
else ko open-empty-pass "want p1 abandoned and p2 left alone, got exit $rc: $out $err"; fi
passes; : > "$state/$SID/p5"; open_ plan --plan demo; opened open-stray-file p1
passes p08; open_ plan --plan demo; opened open-pass-p08 p1
passes p99999999999999999999; open_ plan --plan demo; opened open-pass-long p1
passes p100000000; open_ plan --plan demo; opened open-pass-nine-digits p100000001
passes p999999998; open_ plan --plan demo; opened open-pass-last p999999999
# Refused before anything is written: the open p999999999 stays open.
passes p999999999; refuses open-pass-full 'no pass id is left in this session' plan --plan demo
passes p1
with=(PATH="$F/badmv:$PATH"); refuses open-abandon-fails 'cannot close the pass that is still open' plan --plan demo
# With no open pass the failing mv is the new pass's own; no empty p1 is left.
passes; refuses open-store-fails 'cannot store the new pass' plan --plan demo
with=()

# --- open: opted in
rm -rf "$home/.local"
not_opted open-not-opted-in
not_opted open-not-opted-in-bad-args bogus
with=(CLAUDE_WORKFLOW_JQ=/nonexistent); not_opted open-jq-missing-not-opted-in
with=()
# The marker opts a session in: not its directory, nor another session's marker.
mkdir -p "$state/$SID"; not_opted open-no-marker
rm -rf "$home/.local"; mark other; not_opted open-other-session
# No session id, or what is none, is no session, whatever it leads to.
reset
with=(env -u CLAUDE_CODE_SESSION_ID); not_opted open-not-opted-in-no-session
with=(); sid=; not_opted open-session-empty
sid=../reviews/$SID; not_opted open-session-bad
mark "$long"; sid=$long; not_opted open-session-long
sid=$SID
# Passes and no marker: something removed it. An empty p<k> is no pass.
rm -rf "$home/.local"; mkdir -p "$state/$SID/p1"; not_opted open-empty-pass-no-marker
passes p1; rm "$state/$SID/wired"
refuses open-marker-lost 'wired marker lost' plan --plan demo
# What is there but is no file.
for c in dir link dangling; do
  rm -rf "$home/.local"; mkdir -p "$state/$SID"
  case $c in
    dir) mkdir "$state/$SID/wired" ;;
    link) : > "$F/elsewhere"; ln -s "$F/elsewhere" "$state/$SID/wired" ;;
    dangling) ln -s "$F/nowhere" "$state/$SID/wired" ;;
  esac
  refuses "open-wired-$c" 'state dir unsafe: not a regular file' plan --plan demo
done

# ~/.jq: redefining `split` must not change pass.json, and one jq cannot read
# must not stop jq being found.
printf 'def split($x): ["x"];\n' > "$home/.jq"
reset; open_ plan --plan demo; meta open-jq-home-meta p1 "$base"
printf '(\n' > "$home/.jq"
reset; open_ plan --plan demo; opened open-jq-home-broken p1
rm "$home/.jq"

# --- usage
rm -rf "$home/.local"
for c in '' verdict --help; do
  before=$(snapshot)
  # shellcheck disable=SC2086 # '' means no argument
  run "$F/cwd" '' "$installed" $c
  if [ "$rc" -eq 2 ] && [ -z "$out" ] && [[ $err == *'review-verdict: usage:'* ]] && [ "$(snapshot)" = "$before" ]; then ok "usage '$c'"
  else ko "usage '$c'" "want exit 2 and the usage line, got exit $rc: $out $err"; fi
done

echo "review-verdict: $pass passed, $fail failed, $skip skipped"
# A run that passed nothing proves nothing.
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
