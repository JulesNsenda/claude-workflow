#!/bin/sh
#
# review-verdict.sh — the computed review verdict: in a project that opted in, the
# harness captures each named reviewer's report and effort, and this script
# judges them, so the verdict is not the main session's reading of the prose.
# Wired per project by review-capture-hook.json, beside this file; run as
# `sh <path>`, so POSIX only. Fixtures: scripts/tests/review-verdict.sh.
#
# THIS HEADER IS THE ONE OWNER OF THE CONTRACT: the reviewer types, the stages,
# the record layout, the report rules and the verdict words. The plan-gates skill
# points here. `capture` and `open` are implemented; `close` and `tally` are
# described here and not implemented yet, so calling one is a usage error.
#
# PASS says that every required report is present, complete and at the effort
# floor. It says nothing about the findings, which the session still triages.
#
# COMMANDS
#   capture   the SessionStart, SubagentStart and SubagentStop hook, the hook
#             input on stdin.
#   open <stage> --plan <slug> [--effort xhigh] [--require t1,t2]
#        [--waived t1,t2]
#             run by the session before it spawns the reviewers.
#   close     judges the session's open pass and makes it final.
#   tally --plan <slug>   counts the stored passes of a plan.
#
# REVIEWER TYPES: security-critic, architecture-critic, bug-hunter, as the
# harness reports `agent_type`. Nothing else is captured or required: not the
# helpers, not the implementer, not the general-purpose agents the built-ins run
# as, and not the same names under a plugin's `name:` prefix.
#
# STAGES, and the reviewers each requires:
#   plan      security-critic, architecture-critic
#   diff      security-critic, architecture-critic, bug-hunter
#   recheck   the --require list: comma-separated, not empty, the three types
#             only (a fix-loop re-check, a re-open, a re-plan). --require is
#             refused at the other stages, which fix their reviewers.
# --waived, at any stage, is such a list too: the reviewers whose `not reviewed`
# in an earlier pass the user has waived (see VERDICT).
# The effort floor of a pass is `high`; --effort xhigh raises it.
# <slug> is 1 to 64 letters, digits, ., _ or -, and never part of a path. tally
# counts by it alone, across sessions and projects, so it should name one plan
# only (the plan file's dated name without .md does).
#
# RECORDS, outside the work tree, created with umask 077:
#   $HOME/.local/state/claude-workflow/reviews/<session_id>/
#     wired                 empty; see OPTED IN
#     p<k>/                 one pass; the pass id is p<k>, k from 1, with no
#                           leading zero and at most 9 digits
#       pass.json           {"stage","plan","floor","required":[type,...],
#                           "waived":[type,...]}. A p<k> without it is not a
#                           pass: capture and tally skip it; open still counts it
#                           when it chooses k
#       .start-<agent_id>   the type of a reviewer that started in this pass
#       <agent_id>.<n>.json one stop: {"type","model","effort","report"} and
#                           nothing else; a value the harness did not give as a
#                           string is null
#       .seq-<n>/           claimed before record <n> is made; empty
#       verdict             present once the pass is final: what close printed,
#                           or, for an abandoned pass, `reason: abandoned` then
#                           `verdict: BLOCKED`. Either way exactly one `verdict:`
#                           line, the last one; tally reads it
# <n> counts the stops of the whole pass, not of one agent: the higher number is
# the later report. A stop is lost where a .seq-<n> has no record <n>, or a
# .start-<agent_id> has no record of that agent: a stop whose input jq could not
# parse, or a reviewer that has not stopped, shows as the second.
# HOME must be an absolute path. claude-workflow/, reviews/ and <session_id>/
# must be real directories of this user that neither group nor others can write
# to: else capture stores nothing and open refuses. Ids are
# ^[A-Za-z0-9_-]{1,64}$ and are checked before they are part of a path. The open
# pass of a session is its highest p<k> with a pass.json and no verdict file;
# there is at most one, because open abandons it first.
#
# CAPTURE. Everything is keyed on CLAUDE_CODE_SESSION_ID from the hook's
# environment, the variable open reads (measured equal to the input's
# session_id); absent or not a valid id, nothing is written. First, on every
# event, before jq is looked for and without the input, capture makes the three
# directories, one level at a time, each checked before the next is made in it,
# and creates `wired` if nothing is there: the harness's own word that this
# session loaded the capture hooks. That is all SessionStart is for. At
# SubagentStart a reviewer is registered (.start-<agent_id>) in the session's
# open pass. At SubagentStop its report is stored in the pass that registered it
# (the highest, if several), open or already final; a stop that no pass
# registered is ignored. So a reviewer that is still running when its pass is
# replaced cannot report into the next one.
#
# REPORT RULES (close). A report is good only if
#   - it holds no `not reviewed`: the whole report lowercased and every byte that
#     is not a-z deleted, newlines included, holds no `notreviewed` (a finding
#     that quotes the phrase blocks too: the price of not reading finding bodies);
#   - its last non-empty line is `end — <N> finding` or `end — <N> findings`,
#     <N> one to four digits, and nothing more;
#   - when <N> is zero, some line starts `n/a —`.
# For the two line rules each line is normalised: a trailing CR dropped; every
# `*`, `_` and backtick deleted; leading blanks and list markers (`-`, `+`, `1.`,
# `1)`) dropped; blank runs squeezed; `—`, `–` and `-` read as one dash; letters
# compared case-insensitively. No finding body is read otherwise: no severity, no
# count of findings.
#
# VERDICT (close). Per required type, the latest record (highest <n>) must be a
# good report at the pass's effort floor or above, the order being low, medium,
# high, xhigh, max; a missing or unknown effort is below every floor. No report of
# that type in the pass, latest or not, may hold `not reviewed`: a re-run
# supersedes a malformed or low-effort report, never a `not reviewed`. A `not
# reviewed` in pass j of the same plan in the session, abandoned ones included,
# counts against a later pass too, unless some pass after j, that later pass
# included, names its type in `waived`. A lost stop in an earlier pass of the plan
# counts the same way and is waived the same way: a `.start-<agent_id>` with no
# record of that agent, as a `not reviewed` for the type it holds; a `.seq-<n>`
# with no record <n>, which holds no type, as one for every required type. A lost stop in this pass, a pass.json or record that cannot be read or is
# corrupt (JSON that will not parse), of this pass or of an earlier one close has
# to read, no open pass, or no jq blocks the whole pass. `malformed` says only
# that a report breaks a report rule, and a re-run supersedes it.
# Output, on stdout, stored as the pass's verdict file:
#   pass: p<k>
#   stage: <stage>
#   plan: <slug>
#   floor: <effort>
#   waived: <the types this pass waives>
#   artifacts_expected: <required types>
#   artifacts_found: <required types with a record>
#   checks_passed: <required types whose status is ok>
#   checks_failed: <the other required types>
#   reviewer: <type> <status> model=<model> effort=<effort>   (one per type)
#   reason: <why>          (only when the pass as a whole could not be judged)
#   verdict: PASS          or   verdict: BLOCKED
# For a pass with no .start-* at all the reason is: capture registered no reviewer
# in this pass: the Subagent hooks are not running for this session.
# <status> is the first that applies of: missing, not-reviewed, effort, report
# (any other report rule), ok. A model or effort is printed only if it is 1 to 80
# of A-Za-z0-9 : . _ [ ] -, else as `unknown`; report text is never printed. The
# model is reported, not judged. The verdict words are PASS and BLOCKED, nothing
# else, and only exit 0 WITH the line `verdict: PASS` is a pass: any other
# output or exit, a crash included, reads as BLOCKED. close exits 0 for PASS, 1
# otherwise.
#
# TALLY. `verdicts: P<p>/B<b>` over every stored pass of the plan, in all
# sessions: P only for a verdict file with the line `verdict: PASS`, B for every
# other pass, one never closed included. No stored pass: `verdicts: none`. A
# pass.json that cannot be read or is corrupt, so that its plan is unknown:
# `verdicts: unknown`, exit 1.
#
# OPTED IN. A session is opted in when reviews/<session_id>/wired is there: a
# regular file, no link, under the three private directories. capture writes it,
# so it says what hooks this session loaded, whatever directory open runs in. The
# opt-in therefore applies from the next session start: hooks are loaded at
# launch. Marker there: jq is looked for and run, and a failure is exit 2, opted
# in but jq does not run. Marker absent: exit 3, not opted in (no session id,
# hooks disabled, a project that never opted in, or an opt-in added after launch:
# in each, capture does not run for this session), except exit 2, wired marker
# lost, where the session already holds a p<k>/pass.json. Exit 2, state dir
# unsafe, where one of the three directories exists and fails the check, or
# `wired` exists and is not a regular file.
#
# EXIT STATUS. capture: always 0, and it prints nothing: a SubagentStop hook that
# exits 2 keeps the subagent running, and what a SessionStart hook prints enters
# the context. open: 0 with `pass: p<k>` on stdout; 3 with `review-verdict: not
# opted in` on stderr, the ONE result that means "run as today"; 2 for anything
# else, with its own `review-verdict:` line. The opt-in check comes first, before
# the arguments.
#
# This forces the verdict to come from what the harness saw. It is a check against
# drift, not a defence against intent. Not defended: a session that skips open or
# close, edits or deletes the records, writes a `wired` marker by hand, passes a
# reduced --require or a --waived the user did not give, leaves out --effort xhigh
# or removes the hook; a project or plugin agent that shadows a reviewer's name,
# one that the change under review adds included; a reviewer's false `n/a`, or one
# that prompt injection in the code under review brought about; a turn-level model
# fallback; a committed project `env` that changes HOME, PATH or
# CLAUDE_WORKFLOW_JQ; a project that did not opt in; Windows without Git Bash,
# where the three hooks are unmeasured and one may be read as blocking; a partial
# install, a Subagent event missing (fails closed: every reviewer is missing); a
# marker that outlives its hooks, as in a session resumed after the opt-in was
# removed (fails closed: delete <session_id>/wired, or start a new session); a new
# session id (/clear, a fork, a restart), which starts the `not reviewed`
# carry-over afresh; a borrowed CLAUDE_CODE_SESSION_ID (it can only block); two
# processes that resume one id at once; a reviewer that prompt injection turns to
# tampering with the records (it shares HOME and the session id); and project
# settings that end in "run as today" and not in BLOCKED: `disableAllHooks`, and
# an `env` that moves HOME.

set -u
# Byte ranges in the id checks: in some locales [A-Za-z] takes in other letters.
LC_ALL=C
export LC_ALL
umask 077

# Only absolute PATH entries: a `.`, empty or relative one would run whatever the
# project holds under the name of jq, ls or mktemp. An empty PATH means the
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

refuse() { printf 'review-verdict: %s\n' "$1" >&2; exit 2; }

valid_id() {
  case $1 in '' | *[!A-Za-z0-9_-]*) return 1 ;; esac
  [ "${#1}" -le 64 ]
}

# A slug is never part of a path, so a dot is harmless; `"` and `\` stay out.
valid_slug() {
  case $1 in '' | *[!A-Za-z0-9_.-]*) return 1 ;; esac
  [ "${#1}" -le 64 ]
}

is_reviewer() {
  case $1 in security-critic | architecture-critic | bug-hunter) ;; *) return 1 ;; esac
}

# type_list LIST: sets $names to the reviewer types of a comma list, once each.
type_list() {
  names=
  set -f
  IFS=,
  for t in $1; do
    is_reviewer "$t" || return 1
    case " $names " in
      *" $t "*) ;;
      *) names=$names${names:+ }$t ;;
    esac
  done
  unset IFS
  set +f
}

# Sets $jq, and succeeds only if it runs: an executable that cannot, or says
# nothing, is no jq. CLAUDE_WORKFLOW_JQ must be absolute too. Every call of jq
# moves HOME, because it loads ~/.jq, which can redefine what a filter calls, and
# discards its stderr.
find_jq() {
  jq=${CLAUDE_WORKFLOW_JQ:-$(command -v jq)}
  case $jq in /*) ;; *) return 1 ;; esac
  [ "$(HOME=/nonexistent "$jq" -rn '"ok"' 2> /dev/null | tr -d '\r')" = ok ]
}

# Sets $state, the workflow's own directory, and $reviews, the records of every
# session. From HOME alone: the hook and the session's shell must agree on it.
records_dir() {
  case ${HOME:-} in /*) ;; *) return 1 ;; esac
  state=$HOME/.local/state/claude-workflow
  reviews=$state/reviews
}

# private_dir DIR: a real directory of this user that nobody else can write to.
# ls answers both the type and the mode: a symlink shows as `l`.
private_dir() {
  # -O is not POSIX; dash, bash and busybox sh all have it.
  # shellcheck disable=SC3067
  [ -O "$1" ] || return 1
  case $(ls -ld "$1") in
    d????-??-*) ;;
    *) return 1 ;;
  esac
}

# last_pass SESSION_DIR [NAME]: sets $last to the highest k of its p<k> that
# holds NAME (with no NAME: that is a directory), 0 for none. By number: in glob
# order p9 comes after p10. A leading zero would be read as octal and a long
# number overflows, so neither is a pass.
last_pass() {
  last=0
  for d in "$1"/p*; do
    k=${d##*/p}
    case $k in '' | 0* | *[!0-9]* | ??????????*) continue ;; esac
    [ -e "$d/${2:-.}" ] || continue
    [ "$k" -le "$last" ] || last=$k
  done
}

# open_pass_of DIR: true, with $last its number, when the session has an open
# pass: the highest p<k> with a pass.json, and no verdict yet (see RECORDS).
open_pass_of() {
  last_pass "$1" pass.json
  [ "$last" -gt 0 ] && [ ! -e "$1/p$last/verdict" ]
}

# write_file FILE TEXT: through a temp file in FILE's directory, then mv, so that
# a reader never sees half a file.
write_file() {
  tmp=$(mktemp "${1%/*}/.tmp.XXXXXX") || return 1
  printf '%s\n' "$2" > "$tmp" && mv "$tmp" "$1" && return 0
  rm -f "$tmp"
  return 1
}

# Makes what is missing of $state, $reviews and $dir, one level at a time, each
# checked before the next is made in it, so that nothing is made through a link.
make_chain() {
  [ -d "${state%/*}" ] || mkdir -p "${state%/*}"
  for d in "$state" "$reviews" "$dir"; do
    # Without -p, and its status unread: a level another hook made first will do.
    [ -d "$d" ] || mkdir "$d"
    private_dir "$d" || return 1
  done
}

# SubagentStart: note which pass this reviewer belongs to.
register() {
  is_reviewer "$type" || exit 0
  open_pass_of "$dir" || exit 0
  pass=$dir/p$last
  write_file "$pass/.start-$aid" "$type"
}

# SubagentStop: store the report in the pass that registered this agent.
record_stop() {
  last_pass "$dir" ".start-$aid"
  [ "$last" -gt 0 ] || exit 0
  pass=$dir/p$last

  # Claimed before the record is made, so that a failure from here on shows as a
  # stop that was lost. mkdir is atomic, so reviewers that stop together get
  # different numbers. A mkdir that fails on a number nobody holds cannot write
  # at all: give up rather than count on for ever.
  n=1
  until mkdir "$pass/.seq-$n"; do
    [ -d "$pass/.seq-$n" ] || exit 0
    n=$((n + 1))
  done
  is_reviewer "$type" || exit 0

  # shellcheck disable=SC2016 # nothing here is for the shell
  filter='{ type: .agent_type,
    model: ((.model | strings) // null),
    effort: ((.effort | objects | .level | strings) // null),
    report: ((.last_assistant_message | strings) // null) }'
  record=$(printf '%s\n' "$input" | HOME=/nonexistent "$jq" -c "$filter" 2> /dev/null) || exit 0
  write_file "$pass/$aid.$n.json" "$record"
}

# Every exit is 0 and silent: see EXIT STATUS above.
capture() {
  exec > /dev/null 2>&1
  sid=${CLAUDE_CODE_SESSION_ID:-}
  valid_id "$sid" || exit 0
  records_dir || exit 0
  dir=$reviews/$sid
  make_chain || exit 0
  # Before anything that needs jq: with none, open must still find the session
  # opted in, and say so. Only where nothing is there, so that no link is written
  # through; printf, because a failed redirection of `:` would end the shell.
  [ -e "$dir/wired" ] || [ -L "$dir/wired" ] || printf '' > "$dir/wired"
  find_jq || exit 0
  input=$(cat) || exit 0

  # Four lines out: a tag, the event, the agent's id, the type. A control
  # character would split a value across lines or vanish in command
  # substitution, so it is refused inside jq; `explode`, not test(), which needs
  # regex support.
  # shellcheck disable=SC2016 # nothing here is for the shell
  filter='
    def plain: type == "string" and (explode | any(. < 32 or . == 127) | not);
    if type == "object" and (.hook_event_name | plain) and (.agent_id | plain) then
      "ok", .hook_event_name, .agent_id,
      (if (.agent_type | plain) then .agent_type else "" end)
    else empty end'
  # Any jq failure discards the output: a valid object followed by garbage
  # prints first and fails afterwards.
  out=$(printf '%s\n' "$input" | HOME=/nonexistent "$jq" -r "$filter" 2> /dev/null) || exit 0
  # jq.exe on Windows ends its lines with CRLF. With tr, on the whole output:
  # `${value%CR}` is quadratic in bash 3.2, macOS's sh.
  out=$(printf '%s\n' "$out" | tr -d '\r') || exit 0
  tag='' event='' aid='' type=''
  { IFS= read -r tag; IFS= read -r event; IFS= read -r aid; IFS= read -r type; } << EOF
$out
EOF
  [ "$tag" = ok ] || exit 0
  valid_id "$aid" || exit 0
  case $event in
    SubagentStart) register ;;
    SubagentStop) record_stop ;;
  esac
  exit 0
}

# open's opt-in check (see OPTED IN above): returns with $dir, the session's
# records, where the marker is in order; else exits 3, or 2 where "not opted in"
# cannot be said.
check_opt_in() {
  sid=${CLAUDE_CODE_SESSION_ID:-}
  valid_id "$sid" || not_opted_in
  records_dir || refuse "HOME is not an absolute path, so there is no telling whether this session opted in"
  dir=$reviews/$sid
  # What exists of the chain must be safe, marked or not. -L: a link to nothing
  # is there too.
  for d in "$state" "$reviews" "$dir"; do
    [ -e "$d" ] || [ -L "$d" ] || break
    private_dir "$d" || refuse "state dir unsafe: not a private directory of this user: $d"
  done
  if [ -e "$dir/wired" ] || [ -L "$dir/wired" ]; then
    { [ -f "$dir/wired" ] && [ ! -L "$dir/wired" ]; } || refuse "state dir unsafe: not a regular file: $dir/wired"
    return 0
  fi
  last_pass "$dir" pass.json
  [ "$last" -eq 0 ] || refuse "wired marker lost: this session has review passes, but no $dir/wired"
  not_opted_in
}

not_opted_in() {
  echo "review-verdict: not opted in" >&2
  exit 3
}

open_pass() {
  # First, so that a project that did not opt in gets its one answer whatever
  # else is wrong.
  check_opt_in
  find_jq || refuse "opted in, but jq does not run: none at an absolute path, or it fails"
  [ "$#" -gt 0 ] || refuse "open needs a stage: plan, diff or recheck"
  stage=$1
  shift
  case $stage in
    plan) required='security-critic architecture-critic' ;;
    diff) required='security-critic architecture-critic bug-hunter' ;;
    recheck) required= ;;
    *) refuse "unknown stage: the stages are plan, diff and recheck" ;;
  esac
  plan=
  floor=high
  list=
  listed=
  wlist=
  wlisted=
  while [ "$#" -gt 0 ]; do
    case $1 in
      --plan | --effort | --require | --waived) [ "$#" -ge 2 ] || refuse "$1 needs a value" ;;
      *) refuse "unknown argument to open" ;;
    esac
    case $1 in
      --plan) plan=$2 ;;
      --effort)
        [ "$2" = xhigh ] || refuse "--effort takes xhigh: it only raises the floor, which is high"
        floor=$2
        ;;
      --require) list=$2 listed=1 ;;
      --waived) wlist=$2 wlisted=1 ;;
    esac
    shift 2
  done
  valid_slug "$plan" || refuse "--plan needs a slug of 1 to 64 letters, digits, ., _ or -"
  if [ "$stage" = recheck ]; then
    [ -n "$list" ] || refuse "recheck needs --require with the reviewers it re-runs"
    type_list "$list" || refuse "--require takes only security-critic, architecture-critic and bug-hunter"
    required=$names
  else
    [ -z "$listed" ] || refuse "--require is for recheck only: the $stage stage fixes its reviewers"
  fi
  waived=
  if [ -n "$wlisted" ]; then
    [ -n "$wlist" ] || refuse "--waived needs the reviewers it waives"
    type_list "$wlist" || refuse "--waived takes only security-critic, architecture-critic and bug-hunter"
    waived=$names
  fi

  # Before anything is written: a refusal here leaves the open pass as it is.
  last_pass "$dir"
  [ "$last" -lt 999999999 ] || refuse "no pass id is left in this session: p999999999 is taken, and an id has at most 9 digits"
  if open_pass_of "$dir"; then
    write_file "$dir/p$last/verdict" 'reason: abandoned
verdict: BLOCKED' || refuse "cannot close the pass that is still open, so no new one is opened"
  fi
  last_pass "$dir"
  k=$((last + 1))
  # shellcheck disable=SC2016 # these are jq's variables
  meta=$(HOME=/nonexistent "$jq" -cn --arg stage "$stage" --arg plan "$plan" --arg floor "$floor" \
    --arg required "$required" --arg waived "$waived" \
    '{stage: $stage, plan: $plan, floor: $floor, required: ($required | split(" ")),
      waived: ($waived | split(" "))}' 2> /dev/null) || refuse "cannot store the new pass"
  mkdir "$dir/p$k" || refuse "cannot store the new pass"
  # An empty p<k> is no pass, but it would stay for good.
  write_file "$dir/p$k/pass.json" "$meta" || { rmdir "$dir/p$k"; refuse "cannot store the new pass"; }
  printf 'pass: p%s\n' "$k"
}

command=${1:-}
[ "$#" -eq 0 ] || shift
case $command in
  capture) capture ;;
  open) open_pass "$@" ;;
  *) refuse "usage: review-verdict.sh capture | open <plan|diff|recheck> --plan <slug> [--effort xhigh] [--require t1,t2] [--waived t1,t2]" ;;
esac
