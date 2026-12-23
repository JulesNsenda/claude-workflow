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
# points here.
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
#   tally --plan <slug>   counts the final passes of a plan.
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
#                           pass: capture, close and tally skip it; open still
#                           counts it when it chooses k
#       .start-<agent_id>   the type of a reviewer that started in this pass
#       <agent_id>.<n>.json one stop: {"type","model","effort","report"} and
#                           nothing else; a value the harness did not give as a
#                           string is null. A record has this name, the id as
#                           below and <n> written as k is, or it is corrupt
#       .seq-<n>/           claimed before record <n> is made; empty
#       verdict             present once the pass is final: what close printed,
#                           or, for an abandoned pass, `reason: abandoned` then
#                           `verdict: BLOCKED`. Either way exactly one `verdict:`
#                           line, the last one; tally reads it
# <n> counts the stops of the whole pass, not of one agent: the higher number is
# the later report. A stop is lost where a .seq-<n> has no record <n>, or a
# .start-<agent_id> has no record of that agent, a record being a file named as
# above: a stop whose input jq could not parse, or a reviewer that has not
# stopped, shows as the second.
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
# REPORT RULES (close). NULs are dropped from a report first: a shell cannot
# hold one. A report is good only if
#   - it holds no `not reviewed`: lowercased, each run of bytes that are not a-z
#     read as one blank and the lines joined by a blank, it holds neither the word
#     `notreviewed` nor the words `not reviewed`. So `not-reviewed`, `**Not**
#     reviewed` and the phrase split over two lines block, and `cannot reviewed`
#     does not. A sentence break is such a run too, so `not. Reviewed` blocks, and
#     so does a finding that quotes the phrase: the price of not reading finding
#     bodies;
#   - its last non-empty line is `end — <N> finding` or `end — <N> findings`,
#     <N> one to four digits, and nothing more;
#   - when <N> is zero, some line starts `n/a —`.
# For the two line rules each line is normalised: trailing CRs dropped; every
# `*`, `_` and backtick deleted; leading blanks and list markers (`-`, `+`, `1.`,
# `1)`, each with a blank after it) dropped; blank runs squeezed and trailing
# blanks dropped; `—`, `–` and `-` read as one dash; letters compared
# case-insensitively. No finding body is read otherwise: no severity, no count of
# findings.
#
# VERDICT (close). Per required type, the latest record (highest <n>) must be a
# good report at the pass's effort floor or above, the order being low, medium,
# high, xhigh, max; a missing or unknown effort is below every floor. No report of
# that type in the pass, latest or not, may hold `not reviewed`: a re-run
# supersedes a malformed or low-effort report, never a `not reviewed`. A record
# that cannot be read or is corrupt counts as no record for the reviewer's status
# and artifacts_found; it still answers a `.start-`/`.seq-` claim (see RECORDS),
# and it blocks by its own reason line.
# A `not reviewed` in pass j of the same plan in the session, abandoned ones
# included, counts against a later pass that requires its type, unless some pass
# of the plan after j, that later pass included, names the type in `waived`. A
# lost stop in an earlier pass of the plan counts the same way and is waived the
# same way: a `.start-<agent_id>` with no record of that agent, as a `not
# reviewed` for the type it holds (for every required type, if it holds none that
# can be read); a `.seq-<n>` with no record <n>, which holds no type, as one for
# every required type. A waiver never changes a pass's own verdict: the pass that
# held the `not reviewed` or lost stop stays BLOCKED (a B in the tally); a later
# pass that names the type in `--waived` stops it counting there and can then
# PASS on its own reports.
# These block the whole pass, whatever each reviewer's status: a lost stop in
# this pass, of any type, required or not (the session spawned that reviewer into
# this pass, so its reviews are not all in, and the missing report could be a
# `not reviewed`); a pass.json or record, of this pass or of an earlier one close
# has to read, that cannot be read or is corrupt; no open pass; no jq; a state
# directory that is unsafe (see RECORDS). Corrupt: JSON that will not parse, a
# record that is not one object of one of the three types in a file named
# <agent_id>.<n>.json, or a pass.json without a known stage and floor, a slug, a
# non-empty `required` and a `waived` of reviewer types. close reads every earlier
# pass.json of the session, and the records of the earlier passes of this plan.
# A p<k> or pass.json of the session, or a record close reads, that cannot be
# read or is corrupt cannot be waived and blocks every later close that reads it;
# the way on is a new session (the carry-over starts afresh).
# `malformed` says only that a report breaks a report rule, and a re-run
# supersedes it.
#
# Output, on stdout, stored as the pass's verdict file:
#   pass: p<k>
#   stage: <stage>
#   plan: <slug>
#   floor: <effort>
#   waived: <the types this pass waives>          (only when there is one)
#   artifacts_expected: <number of required types>
#   artifacts_found: <number of them with a record>
#   checks_passed: <number of them whose status is ok>
#   checks_failed: <number of the others>
#   reviewer: <type> <status> model=<model> effort=<effort>   (one per type)
#   reason: <why>          (one per cause beyond a reviewer's own status: what
#                           blocks the whole pass, and what an earlier pass holds)
#   verdict: PASS          or   verdict: BLOCKED
# checks_passed and checks_failed count the reviewer statuses only; any `reason:`
# line blocks on its own, so `checks_failed: 0` can stand above BLOCKED.
# For a pass close judges that holds no .start-* at all one reason is: no named
# reviewer was registered in this pass: none was spawned under its registered
# name, or the Subagent hooks, or jq in them, are not running for this session.
# Where jq does not run or the pass's own pass.json cannot be read, only `pass:`,
# `reason:` and `verdict:` are printed. With no pass to judge, only `reason:` and
# `verdict:`, and nothing is stored. A verdict that cannot be stored is BLOCKED,
# and the pass stays open.
# <status> is the first that applies of: missing, not-reviewed, effort, report
# (any other report rule), ok. A model or effort is printed only if it is 1 to 80
# of A-Za-z0-9 : . _ [ ] -, else as `unknown`; report text is never printed. The
# model is reported, not judged. The verdict words are PASS and BLOCKED, nothing
# else, and only exit 0 WITH the line `verdict: PASS` is a pass: any other
# output or exit, a crash included, reads as BLOCKED.
#
# TALLY. `verdicts: P<p>/B<b>` over the final passes of the plan, those with a
# verdict file, in all sessions, by the slug alone: P where the file's last line,
# exactly and with its newline, is `verdict: PASS`, B for any other, a blank line
# after it included. Of a pass.json tally reads `plan` alone: one object holding
# a slug there, else it is corrupt. A pass with no verdict yet does not count.
# No final pass: `verdicts: none`. Where it cannot tell, `verdicts: unknown` on
# stdout, why on stderr, exit 1: a records directory that is unsafe or
# unreadable; a final pass whose pass.json or verdict cannot be read or is
# corrupt, so that its plan or its verdict is unknown; no jq where there is a
# final pass to read; HOME not absolute.
#
# OPTED IN. A session is opted in when reviews/<session_id>/wired is there: a
# regular file, no link, under the three private directories. capture writes it,
# so it says that the capture hooks have run in this session, whatever directory
# open runs in. The harness reloads hooks when .claude/settings.local.json changes
# (measured 2.1.357; other settings files are unmeasured): an opt-in added
# mid-session writes the marker at the next subagent event, and one removed, or
# `disableAllHooks` added, leaves the marker, so that
# later passes are BLOCKED. Marker there: jq is looked for and run, and a failure
# is exit 2, opted in but jq does not run. Marker absent: exit 3, not opted in (a
# project that never opted in; hooks disabled since launch; an opt-in added and no
# capture event since; no session id, in the shell or in the hook's environment,
# a borrowed one reading the same; a capture that ran and could not write the
# marker; with the SessionStart entry missing, no subagent yet), except exit 2,
# wired marker lost, where the session already holds a p<k>/pass.json. Exit 2,
# state dir unsafe, where one of the three directories exists and fails the check,
# or `wired` exists and is not a regular file. Exit 3 is the script's own answer:
# a script that is not there cannot give it (see EXIT STATUS).
#
# EXIT STATUS. capture: always 0, and it prints nothing: a SubagentStop hook that
# exits 2 keeps the subagent running, and what a SessionStart hook prints enters
# the context. open: 0 with `pass: p<k>` on stdout; 3 with `review-verdict: not
# opted in` on stderr, the ONE result that means "run as today"; 2 for anything
# else, with its own `review-verdict:` line. The opt-in check comes first, before
# the arguments. close: 0 for PASS, 1 for BLOCKED, the last line of its output
# saying which. tally: 0 with its one line, 1 for `verdicts: unknown`. close or
# tally with an argument it does not take: 2 with a `review-verdict:` line, and
# nothing is touched. The session runs `open`, `close` and `tally` by the hook's
# own path, `sh "$HOME"/.claude/skills/plan-gates/review-verdict.sh`, so a
# missing script cannot run, and the procedure treats any exit but 0 (or 3 for
# open) as blocked.
#
# This forces the verdict to come from what the harness saw. It is a check against
# drift, not a defence against intent. Not defended: a session that skips open or
# close, edits or deletes the records, writes a `wired` marker by hand, passes a
# reduced --require or a --waived the user did not give, leaves out --effort xhigh
# or removes the hook; a project or plugin agent that shadows a reviewer's name,
# one that the change under review adds included; a reviewer's false `n/a`, or one
# that prompt injection in the code under review brought about; a turn-level model
# fallback; a committed project `env` that changes HOME, PATH or
# CLAUDE_WORKFLOW_JQ, or that sets CLAUDE_CODE_SESSION_ID (unmeasured); a project
# that did not opt in; Windows without Git Bash, where the three hooks are
# unmeasured and one may be read as blocking; a Subagent event missing, or jq on
# the shell's PATH and not on the hooks' (both fail closed: every reviewer is
# missing); a marker that outlives its hooks, as after the opt-in was removed
# (fails closed: start a new session, or delete the whole reviews/<session_id>/;
# `wired` alone leaves "wired marker lost"); a new session id (/clear, a fork, a
# restart), which starts the `not reviewed` carry-over afresh, as a later pass of
# the same work under another --plan does; a resumed reviewer, whose earlier
# record hides that it is running again (re-spawn, never resume); reviewers
# spawned, or whose SubagentStart hook has not finished, while close runs, which
# it may not see (run close only after every reviewer of the pass has returned);
# a borrowed CLAUDE_CODE_SESSION_ID, which reads as not opted in where that id
# holds no marker; two processes that resume one id at once; a reviewer that
# prompt injection turns to tampering with the records (it shares HOME and the
# session id); and project settings that end in "run as today" and not in
# BLOCKED: `disableAllHooks` from launch, and an `env` that moves HOME.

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
all_types='security-critic architecture-critic bug-hunter'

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

# A pass's k or a record's n. A leading zero would be read as octal and a long
# number overflows, so neither is one.
is_number() {
  case $1 in '' | 0* | *[!0-9]* | ??????????*) return 1 ;; esac
}

# Something is at this path, a link to nothing included.
there() { [ -e "$1" ] || [ -L "$1" ]; }

# chain_safe: what exists of $state, $reviews and $dir must be a private
# directory, marked or not; a link to nothing is there, and unsafe. Stops at the
# first level that is not there; on failure $d is the unsafe level.
chain_safe() {
  for d in "$state" "$reviews" "$dir"; do
    there "$d" || return 0
    private_dir "$d" || return 1
  done
}

readable() { [ -r "$1" ] && [ -x "$1" ]; }

# last_pass SESSION_DIR [NAME]: sets $last to the highest k of its p<k> that
# holds NAME (with no NAME: that is a directory), 0 for none. By number: in glob
# order p9 comes after p10.
last_pass() {
  last=0
  for d in "$1"/p*; do
    k=${d##*/p}
    is_number "$k" || continue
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
  there "$dir/wired" || printf '' > "$dir/wired"
  find_jq || exit 0
  input=$(cat) || exit 0

  # Four lines out: a tag, the event, the agent's id, the type. A control
  # character would split a value across lines or vanish in command
  # substitution, so it is refused inside jq; `explode`, not test(), which needs
  # regex support.
  # shellcheck disable=SC2016 # nothing here is for the shell
  filter='
    def plain: type == "string" and (explode | any(. < 32) | not);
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
  chain_safe || refuse "state dir unsafe: not a private directory of this user: $d"
  if there "$dir/wired"; then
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
    diff) required=$all_types ;;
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
    # Splitting drops an empty name at the end, so it is refused here.
    case $list in ,* | *, | *,,*) refuse "--require has an empty name: one name between each comma" ;; esac
    type_list "$list" || refuse "--require takes only security-critic, architecture-critic and bug-hunter"
    required=$names
  else
    [ -z "$listed" ] || refuse "--require is for recheck only: the $stage stage fixes its reviewers"
  fi
  waived=
  if [ -n "$wlisted" ]; then
    [ -n "$wlist" ] || refuse "--waived needs the reviewers it waives"
    case $wlist in ,* | *, | *,,*) refuse "--waived has an empty name: one name between each comma" ;; esac
    type_list "$wlist" || refuse "--waived takes only security-critic, architecture-critic and bug-hunter"
    waived=$names
  fi

  # Before anything is written: a refusal here leaves the open pass as it is.
  last_pass "$dir"
  [ "$last" -lt 999999999 ] || refuse "no pass id is left in this session: p999999999 is taken, and an id has at most 9 digits"
  # shellcheck disable=SC2016 # these are jq's variables
  meta=$(HOME=/nonexistent "$jq" -cn --arg stage "$stage" --arg plan "$plan" --arg floor "$floor" \
    --arg required "$required" --arg waived "$waived" \
    '{stage: $stage, plan: $plan, floor: $floor, required: ($required | split(" ")),
      waived: ($waived | split(" "))}' 2> /dev/null) || refuse "cannot store the new pass"
  if open_pass_of "$dir"; then
    write_file "$dir/p$last/verdict" 'reason: abandoned
verdict: BLOCKED' || refuse "cannot close the pass that is still open, so no new one is opened"
  fi
  last_pass "$dir"
  k=$((last + 1))
  mkdir "$dir/p$k" || refuse "cannot store the new pass"
  # An empty p<k> is no pass, but it would stay for good.
  write_file "$dir/p$k/pass.json" "$meta" || { rmdir "$dir/p$k"; refuse "cannot store the new pass"; }
  printf 'pass: p%s\n' "$k"
}

# What close and tally ask of the stored JSON. `word` is what may be printed.
# shellcheck disable=SC2016 # nothing here is for the shell
jq_defs='
  def reviewer: . == "security-critic" or . == "architecture-critic" or . == "bug-hunter";
  def reviewers: type == "array" and all(.[]; reviewer);
  def alnum: (. >= 48 and . <= 57) or (. >= 65 and . <= 90) or (. >= 97 and . <= 122);
  def made_of(ok; most): type == "string" and (explode | length >= 1 and length <= most and all(.[]; ok));
  def slug: made_of(alnum or . == 95 or . == 45 or . == 46; 64);
  def word: if made_of(alnum or . == 58 or . == 46 or . == 95 or . == 91 or . == 93 or . == 45; 80)
    then . else "unknown" end;'

# REPORT RULES, on what judge_record's jq prints: the type, the effort, the model,
# then the report. One line out: those three, 1 where the report holds a `not
# reviewed`, and 1 where it is a good one. jq.exe ends its lines with CRLF, after
# a CR the line may have had already.
# shellcheck disable=SC2016 # these are awk's
report_rules='
  { sub(/\r+$/, "") }
  NR == 1 { kind = $0; next }
  NR == 2 { effort = $0; next }
  NR == 3 { model = $0; next }
  {
    line = tolower($0)
    words = line
    gsub(/[^a-z]+/, " ", words)
    sub(/^ /, "", words)
    sub(/ $/, "", words)
    if (words != "") all = all " " words
    gsub(/[*_`]/, "", line)
    while (sub(/^[ \t]+/, "", line) || sub(/^([-+]|[0-9]+[.)])[ \t]+/, "", line)) continue
    gsub(/[ \t]+/, " ", line)
    sub(/ $/, "", line)
    gsub(/—|–/, "-", line)
    if (line ~ /^n\/a -/) na = 1
    if (line != "") last = line
  }
  END {
    good = 0
    if (last ~ /^end - [0-9][0-9]?[0-9]?[0-9]? findings?$/) {
      split(last, part, " ")
      if (part[3] + 0 > 0 || na) good = 1
    }
    all = all " "
    print kind, effort, model, (index(all, " not reviewed ") || index(all, " notreviewed ") ? 1 : 0), good
  }'

# read_meta FILE: sets $m_stage, $m_plan, $m_floor, $m_required and $m_waived from
# a pass.json; fails when it cannot be read or is corrupt.
read_meta() {
  # -s: two values in one file, or none, are corrupt too.
  raw=$(HOME=/nonexistent "$jq" -rs "$jq_defs"'
    if length == 1 and (.[0] | type == "object"
      and (.stage | . == "plan" or . == "diff" or . == "recheck")
      and (.plan | slug)
      and (.floor | . == "high" or . == "xhigh")
      and (.required | reviewers and length > 0)
      and (.waived | reviewers))
    then .[0] | .stage, .plan, .floor, (.required | join(" ")), (.waived | join(" "))
    else error("corrupt") end' "$1" 2> /dev/null) || return 1
  raw=$(printf '%s\n' "$raw" | tr -d '\r') || return 1
  { IFS= read -r m_stage; IFS= read -r m_plan; IFS= read -r m_floor; IFS= read -r m_required; IFS= read -r m_waived; } << EOF
$raw
EOF
  [ -n "$m_required" ]
}

# read_plan FILE: tally's reading of a pass.json: sets $m_plan to the slug it
# holds, and reads nothing else of it.
read_plan() {
  # The slug is judged inside jq, as read_meta does: the CR strip below, and a
  # substitution, would make one of a plan that is none.
  raw=$(HOME=/nonexistent "$jq" -rs "$jq_defs"'
    if length == 1 and (.[0] | type == "object" and (.plan | slug))
    then .[0].plan else error("corrupt") end' "$1" 2> /dev/null) || return 1
  m_plan=$(printf '%s\n' "$raw" | tr -d '\r') || return 1
  valid_slug "$m_plan"
}

# record_name FILE: true when FILE is named <agent_id>.<n>.json (see RECORDS),
# with <n> left in $num.
record_name() {
  num=${1##*/}
  num=${num%.json}
  valid_id "${num%.*}" || return 1
  num=${num##*.}
  is_number "$num"
}

# one_record FILE...: true when one of them is there under a record's name.
one_record() {
  for f in "$@"; do
    there "$f" && record_name "$f" && return 0
  done
  return 1
}

# judge_record FILE: sets $r_type, $r_effort, $r_model, $r_notrev and $r_good;
# fails when the record cannot be read or is corrupt.
judge_record() {
  raw=$(HOME=/nonexistent "$jq" -rs "$jq_defs"'
    if length == 1 and (.[0] | type == "object" and (.type | reviewer))
    then .[0] | .type, (.effort | word), (.model | word),
      ((.report | strings) // "" | explode | map(select(. != 0)) | implode)
    else error("corrupt") end' "$1" 2> /dev/null) || return 1
  judged=$(printf '%s\n' "$raw" | awk "$report_rules") || return 1
  read -r r_type r_effort r_model r_notrev r_good << EOF
$judged
EOF
}

# against REASON: one more `reason:` line of close's, each once. Any of them
# blocks the pass.
against() {
  case "
$why" in *"
reason: $1
"*) return ;; esac
  why="${why}reason: $1
"
}

# lost_stops PASS: sets $started where the pass registered a reviewer, $unreported
# to the types of those with no record, and $unstored where a claimed number has
# no record (see RECORDS).
lost_stops() {
  at=$1
  started=
  unreported=
  unstored=
  for s in "$at"/.start-*; do
    there "$s" || continue
    started=1
    one_record "$at/${s##*/.start-}".*.json && continue
    t=$(cat "$s" 2> /dev/null)
    is_reviewer "$t" || t=$all_types
    unreported="$unreported $t"
  done
  for s in "$at"/.seq-*; do
    there "$s" || continue
    one_record "$at"/*."${s##*/.seq-}".json || unstored=1
  done
}

# carry TYPE J REASON: what p<J> holds against TYPE counts here, unless this pass
# does not require TYPE, or a pass of the plan after p<J> waived it.
carry() {
  case " $required " in *" $1 "*) ;; *) return 0 ;; esac
  for w in $waivers; do
    if [ "${w%:*}" = "$1" ] && [ "${w#*:}" -gt "$2" ]; then return 0; fi
  done
  carried="$carried $1"
  against "$3"
}

# The effort order; 0 for what is not in it.
rank() {
  case $1 in low) r=1 ;; medium) r=2 ;; high) r=3 ;; xhigh) r=4 ;; max) r=5 ;; *) r=0 ;; esac
}

# The open pass p<n>, its pass.json read: adds to $out, $why and $passed.
judge_pass() {
  plan=$m_plan
  floor=$m_floor
  required=$m_required
  waived=$m_waived
  out="$out
stage: $m_stage
plan: $plan
floor: $floor"
  [ -z "$waived" ] || out="$out
waived: $waived"

  # The waivers of this plan's passes, as <type>:<k>, and its earlier passes.
  waivers=
  earlier=
  for d in "$dir"/p*; do
    k=${d##*/p}
    { is_number "$k" && [ -d "$d" ]; } || continue
    readable "$d" || { against "p$k cannot be read"; continue; }
    there "$d/pass.json" || continue
    read_meta "$d/pass.json" || { against "p$k/pass.json cannot be read or is corrupt"; continue; }
    [ "$m_plan" = "$plan" ] || continue
    for t in $m_waived; do waivers="$waivers $t:$k"; done
    [ "$k" -eq "$n" ] || earlier="$earlier $k"
  done

  # This pass: its lost stops, then a line per record. In that order, so that a
  # stop that lands while the records are judged was seen as lost, and is not
  # missed by both.
  lost_stops "$pass"
  seen=
  for f in "$pass"/*.*.json; do
    there "$f" || continue
    if ! record_name "$f" || ! judge_record "$f"; then
      against "a record of p$n cannot be read or is corrupt"
      continue
    fi
    seen="$seen$r_type $num $r_effort $r_model $r_notrev $r_good
"
  done
  for t in $unreported; do
    against "lost stop in this pass: a $t that started has no report (it may still be running)"
  done
  [ -z "$unstored" ] || against "lost stop in this pass: a stop was not stored"
  [ -n "$started" ] || against "no named reviewer was registered in this pass: none was spawned under its registered name, or the Subagent hooks, or jq in them, are not running for this session"

  # What the earlier passes of the plan hold against this one.
  carried=
  for j in $earlier; do
    old=$dir/p$j
    # Before the records, as for this pass.
    lost_stops "$old"
    for f in "$old"/*.*.json; do
      there "$f" || continue
      { record_name "$f" && judge_record "$f"; } || { against "a record of p$j cannot be read or is corrupt"; continue; }
      [ "$r_notrev" = 0 ] || carry "$r_type" "$j" "not reviewed: $r_type in p$j of this plan, not waived since"
    done
    for t in $unreported; do
      carry "$t" "$j" "lost stop in p$j of this plan: a $t started there and has no report"
    done
    if [ -n "$unstored" ]; then
      for t in $all_types; do
        carry "$t" "$j" "lost stop in p$j of this plan: a stop was not stored, so it counts for $t"
      done
    fi
  done

  expected=0
  found=0
  rows=
  rank "$floor"
  need=$r
  for t in $required; do
    expected=$((expected + 1))
    latest=0
    effort=unknown
    model=unknown
    good=0
    notrev=
    while read -r r_type num r_effort r_model r_notrev r_good; do
      [ "$r_type" = "$t" ] || continue
      # Any report of the type, the latest or not.
      [ "$r_notrev" = 0 ] || notrev=1
      [ "$num" -gt "$latest" ] || continue
      latest=$num effort=$r_effort model=$r_model good=$r_good
    done << EOF
$seen
EOF
    case " $carried " in *" $t "*) notrev=1 ;; esac
    [ "$latest" -eq 0 ] || found=$((found + 1))
    rank "$effort"
    if [ "$latest" -eq 0 ]; then status=missing
    elif [ -n "$notrev" ]; then status=not-reviewed
    elif [ "$r" -lt "$need" ]; then status=effort
    elif [ "$good" != 1 ]; then status=report
    else status=ok passed=$((passed + 1))
    fi
    rows="$rows
reviewer: $t $status model=$model effort=$effort"
  done
  out="$out
artifacts_expected: $expected
artifacts_found: $found
checks_passed: $passed
checks_failed: $((expected - passed))$rows"
}

# A close with no pass to judge: nothing is stored.
no_pass() {
  printf 'reason: %s\nverdict: BLOCKED\n' "$1"
  exit 1
}

close_pass() {
  [ "$#" -eq 0 ] || refuse "close takes no argument"
  sid=${CLAUDE_CODE_SESSION_ID:-}
  valid_id "$sid" || no_pass "no session id, so there is no pass to judge"
  records_dir || no_pass "HOME is not an absolute path, so there is no pass to judge"
  dir=$reviews/$sid
  chain_safe || no_pass "state dir unsafe: a records directory is not a private directory of this user"
  open_pass_of "$dir" || no_pass "no open pass in this session"
  n=$last
  pass=$dir/p$n
  out="pass: p$n"
  why=
  expected=
  passed=0
  if ! find_jq; then
    against "jq does not run: none at an absolute path, or it fails"
  elif ! read_meta "$pass/pass.json"; then
    against "p$n/pass.json cannot be read or is corrupt"
  else
    judge_pass
  fi
  # A pass.json requires at least one type, so this is never 0 of 0.
  verdict=BLOCKED
  if [ -z "$why" ] && [ "$passed" = "$expected" ]; then verdict=PASS; fi
  # Stored before it is printed: a PASS that tally would not count is not said.
  if ! write_file "$pass/verdict" "$out
${why}verdict: $verdict"; then
    verdict=BLOCKED
    against "cannot store the verdict, so the pass stays open"
  fi
  printf '%s\n%sverdict: %s\n' "$out" "$why" "$verdict"
  [ "$verdict" = PASS ]
}

# tally cannot tell: its own line for the ledger, and why.
unknown() {
  printf 'review-verdict: %s\n' "$1" >&2
  echo 'verdicts: unknown'
  exit 1
}

tally() {
  { [ "$#" -eq 2 ] && [ "$1" = --plan ] && valid_slug "$2"; } \
    || refuse "tally takes --plan <slug>: 1 to 64 letters, digits, ., _ or -"
  slug=$2
  records_dir || unknown "HOME is not an absolute path"
  find_jq || jq=
  for d in "$state" "$reviews"; do
    there "$d" || break
    { private_dir "$d" && readable "$d"; } || unknown "a records directory is unsafe or unreadable"
  done
  p=0
  b=0
  for session in "$reviews"/*; do
    [ -d "$session" ] || [ -L "$session" ] || continue
    { private_dir "$session" && readable "$session"; } || unknown "a session's records are unsafe or unreadable"
    for d in "$session"/p*; do
      k=${d##*/p}
      { is_number "$k" && [ -d "$d" ]; } || continue
      readable "$d" || unknown "a pass cannot be read"
      { there "$d/verdict" && there "$d/pass.json"; } || continue
      [ -n "$jq" ] || unknown "jq does not run, so a pass.json cannot be read"
      read_plan "$d/pass.json" || unknown "a pass.json cannot be read or is corrupt"
      [ "$m_plan" = "$slug" ] || continue
      # The x keeps the newlines a substitution would drop: nothing may follow
      # the verdict's line. A substitution drops NULs too, and bash says so, so
      # each is read as a byte that is in no verdict.
      text=$(tr '\000' '\001' 2> /dev/null < "$d/verdict" && echo x) || unknown "a verdict file cannot be read"
      case $text in
        'verdict: PASS
x' | *"
verdict: PASS
x") p=$((p + 1)) ;;
        *) b=$((b + 1)) ;;
      esac
    done
  done
  if [ "$((p + b))" -eq 0 ]; then
    echo 'verdicts: none'
  else
    printf 'verdicts: P%s/B%s\n' "$p" "$b"
  fi
}

command=${1:-}
[ "$#" -eq 0 ] || shift
case $command in
  capture) capture ;;
  open) open_pass "$@" ;;
  close) close_pass "$@" ;;
  tally) tally "$@" ;;
  *) refuse "usage: review-verdict.sh capture | open <plan|diff|recheck> --plan <slug> [--effort xhigh] [--require t1,t2] [--waived t1,t2] | close | tally --plan <slug>" ;;
esac
