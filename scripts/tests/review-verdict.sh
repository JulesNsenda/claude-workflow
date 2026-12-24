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
# it (so CI skips those), and those that need a file or directory closed to its
# user are skipped for root, which reads it anyway.
#
# The tally-ledger-* cases also run scripts/run-stats.sh, the reader of what
# tally prints.
#
# The optin-* cases run the block of guide/install.md under "Opt a project into
# the verdict", as shipped, in scratch repos (git 2.31 or later), so read it too
# before running a tree you do not trust. INSTALL_MD=<file> reads another copy.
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
#   M14 a long number taken, or the cap one short                 open-pass-ten-digits,
#                                                                 -nine-digits
#   M15 pass 0, that is none, written to                          pass-zero-*
#   M16 a directory's type or mode not asked for: a link or a     dir-link-*,
#       file taken                                                open-dir-file-*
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
#   M59 --plan not checked, or its length, or the cap one short   open-plan-slug-*
#   M60 `.` not allowed in a slug                                 open-plan-slug-dot
#   M61 an unknown argument or a missing value accepted           open-unknown-argument, open-no-value
#   M62 the arguments checked before the opt-in                   open-not-opted-in-bad-args
#   M63 no session id refused, not "not opted in"                 open-not-opted-in-no-session
#   M64 the session id not checked, or its cap one short          open-session-bad, -long, -64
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
#   M130 an empty name in --require accepted                      open-recheck-trailing, -gap
#   M131 ... or in --waived                                       open-waived-trailing, -gap
#   M132 pass.json computed after the open pass is abandoned      open-meta-fails
#   M133 the arguments checked after the abandon                  open-no-stage
#   M134 no `set -f` in type_list                                 open-recheck-glob, -waived-glob
#   M135 jq's stderr at pass.json not discarded                   open-jq-noise
#   M136 a recheck of one type refused                            open-recheck-one
#   M138 --waived dropped outside the plan stage                  open-waived-diff, -recheck
#   M139 the marker written at SessionStart only                  capture-marker-subagent-*
#   close: the pass it judges
#   M140 an argument taken                                        close-argument
#   M141 the session id not checked                               close-session-*
#   M142 HOME not checked                                         close-home-*
#   M143 the directories not checked                              close-dir-*
#   M145 a final pass judged again                                close-final-pass
#   pass.json
#   M146 one that cannot be read or is corrupt judged             close-meta-*
#   M147 two values taken                                         close-meta-two
#   M148 `required` empty: a PASS of nothing                      close-meta-required-empty
#   M149 a `required` or `waived` name not checked                close-meta-*-unknown
#   M150 the floor not checked                                    close-meta-floor*
#   M151 the slug not checked                                     close-meta-plan
#   M152 the stage not checked                                    close-meta-stage
#   M153 jq not asked for                                         close-no-jq
#   M217 a jq that says nothing read as a pass.json               close-meta-jq-silent
#   M218 the output of a jq that failed taken                     close-meta-jq-fails
#   records
#   M154 the type not checked                                     close-record-type
#   M155 two values taken                                         close-record-two
#   M156 a jq failure ignored                                     close-record-not-json,
#                                                                 close-carry-corrupt-record
#   M157 the file's number not checked                            close-record-name
#   M158 a link to nothing skipped, this pass or an earlier one   close-record-unreadable,
#                                                                 close-carry-unreadable-record
#   M219 awk's status ignored                                     close-awk-fails
#   the effort and the model
#   M159 effort not compared                                      close-effort-medium, -low
#   M160 a missing or unknown effort ranked high                  close-effort-missing, -unknown
#   M161 `max` under the floor, or an xhigh floor read as high    close-effort-max, close-floor-high
#   M162 model or effort printed unchecked                        close-model-*
#   M163 the word's length, one over or one short                 close-model-81, -80
#   the report rules
#   M164 the latest report not by number                          close-latest-by-number
#   M165 `not reviewed` looked for in the latest only             close-not-reviewed-rerun
#   M166 non-letters kept for `not reviewed`                      close-nr-*
#   M167 case not folded                                          close-nr-capitals
#   M168 `not reviewed` looked for line by line                   close-nr-two-lines
#   M169 the end line not the last, or with more around it        close-end-not-last, -more,
#        or without its `s?`                                      -before, -singular
#   M170 N over four digits                                       close-end-five-digits
#   M171 zero findings without `n/a`                              close-zero-no-na, -padded
#   M172 `n/a` in mid-line, or with no dash                       close-zero-na-midline, -no-dash
#   M173 one step of the normalisation dropped or widened         close-end-*
#   M174 the report rules not applied                             close-end-more, -null
#   M175 a missing reviewer passes                                close-type-missing
#   lost stops and reasons
#   M176 a registration with no record, in this pass, ignored     close-lost-start*
#   M177 a claim with no record, in this pass, ignored            close-lost-seq
#   M178 no by-cause line                                         close-no-reports
#   M220 one reason printed twice                                 close-reason-once
#   earlier passes
#   M179 not read                                                 close-carry, -abandoned
#   M180 another plan's read                                      close-carry-other-plan
#   M181 `waived` not honoured                                    close-waived*
#   M182 only this pass's waiver honoured                         close-waived-before
#   M183 a waiver covers its own pass, later ones, or any type    close-waived-own, -later,
#                                                                 -other-type
#   M184 another plan's waiver honoured                           close-waived-other-plan
#   M185 a type this pass does not require carried                close-carry-not-required
#   M186 a lost stop of an earlier pass not carried               close-carry-start, -seq
#   M187 a registration that names no type counts for none        close-carry-start-unknown
#   M188 a corrupt record skipped                                 close-carry-corrupt-record
#   M189 a corrupt pass.json skipped                              close-carry-corrupt-meta
#   M190 a pass that cannot be read skipped (not as root)         close-carry-unreadable-pass
#   M191 a carry-over not in the status; `waived:` printed empty  close-carry, close-all-pass
#   M214 the open pass read again as an earlier one               close-carry-first
#   M215 an empty p<k> read                                       close-not-passes
#   M216 a file read as a pass                                    close-not-passes
#   the verdict
#   M192 not stored                                               close-all-pass
#   M193 PASS although it cannot be stored                        close-store-fails
#   M194 printed before it is stored                              close-crash
#   M195 BLOCKED exits 0, or a reason does not block              close-mix, close-lost-start
#   M196 jq run with the real HOME                                close-jq-home
#   M197 jq's stderr not discarded                                close-jq-noise
#   M198 jq's CR not stripped from pass.json                      close-jq-crlf, tally-jq-crlf
#   tally
#   M200 the arguments not checked                                tally-args
#   M201 a pass with no verdict counted                           tally-open-pass-only
#   M202 other plans counted                                      tally-counts
#   M203 one session counted                                      tally-counts
#   M204 P for any line that says PASS                            tally-last-line
#   M205 HOME not checked                                         tally-home-*
#   M206 claude-workflow/ and reviews/ not checked                tally-dir-*
#   M207 a session's directory not checked                        tally-dir-*-session,
#                                                                 tally-session-dangling
#   M208 a corrupt pass.json skipped                              tally-corrupt*
#   M209 an unreadable verdict counted                            tally-verdict-unreadable
#   M210 a verdict that is a link to nothing taken as none        tally-verdict-unreadable
#   M211 a missing jq not said, or needed with nothing to read    tally-no-jq*
#   M212 what cannot be read not said (not as root)               tally-dir-unreadable-*,
#                                                                 tally-pass-unreadable
#   M213 no `verdicts: none`                                      tally-no-records
#   M221 a p<k> without pass.json read                            tally-not-passes
#   M222 a file in reviews/ taken for a session                   tally-not-passes
#   M223 a file read as a pass                                    tally-not-passes
#   what lands while close runs
#   M224 this pass's lost stops looked for after its records      close-race-stop
#   M225 ... an earlier pass's                                    close-race-stop-earlier
#   the words and the status
#   M226 non-letters deleted for `not reviewed`, not read as      close-nr-cannot*
#        one blank
#   M227 `not reviewed` matched inside a word, before or after    close-nr-cannot-joined,
#                                                                 -longer-word*
#   M228 lines joined with no blank                               close-nr-next-line
#   M229 the report rules asked before `not reviewed`             close-order-report-not-reviewed
#   M230 the effort asked before `not reviewed`                   close-order-effort-not-reviewed
#   M231 the report rules asked before the effort                 close-order-effort-report
#   M232 the report rules applied to every report of the type,    close-superseded-report
#        not the latest alone
#   M233 ... the effort floor                                     close-superseded-effort
#   M234 one trailing CR dropped only                             close-end-crlf-jq-crlf
#   M235 a report's NULs kept                                     close-report-nul
#   records and their names
#   M236 one lost registration line for every type                close-lost-start*
#   M237 an earlier pass's record name not checked                close-carry-record-name
#   M238 the id in a record's name not checked                    close-record-name-id
#   M239 any file taken for the record of a registration, or of   close-lost-start-name,
#        a claim                                                  close-lost-seq-name
#   M240 a p<k> with no good number read by close                 close-not-passes
#   what tally reads
#   M241 all of a pass.json asked for                             tally-plan-only
#   M242 any `plan` taken, or two values                          tally-corrupt-slug, -number,
#                                                                 -two
#   M243 the plan of a jq that failed taken                       tally-jq-fails
#   M244 a narrower slug than open's                              tally-slug-64, -dot
#   M245 a verdict's trailing newlines dropped                    tally-last-line
#   M246 tally's slug judged only after the shell has had it      tally-corrupt-cr, -newline, -nul
#   M247 a verdict's NULs dropped                                 tally-verdict-nul
#   M248 a line's trailing blank kept for `not reviewed`          close-nr-line-end
#   M249 a line with no word joined by its blank                  close-nr-blank-line
#   M250 no blank after the report's last word                    close-nr-at-end
#   M251 a verdict's line with no newline counted                 tally-last-line
#   M252 a waiver hides what close cannot read of an earlier      close-carry-corrupt-meta-waived,
#        pass (the unreadable pass: not as root)                  -record-waived,
#                                                                 close-carry-unreadable-pass-waived
#   M253 a blank line after a longer file's verdict dropped       tally-last-line
#   M254 a longer file's verdict line with no newline counted     tally-last-line
#   M255 an earlier pass's unstored stop not counted for          close-carry-seq-required-later
#        bug-hunter
#   M256 a pass.json that is a link to nothing skipped, by close  close-carry-dangling-meta,
#        or by tally                                              tally-meta-dangling
#   M257 a records directory that is a link to nothing taken      close-dir-dangling-*,
#        for none, by close or by tally                           tally-dir-dangling-*
#   M258 tally's counts written as scripts/run-stats.sh does      tally-ledger-count
#        not read them (P1-B0)
# Of the opt-in block in guide/install.md, not of the script:
#   M259 the block gone, or its `p=` line changed                 optin-block
#   M260 a new settings file not written                          optin-fresh, optin-fresh-*
#   M261 an event left out of the merge                           optin-merge-<event>
#   M262 the merge replaces the project's entries of an event     optin-kept
#   M263 ... or the project's other keys                          optin-kept
#   M264 the entry appended without removing the old one          optin-rerun
#   M265 the exclude line not written                             optin-fresh, optin-exclude
#   M266 the newline guard on info/exclude removed                optin-exclude
#   M267 the exclude line appended without looking                optin-rerun
#   M268 the temp file not from mktemp (umask mode)               optin-mode
#   M269 a failed merge's temp file left, or (msg) unsaid         optin-unparseable
#   M270 the empty-result guard removed                           optin-empty
#   M271 a dangling link written through                          optin-dangling
#   M272 (msg) no warning that hooks are disabled                 optin-warn-disabled,
#                                                                 optin-disabled-project
#   M273 the guard on $p removed                                  optin-no-dir, optin-blank
#   M274 the exclude line without the path from the top           optin-prefix
#   M275 ... or without its leading slash                         optin-fresh, optin-exclude, optin-rerun, optin-prefix
#   M276 (msg) a tracked settings file not refused                optin-tracked
#   M277 ... or one refused without asking whether it is tracked  optin-quiet
#   M278 (msg) no warning for env in settings.local.json          optin-env-<name>
#   M279 settings.json not looked at                              optin-env-project,
#                                                                 optin-disabled-project
#   M280 a name dropped from the env warning                      optin-env-<name>
#   M281 every env name warned                                    optin-quiet
#   M282 the merged file written through a link                   optin-link-replaced, optin-mode
#   M283 the tracked file refused only once it is merged          optin-tracked
#   M284 the exclude line's prefix not escaped, or not all of it  optin-glob
#   M285 the exclude line written with echo                       optin-glob
#   M286 (msg) no warning that git still does not ignore the file optin-not-ignored
#   M287 git's error shown outside a work tree                    optin-no-git
#   M288 (msg) no note outside a work tree                        optin-no-git
#   M289 disableAllHooks read from settings.local.json only       optin-disabled-project
#   M290 (msg) an empty file's refusal gives no reason            optin-empty-why
# No mutant above fails for: LC_ALL=C in the script (the locales that widen
# [A-Za-z] are not on a CI runner). M16's half for links cannot fail on Linux,
# where a link is lrwxrwxrwx and what refuses M17's and M18's modes refuses it
# too. Nor for the shell's own slug check in read_plan, to which jq's leaves
# nothing to refuse. On CI, which does not run as root, M19 has no case; as
# root, M190 and M212 have none, nor has M252 for the unreadable pass.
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
unset CDPATH CLAUDE_WORKFLOW_JQ CLAUDE_CODE_SESSION_ID XDG_STATE_HOME XDG_CONFIG_HOME
# Nor may the optin-* cases' git see the caller's repository or configuration: a
# hook's GIT_DIR would send their exclude line there. git 2.31, which the block
# needs, does not know GIT_CONFIG_GLOBAL, so their git also runs with the scratch
# HOME, and XDG_CONFIG_HOME is dropped here.
command -v git >/dev/null || { echo "review-verdict fixtures: needs git, which the opt-in block runs" >&2; exit 2; }
for v in ${!GIT_@}; do unset "$v"; done
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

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
# open_, close_, tally_ ARG...: that command, in $cwd.
cwd="$F/cwd"
open_() { run "$cwd" '' "$installed" open "$@"; }
close_() { run "$cwd" '' "$installed" close "$@"; }
tally_() { run "$cwd" '' "$installed" tally "$@"; }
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
# A directory a case has closed to the user is listed and not entered.
snapshot() { (cd "$F" && find . ! -path ./err 2>/dev/null | LC_ALL=C sort); }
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
# Every capture event marks, with jq there too: no pass is needed.
rm -rf "${home:?}/.local"; capture "$begun"; marked capture-marker-subagent-start
rm -rf "${home:?}/.local"; capture "$recorded"; marked capture-marker-subagent-stop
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
# level_dir LEVEL: sets $d to that level of the records chain.
level_dir() {
  case $1 in
    workflow) d=${state%/*} ;;
    reviews) d=$state ;;
    session) d=$state/$SID ;;
  esac
}
with=()
for level in workflow reviews session; do
  level_dir "$level"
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
private dir-file-session
for level in workflow reviews; do
  level_dir "$level"
  rm -rf "${home:?}/.local"; mkdir -p "${d%/*}"; : > "$d"; private "dir-file-$level"
done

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
tools='cat mktemp mkdir mv ls tr awk'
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
reset; open_ diff --plan demo --waived architecture-critic
meta open-waived-diff p1 '{"floor":"high","plan":"demo","required":["security-critic","architecture-critic","bug-hunter"],"stage":"diff","waived":["architecture-critic"]}'
reset; open_ recheck --plan demo --require bug-hunter --waived security-critic
meta open-waived-recheck p1 '{"floor":"high","plan":"demo","required":["bug-hunter"],"stage":"recheck","waived":["security-critic"]}'
reset; open_ recheck --plan demo --require architecture-critic
meta open-recheck-one p1 '{"floor":"high","plan":"demo","required":["architecture-critic"],"stage":"recheck","waived":[]}'
slug64=$(printf 's%.0s' {1..64})
reset; open_ plan --plan "$slug64"
meta open-plan-slug-64 p1 "{\"floor\":\"high\",\"plan\":\"$slug64\",\"stage\":\"plan\",$two,\"waived\":[]}"
rm -rf "${home:?}/.local"; mark "$ok64"; sid=$ok64; open_ plan --plan demo; opened open-session-64 p1
sid=$SID
# A jq that says something on stderr while it answers.
stub "$F/noisyjq" "echo noise >&2
exec \"$(command -v jq)\" \"\$@\""
reset; with=(CLAUDE_WORKFLOW_JQ="$F/noisyjq"); open_ plan --plan demo; opened open-jq-noise p1
with=()
reset; open_ plan --plan demo --effort xhigh
meta open-effort-xhigh p1 "{\"floor\":\"xhigh\",\"plan\":\"demo\",\"stage\":\"plan\",$two,\"waived\":[]}"
reset; open_ plan --plan 2026-01-01-demo_x.v2
meta open-plan-slug-dot p1 "{\"floor\":\"high\",\"plan\":\"2026-01-01-demo_x.v2\",\"stage\":\"plan\",$two,\"waived\":[]}"

# With a pass open: a refusal leaves it as it is.
passes p1
refuses open-no-stage 'open needs a stage'
refuses open-unknown-stage 'unknown stage: the stages are plan, diff and recheck' final --plan demo
for e in max high medium low '' XHIGH; do
  refuses "open-effort-refused '$e'" '--effort takes xhigh' plan --plan demo --effort "$e"
done
refuses open-recheck-no-require 'recheck needs --require' recheck --plan demo
refuses open-recheck-empty 'recheck needs --require' recheck --plan demo --require ''
refuses open-recheck-gap '--require has an empty name' recheck --plan demo --require ,bug-hunter
refuses open-recheck-trailing '--require has an empty name' recheck --plan demo --require bug-hunter,
refuses open-recheck-double '--require has an empty name' recheck --plan demo --require bug-hunter,,security-critic
refuses open-waived-gap '--waived has an empty name' plan --plan demo --waived ,bug-hunter
refuses open-waived-trailing '--waived has an empty name' plan --plan demo --waived bug-hunter,
refuses open-waived-double '--waived has an empty name' plan --plan demo --waived bug-hunter,,security-critic
# A `*` that the cwd would expand to a reviewer's name.
mkdir -p "$F/glob" && : > "$F/glob/bug-hunter"
cwd="$F/glob"
refuses open-recheck-glob '--require takes only security-critic' recheck --plan demo --require '*'
refuses open-waived-glob '--waived takes only security-critic' plan --plan demo --waived '*'
cwd="$F/cwd"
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
passes p1000000000; open_ plan --plan demo; opened open-pass-ten-digits p1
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

# The documented way out after the opt-in is removed: the whole session's records.
reset; open_ plan --plan demo
rm -rf "${state:?}/${SID:?}"; not_opted open-unopt-step

# --- close
clean='model: sonnet
n/a — test stand-in, read nothing
end — 0 findings'
# review AID TYPE [REPORT [EFFORT]]: that reviewer's start and stop, captured from
# the recorded inputs.
review() {
  capture "$(start_of "$1" "$2")"
  capture "$(variant '.agent_id = $i | .agent_type = $t | .last_assistant_message = $r | .effort.level = $e' \
    --arg i "$1" --arg t "$2" --arg r "${3-$clean}" --arg e "${4-high}")"
}
# opening ARG...: a marked session with no records but the pass `open ARG...` makes.
opening() { with=(); sid=$SID; reset; open_ "$@"; }
two() { review a1 security-critic; review a2 architecture-critic; }
planned() { opening plan --plan demo; two; }
# record NAME TEXT: a file of p1, written as capture does not.
record() { printf '%s' "$2" > "$state/$SID/p1/$1"; }
# line TEXT: the last output holds exactly that line.
line() { printf '%s\n' "$out" | grep -qxF -- "$1"; }
# judged NAME VERDICT LINE...: close exits as VERDICT says, silently on stderr,
# its last line is that verdict and no other is, it holds each LINE, and what it
# printed is what the pass keeps. A LINE that starts with `!` must be the start of
# no line.
judged() {
  local n=$1 v=$2 want=1 l k bad=
  shift 2
  [ "$v" != PASS ] || want=0
  close_
  [ "$rc" -eq "$want" ] || bad="exit $rc, want $want"
  [ -z "$err" ] || bad="stderr"
  [ "$(printf '%s\n' "$out" | tail -n 1)" = "verdict: $v" ] || bad="want last line verdict: $v"
  [ "$(printf '%s\n' "$out" | grep -c '^verdict:')" -eq 1 ] || bad="want one verdict line"
  for l in "$@"; do
    case $l in
      '!'*) if printf '%s\n' "$out" | grep -q "^${l#!}"; then bad="a line starts '${l#!}'"; fi ;;
      *) line "$l" || bad="no line '$l'" ;;
    esac
  done
  k=$(printf '%s\n' "$out" | sed -n 's/^pass: //p')
  if [ -n "$k" ] && [ "$(cat "$state/$SID/$k/verdict" 2>/dev/null)" != "$out" ]; then bad="the stored verdict differs"; fi
  if [ -z "$bad" ]; then ok "$n"; else ko "$n" "$bad; exit $rc: $out $err"; fi
}
# exactly NAME EXIT TEXT: close printed TEXT and nothing else, and p1 keeps it.
exactly() {
  close_
  if [ "$rc" -eq "$2" ] && [ -z "$err" ] && [ "$out" = "$3" ] && [ "$(cat "$state/$SID/p1/verdict" 2>/dev/null)" = "$3" ]; then ok "$1"
  else ko "$1" "want exit $2 and [$3], stored too, got exit $rc: $out $err"; fi
}
# said NAME TEXT: exit 1 with exactly TEXT on stdout, and nothing written.
said() {
  local before; before=$(snapshot)
  close_
  if [ "$rc" -eq 1 ] && [ "$out" = "$2" ] && [ -z "$err" ] && [ "$(snapshot)" = "$before" ]; then ok "$1"
  else ko "$1" "want exit 1 and [$2], nothing written, got exit $rc: $out $err"; fi
}
nothing='reason: no open pass in this session
verdict: BLOCKED'
registered_none='reason: no named reviewer was registered in this pass: none was spawned under its registered name, or the Subagent hooks, or jq in them, are not running for this session'

# The whole output: all pass, from the recorded report.
opening diff --plan demo
capture "$begun"; capture "$recorded"; review a2 architecture-critic; review a3 bug-hunter
want='pass: p1
stage: diff
plan: demo
floor: high
artifacts_expected: 3
artifacts_found: 3
checks_passed: 3
checks_failed: 0
reviewer: security-critic ok model=claude-sonnet-5-6 effort=high
reviewer: architecture-critic ok model=claude-sonnet-5-6 effort=high
reviewer: bug-hunter ok model=claude-sonnet-5-6 effort=high
verdict: PASS'
exactly close-all-pass 0 "$want"
# The pass is final now.
said close-final-pass "$nothing"
if [ "$(cat "$state/$SID/p1/verdict")" = "$want" ]; then ok close-final-kept
else ko close-final-kept "the verdict file changed"; fi
reset; said close-no-pass "$nothing"
rm -rf "${home:?}/.local"; said close-no-records "$nothing"

# No report at all: every reviewer missing, and why is said.
opening diff --plan demo
exactly close-no-reports 1 "pass: p1
stage: diff
plan: demo
floor: high
artifacts_expected: 3
artifacts_found: 0
checks_passed: 0
checks_failed: 3
reviewer: security-critic missing model=unknown effort=unknown
reviewer: architecture-critic missing model=unknown effort=unknown
reviewer: bug-hunter missing model=unknown effort=unknown
$registered_none
verdict: BLOCKED"
opening diff --plan demo; two
judged close-type-missing BLOCKED 'artifacts_expected: 3' 'artifacts_found: 2' 'checks_passed: 2' 'checks_failed: 1' \
  'reviewer: bug-hunter missing model=unknown effort=unknown' '!reason:'
opening diff --plan demo
review a1 security-critic; review a2 architecture-critic "$clean" medium; review a3 bug-hunter 'no end line'
judged close-mix BLOCKED 'artifacts_found: 3' 'checks_passed: 1' 'checks_failed: 2' \
  'reviewer: security-critic ok model=claude-sonnet-5-6 effort=high' \
  'reviewer: architecture-critic effort model=claude-sonnet-5-6 effort=medium' \
  'reviewer: bug-hunter report model=claude-sonnet-5-6 effort=high'
opening recheck --plan demo --require bug-hunter; review a3 bug-hunter
judged close-recheck PASS 'stage: recheck' 'artifacts_expected: 1' 'checks_passed: 1' '!waived:'

# One report in an otherwise good plan pass: its status, and so the verdict.
# rule NAME STATUS REPORT [EFFORT]
rule() {
  local v=BLOCKED
  [ "$2" != ok ] || v=PASS
  opening plan --plan demo; review a1 security-critic "$3" "${4-high}"; review a2 architecture-critic
  judged "$1" "$v" "reviewer: security-critic $2 model=claude-sonnet-5-6 effort=${4-high}" '!reason:'
}
rule close-end-singular ok 'end — 1 finding'
rule close-end-four-digits ok 'end — 9999 findings'
rule close-end-hyphen ok 'end - 1 finding'
rule close-end-en-dash ok 'end – 1 finding'
rule close-end-bold ok '**end — 2 findings**'
rule close-end-code ok '`end — 2 findings`'
rule close-end-underscores ok '__end — 2 findings__'
rule close-end-bullet ok '- end — 2 findings'
rule close-end-plus ok '+ end — 2 findings'
rule close-end-star ok '* end — 2 findings'
rule close-end-numbered ok '1. end — 2 findings'
rule close-end-paren ok '12) end — 2 findings'
rule close-end-nested ok '  - 1. end — 2 findings'
rule close-end-blanks ok "$(printf '   end \t—   2  \t findings  ')"
rule close-end-capitals ok 'END — 2 Findings'
rule close-end-crlf ok "$(printf 'text\r\nend — 2 findings\r')"
rule close-end-blank-lines ok "$(printf 'end — 2 findings\n\n  \n**\n')"
rule close-end-not-last report "$(printf 'end — 2 findings\nthanks')"
rule close-end-more report 'end — 2 findings.'
rule close-end-before report 'append — 2 findings'
rule close-end-five-digits report 'end — 10000 findings'
rule close-end-no-number report 'end — findings'
rule close-end-no-dash report 'end 2 findings'
rule close-end-two-dashes report 'end -- 2 findings'
rule close-end-word report 'end — two findings'
rule close-end-marker-no-blank report '-end — 2 findings'
rule close-end-heading report '## end — 2 findings'
rule close-end-empty report ''
rule close-zero-no-na report 'end — 0 findings'
rule close-zero-padded report 'end — 0000 findings'
rule close-zero-na ok "$(printf 'n/a — nothing to read\nend — 0 findings')"
rule close-zero-na-marked ok "$(printf -- '- **N/A** - nothing\nend — 0 findings')"
rule close-zero-na-midline report "$(printf 'it is n/a — here\nend — 0 findings')"
rule close-zero-na-no-dash report "$(printf 'n/a here\nend — 0 findings')"
tail1=$'\nend — 1 finding'
rule close-nr-plain not-reviewed "not reviewed — the diff$tail1"
rule close-nr-capitals not-reviewed "NOT REVIEWED: the diff$tail1"
rule close-nr-bold not-reviewed "**not** reviewed$tail1"
rule close-nr-underscore not-reviewed "\`not_reviewed\`$tail1"
rule close-nr-hyphen not-reviewed "not-reviewed$tail1"
rule close-nr-joined not-reviewed "notreviewed$tail1"
rule close-nr-two-lines not-reviewed "$(printf 'the rest was not\n- reviewed')$tail1"
rule close-nr-quoted not-reviewed "the script blocks a \"not reviewed\" line$tail1"
rule close-nr-other-words ok "not yet reviewed$tail1"
rule close-nr-next-line not-reviewed "$(printf 'the diff\nnot reviewed')$tail1"
# A sentence break is no letter either.
rule close-nr-sentence not-reviewed "it was not. Reviewed all of it$tail1"
rule close-nr-cannot ok "I cannot. Reviewed all files.$tail1"
rule close-nr-cannot-joined ok "cannot reviewed$tail1"
rule close-nr-cannot-split ok "$(printf 'I cannot\nreviewed it')$tail1"
rule close-nr-longer-word ok "not reviewedness$tail1"
rule close-nr-longer-word-joined ok "cannotreviewed, notreviewedness$tail1"
# The words of a line's end, across a line with none, and at the report's end.
rule close-nr-line-end not-reviewed "$(printf 'it was not.\nReviewed it')$tail1"
rule close-nr-blank-line not-reviewed "$(printf 'not\n\nreviewed')$tail1"
rule close-nr-at-end not-reviewed 'the diff was not reviewed'
# The first status that applies: not-reviewed, then effort, then report.
rule close-order-report-not-reviewed not-reviewed $'not reviewed — x\nend — 0 findings'
rule close-order-effort-not-reviewed not-reviewed "not reviewed — x$tail1" low
rule close-order-effort-report effort 'no end line' low
# A report the harness gave as no string is stored as null.
opening plan --plan demo; review a2 architecture-critic
capture "$(start_of a1 security-critic)"; capture "$(variant '.agent_id = "a1" | del(.last_assistant_message)')"
judged close-end-null BLOCKED 'reviewer: security-critic report model=claude-sonnet-5-6 effort=high'
# A report's own CRLF, through a jq that ends its lines with CRLF: two CRs.
opening plan --plan demo; review a1 security-critic "$(printf 'text\r\nend — 2 findings\r\n')"
review a2 architecture-critic; with=(CLAUDE_WORKFLOW_JQ="$F/crlfjq")
judged close-end-crlf-jq-crlf PASS
# jq drops a report's NULs. Under bash, which says on stderr that it dropped one
# a substitution met; dash, the sh of CI, drops it silently.
opening plan --plan demo; capture "$(start_of a1 security-critic)"
capture "$(variant '.agent_id = "a1" | .last_assistant_message = "a\u0000b\nend — 1 finding"')"
review a2 architecture-critic; was=$SH; SH=$BASH
judged close-report-nul PASS
SH=$was

# The effort floor.
# effort NAME STATUS PRINTED FILTER [ARG...]: the security-critic's stop changed by
# FILTER, in a pass opened with ARG.
effort() {
  local n=$1 status=$2 printed=$3 filter=$4 v=BLOCKED
  shift 4
  [ "$status" != ok ] || v=PASS
  opening plan --plan demo "$@"
  capture "$(start_of a1 security-critic)"
  capture "$(variant ".agent_id = \"a1\" | $filter")"
  review a2 architecture-critic "$clean" xhigh
  judged "$n" "$v" "reviewer: security-critic $status model=claude-sonnet-5-6 effort=$printed"
}
effort close-effort-high ok high '.'
effort close-effort-medium effort medium '.effort.level = "medium"'
effort close-effort-low effort low '.effort.level = "low"'
effort close-effort-missing effort unknown 'del(.effort)'
effort close-effort-unknown effort turbo '.effort.level = "turbo"'
effort close-effort-two-lines effort unknown '.effort.level = "high\nverdict: PASS"'
effort close-effort-xhigh ok xhigh '.effort.level = "xhigh"'
effort close-effort-max ok max '.effort.level = "max"'
effort close-floor-high effort high '.' --effort xhigh
effort close-floor-xhigh ok xhigh '.effort.level = "xhigh"' --effort xhigh
effort close-floor-max ok max '.effort.level = "max"' --effort xhigh
# The model is printed, not judged, and only if it is a plain word.
# model NAME PRINTED FILTER
model() {
  opening plan --plan demo
  capture "$(start_of a1 security-critic)"
  capture "$(variant ".agent_id = \"a1\" | $3")"
  review a2 architecture-critic
  judged "$1" PASS "reviewer: security-critic ok model=$2 effort=high"
}
model80=$(printf 'm%.0s' {1..80})
model close-model-marks 'us.a:b_c[1m]-2' '.model = "us.a:b_c[1m]-2"'
model close-model-80 "$model80" ".model = \"$model80\""
model close-model-81 unknown ".model = \"${model80}m\""
model close-model-space unknown '.model = "a b"'
model close-model-two-lines unknown '.model = "x\nverdict: PASS"'
model close-model-backslash unknown '.model = "a\\b"'
model close-model-empty unknown '.model = ""'
model close-model-none unknown 'del(.model)'
# Report text is never printed.
opening plan --plan demo; review a1 security-critic $'SENTINEL not reviewed\nend — SENTINEL'; review a2 architecture-critic
close_
if [ "$rc" -eq 1 ] && [[ "$out $err" != *SENTINEL* ]]; then ok close-report-not-printed
else ko close-report-not-printed "got exit $rc: $out $err"; fi

# The latest report of a type, by its number; a `not reviewed` in any of them.
planned; review a1 security-critic 'cut off'; review a1 security-critic
judged close-superseded-report PASS 'artifacts_found: 2'
planned; review a3 security-critic "$clean" low; review a4 security-critic
judged close-superseded-effort PASS
planned; review a3 security-critic 'cut off'
judged close-latest-report BLOCKED 'reviewer: security-critic report model=claude-sonnet-5-6 effort=high'
planned; review a3 security-critic "not reviewed$tail1"; review a3 security-critic
judged close-not-reviewed-rerun BLOCKED 'reviewer: security-critic not-reviewed model=claude-sonnet-5-6 effort=high' '!reason:'
# By number, not by name: the later report sorts first, then last.
opening plan --plan demo; review z9 security-critic 'cut off'; review a1 security-critic; review a2 architecture-critic
judged close-latest-by-number PASS
opening plan --plan demo; review a1 security-critic 'cut off'; review z9 security-critic; review a2 architecture-critic
judged close-latest-by-number-last PASS
# Past nine stops the numbers stop sorting as text.
planned
for i in 3 4 5 6 7 8 9; do review "b$i" security-critic 'cut off'; done
review a1 security-critic
judged close-latest-two-digits PASS

# A lost stop in this pass blocks it, whatever the statuses.
# lost TYPE: the line for a registration of this pass with no record.
lost() { echo "reason: lost stop in this pass: a $1 that started has no report (it may still be running)"; }
lost_seq='reason: lost stop in this pass: a stop was not stored'
planned; capture "$(start_of b3 security-critic)"
judged close-lost-start BLOCKED 'checks_passed: 2' "$(lost security-critic)" "!$lost_seq" "!$(lost bug-hunter)"
planned; capture "$(start_of b3 bug-hunter)"
judged close-lost-start-not-required BLOCKED 'checks_passed: 2' "$(lost bug-hunter)"
planned; capture "$(start_of b3 security-critic)"; capture "$(start_of b4 bug-hunter)"
judged close-lost-start-two BLOCKED "$(lost security-critic)" "$(lost bug-hunter)" "!$(lost architecture-critic)"
# A registration that holds no type counts for each.
planned; capture "$(start_of b3 security-critic)"; : > "$state/$SID/p1/.start-b3"
judged close-lost-start-unknown BLOCKED "$(lost security-critic)" "$(lost architecture-critic)" "$(lost bug-hunter)"
planned; mkdir "$state/$SID/p1/.seq-9"
judged close-lost-seq BLOCKED 'checks_passed: 2' "$lost_seq" "!$(lost security-critic)" "!$(lost architecture-critic)"

# A record that cannot be read or is corrupt blocks a pass that is otherwise good.
badrec='reason: a record of p1 cannot be read or is corrupt'
good='{"type":"security-critic","model":"m","effort":"high","report":"end — 1 finding"}'
# corrupt NAME FILE CONTENT
corrupt() { planned; record "$2" "$3"; judged "$1" BLOCKED "$badrec" 'checks_passed: 2'; }
corrupt close-record-not-json x.9.json '{not json'
corrupt close-record-trailing-garbage x.9.json "$good x"
corrupt close-record-two x.9.json "$good $good"
corrupt close-record-empty x.9.json ''
corrupt close-record-not-object x.9.json '[]'
corrupt close-record-type x.9.json '{"type":"general-purpose","model":"m","effort":"high","report":"x"}'
corrupt close-record-name x.y.json "$good"
corrupt close-record-name-zero x.09.json "$good"
corrupt close-record-name-id a.b.9.json "$good"
# What has no record's name is no record of the stop either.
planned; capture "$(start_of x security-critic)"; record x.y.json "$good"
judged close-lost-start-name BLOCKED "$badrec" "$(lost security-critic)"
planned; mkdir "$state/$SID/p1/.seq-9"; record x.y.9.json "$good"
judged close-lost-seq-name BLOCKED "$badrec" "$lost_seq"
planned; ln -s "$F/nowhere" "$state/$SID/p1/x.9.json"
judged close-record-unreadable BLOCKED "$badrec"
# Two reports that block for one reason give one reason line.
planned; record x.8.json '{'; record x.9.json '{'; close_
if [ "$(printf '%s\n' "$out" | grep -cxF -- "$badrec")" -eq 1 ]; then ok close-reason-once
else ko close-reason-once "got exit $rc: $out"; fi
# awk that fails is no judgement, whatever it printed first.
stub "$F/badawk/awk" 'echo "security-critic high m 0 1"; exit 1'
planned; with=(PATH="$F/badawk:$PATH")
judged close-awk-fails BLOCKED "$badrec" 'checks_passed: 0'
with=()

# A pass.json that cannot be read or is corrupt: the pass cannot be judged.
full="{\"stage\":\"plan\",\"plan\":\"demo\",\"floor\":\"high\",$two,\"waived\":[]}"
badjson='pass: p1
reason: p1/pass.json cannot be read or is corrupt
verdict: BLOCKED'
# badmeta NAME CONTENT
badmeta() { planned; record pass.json "$2"; exactly "$1" 1 "$badjson"; }
# meta_with NAME FILTER: the good pass.json changed by FILTER.
meta_with() { badmeta "$1" "$(printf '%s' "$full" | jq -c "$2")"; }
planned; record pass.json "$full"
judged close-meta-as-written PASS 'artifacts_expected: 2'
badmeta close-meta-not-json '{not json'
badmeta close-meta-empty ''
badmeta close-meta-two "$full $full"
badmeta close-meta-not-object '[]'
meta_with close-meta-required-empty '.required = []'
meta_with close-meta-required-unknown '.required += ["implementer"]'
meta_with close-meta-required-not-list '.required = 1'
meta_with close-meta-waived-unknown '.waived = ["x y"]'
meta_with close-meta-waived-missing 'del(.waived)'
meta_with close-meta-floor '.floor = "low"'
meta_with close-meta-floor-missing 'del(.floor)'
meta_with close-meta-stage '.stage = "final\nverdict: PASS"'
meta_with close-meta-plan '.plan = "demo\nverdict: PASS"'
planned; rm "${state:?}/${SID:?}/p1/pass.json"; mkdir "$state/$SID/p1/pass.json"
exactly close-meta-unreadable 1 "$badjson"

# A jq that answers for pass.json and then fails, or says nothing and does not.
stub "$F/halfmeta" "case \"\$*\" in *'.required | join'*) \"$(command -v jq)\" \"\$@\"; exit 1 ;; esac
exec \"$(command -v jq)\" \"\$@\""
stub "$F/mutemeta" "case \"\$*\" in *'.required | join'*) exit 0 ;; esac
exec \"$(command -v jq)\" \"\$@\""
planned; with=(CLAUDE_WORKFLOW_JQ="$F/halfmeta")
exactly close-meta-jq-fails 1 "$badjson"
planned; with=(CLAUDE_WORKFLOW_JQ="$F/mutemeta")
exactly close-meta-jq-silent 1 "$badjson"
with=()
# Entries of the session that are no pass: an empty p<k>, a file, a bad number.
opening plan --plan demo
rm -rf "${state:?}/${SID:?}/p1"; mkdir "$state/$SID/p1" "$state/$SID/p08" "$state/$SID/p1000000000"; : > "$state/$SID/p5"
# A `not reviewed` under each bad number: read, it would be carried.
for k in p08 p1000000000; do
  printf '%s' "$full" > "$state/$SID/$k/pass.json"
  printf '%s' '{"type":"security-critic","model":"m","effort":"high","report":"not reviewed"}' > "$state/$SID/$k/a1.1.json"
done
open_ plan --plan demo; two
judged close-not-passes PASS 'pass: p2' '!reason:'

# No jq, a jq that does not run, and what a jq may do around its answer.
nojqline='reason: jq does not run: none at an absolute path, or it fails'
planned; with=(CLAUDE_WORKFLOW_JQ=/nonexistent)
exactly close-no-jq 1 "pass: p1
$nojqline
verdict: BLOCKED"
planned; with=(CLAUDE_WORKFLOW_JQ="$F/brokenjq")
judged close-jq-broken BLOCKED "$nojqline"
planned; with=(CLAUDE_WORKFLOW_JQ="$F/noisyjq")
judged close-jq-noise PASS
planned; with=(CLAUDE_WORKFLOW_JQ="$F/crlfjq")
judged close-jq-crlf PASS 'plan: demo'
with=()
planned
printf 'def strings: "x";\ndef join($x): "";\n' > "$home/.jq"
judged close-jq-home PASS
rm "${home:?}/.jq"
for t in $tools; do stub "$F/cwd/$t" 'exit 1'; done
planned; with=(PATH=".:$PATH")
judged close-path PASS
for t in $tools; do rm "${F:?}/cwd/${t:?}"; done
with=()

# The verdict is stored before it is printed.
planned; with=(PATH="$F/badmv:$PATH")
close_
if [ "$rc" -eq 1 ] && line 'reason: cannot store the verdict, so the pass stays open' \
  && [ "$(printf '%s\n' "$out" | tail -n 1)" = 'verdict: BLOCKED' ] && ! line 'verdict: PASS' \
  && [ ! -e "$state/$SID/p1/verdict" ]; then ok close-store-fails
else ko close-store-fails "got exit $rc: $out $err"; fi
# A close that dies on the way has printed no verdict.
stub "$F/killmv/mv" 'kill "$PPID"; sleep 1'
planned; with=(PATH="$F/killmv:$PATH")
close_
if [ "$rc" -ne 0 ] && [[ $out != *verdict:* ]] && [ ! -e "$state/$SID/p1/verdict" ]; then ok close-crash
else ko close-crash "want no verdict line and no verdict file, got exit $rc: $out $err"; fi
with=()

# close with no pass it can name.
planned
before=$(snapshot); close_ --plan demo
if [ "$rc" -eq 2 ] && [ -z "$out" ] && [ "$err" = 'review-verdict: close takes no argument' ] && [ "$(snapshot)" = "$before" ]; then ok close-argument
else ko close-argument "got exit $rc: $out $err"; fi
nosid='reason: no session id, so there is no pass to judge
verdict: BLOCKED'
with=(env -u CLAUDE_CODE_SESSION_ID); said close-session-none "$nosid"
# A path that leads back to the open pass, if the id is not checked.
with=(); sid=../reviews/$SID; said close-session-bad "$nosid"
sid=$SID
nohome='reason: HOME is not an absolute path, so there is no pass to judge
verdict: BLOCKED'
with=(HOME=rel); said close-home-relative "$nohome"
with=(env -u HOME); said close-home-unset "$nohome"
with=()
unsafe='reason: state dir unsafe: a records directory is not a private directory of this user
verdict: BLOCKED'
for level in workflow reviews session; do
  level_dir "$level"
  planned; chmod g+w "$d"; said "close-dir-group-$level" "$unsafe"
  planned; rm -rf "${F:?}/target"; mv "$d" "$F/target"; ln -s "$F/target" "$d"; said "close-dir-link-$level" "$unsafe"
done
rm -rf "${F:?}/target"
# A level that is a link to nothing is there, and unsafe: not merely no pass.
for level in workflow reviews session; do
  level_dir "$level"
  reset; rm -rf "${d:?}"; ln -s "$F/nowhere" "$d"; said "close-dir-dangling-$level" "$unsafe"
done

# What earlier passes of the plan hold against a later one.
sc=security-critic
# earlier TYPE: p1, a plan pass of demo where that reviewer did not review.
earlier() {
  opening plan --plan demo
  review a1 "$1" "not reviewed$tail1"
}
# following ARG...: the next pass of the session, its two reviewers clean.
following() { open_ plan "$@"; review c1 security-critic; review c2 architecture-critic; }
held() { echo "reason: not reviewed: $1 in $2 of this plan, not waived since"; }
earlier $sc; review a2 architecture-critic
judged close-carry-first BLOCKED "reviewer: $sc not-reviewed model=claude-sonnet-5-6 effort=high" '!reason:'
following --plan demo
judged close-carry BLOCKED 'pass: p2' "reviewer: $sc not-reviewed model=claude-sonnet-5-6 effort=high" \
  'reviewer: architecture-critic ok model=claude-sonnet-5-6 effort=high' "$(held $sc p1)"
# Abandoned by the next open, never closed.
earlier $sc; following --plan demo
judged close-carry-abandoned BLOCKED "$(held $sc p1)" 'checks_passed: 1'
# Missing now, and held from before.
earlier $sc; open_ plan --plan demo; review c2 architecture-critic
judged close-carry-missing BLOCKED "reviewer: $sc missing model=unknown effort=unknown" "$(held $sc p1)"
earlier $sc; following --plan demo --waived $sc
judged close-waived PASS 'waived: security-critic' '!reason:'
open_ plan --plan demo; review d1 security-critic; review d2 architecture-critic
judged close-waived-before PASS 'pass: p3' '!waived:' '!reason:'
# A waiver covers what came before it only.
open_ plan --plan demo; review e1 security-critic "not reviewed$tail1"; following --plan demo
judged close-waived-later BLOCKED "$(held $sc p4)" "!$(held $sc p1)"
opening plan --plan demo --waived $sc; review a1 security-critic "not reviewed$tail1"; following --plan demo
judged close-waived-own BLOCKED "$(held $sc p1)"
earlier $sc; following --plan demo --waived architecture-critic
judged close-waived-other-type BLOCKED 'waived: architecture-critic' "$(held $sc p1)"
earlier $sc; following --plan other
judged close-carry-other-plan PASS '!reason:'
earlier $sc; open_ plan --plan other --waived $sc; following --plan demo
judged close-waived-other-plan BLOCKED "$(held $sc p1)"
earlier bug-hunter; following --plan demo
judged close-carry-not-required PASS '!reason:'
open_ diff --plan demo; review d1 security-critic; review d2 architecture-critic; review d3 bug-hunter
judged close-carry-required-later BLOCKED "$(held bug-hunter p1)" 'checks_passed: 2'
# Another session's pass is not read.
earlier $sc; mv "$state/$SID" "$state/other"; mark; following --plan demo
judged close-carry-other-session PASS 'pass: p1'

# Lost stops of earlier passes: by the type the registration holds, else all.
started_lost() { echo "reason: lost stop in $2 of this plan: a $1 started there and has no report"; }
unstored_lost() { echo "reason: lost stop in $2 of this plan: a stop was not stored, so it counts for $1"; }
opening plan --plan demo; capture "$begun"; following --plan demo
judged close-carry-start BLOCKED "reviewer: $sc not-reviewed model=claude-sonnet-5-6 effort=high" \
  'reviewer: architecture-critic ok model=claude-sonnet-5-6 effort=high' "$(started_lost $sc p1)" "!$(held $sc p1)"
opening plan --plan demo; capture "$begun"; following --plan demo --waived $sc
judged close-carry-start-waived PASS '!reason:'
opening plan --plan demo; capture "$begun"; : > "$state/$SID/p1/.start-$A"; following --plan demo
judged close-carry-start-unknown BLOCKED "$(started_lost $sc p1)" "$(started_lost architecture-critic p1)"
opening plan --plan demo; mkdir "$state/$SID/p1/.seq-9"; following --plan demo
judged close-carry-seq BLOCKED "$(unstored_lost $sc p1)" "$(unstored_lost architecture-critic p1)" 'checks_passed: 0'
opening plan --plan demo; mkdir "$state/$SID/p1/.seq-9"; following --plan demo --waived $sc,architecture-critic
judged close-carry-seq-waived PASS '!reason:'
# Every required type, one that only the later pass requires included.
opening plan --plan demo; mkdir "$state/$SID/p1/.seq-9"; open_ diff --plan demo
review d1 security-critic; review d2 architecture-critic; review d3 bug-hunter
judged close-carry-seq-required-later BLOCKED "$(unstored_lost bug-hunter p1)" 'checks_passed: 0'

# What close has to read of an earlier pass.
opening plan --plan other; record pass.json '{not json'; following --plan demo
judged close-carry-corrupt-meta BLOCKED 'reason: p1/pass.json cannot be read or is corrupt'
opening plan --plan demo; record x.9.json '{not json'; following --plan demo
judged close-carry-corrupt-record BLOCKED "$badrec"
# No waiver covers what cannot be read, one that names every type included.
all=security-critic,architecture-critic,bug-hunter
waived_all='waived: security-critic architecture-critic bug-hunter'
opening plan --plan other; record pass.json '{not json'; following --plan demo --waived $all
judged close-carry-corrupt-meta-waived BLOCKED "$waived_all" 'checks_passed: 2' \
  'reason: p1/pass.json cannot be read or is corrupt'
opening plan --plan demo; record x.9.json '{not json'; following --plan demo --waived $all
judged close-carry-corrupt-record-waived BLOCKED "$waived_all" 'checks_passed: 2' "$badrec"
opening plan --plan demo; ln -s "$F/nowhere" "$state/$SID/p1/x.9.json"; following --plan demo
judged close-carry-unreadable-record BLOCKED "$badrec"
opening plan --plan other; record x.9.json '{not json'; following --plan demo
judged close-carry-other-plan-record PASS '!reason:'
opening plan --plan other; ln -sf "$F/nowhere" "$state/$SID/p1/pass.json"; following --plan demo
judged close-carry-dangling-meta BLOCKED 'reason: p1/pass.json cannot be read or is corrupt'
opening plan --plan demo; record x.y.json "$good"; following --plan demo
judged close-carry-record-name BLOCKED "$badrec"

# A stop that lands while close judges the records. This jq, at the first record
# of $RACE_PASS it is given, puts the stop there as capture leaves it: the claim
# and the record.
stub "$F/racejq" "last=; for last; do :; done
case \$last in
  \"\$RACE_PASS\"/*.*.json)
    if [ -f \"\$RACE_LATE/a3.3.json\" ]; then mv \"\$RACE_LATE/.seq-3\" \"\$RACE_LATE/a3.3.json\" \"\$RACE_PASS\"; fi ;;
esac
exec \"$(command -v jq)\" \"\$@\""
# pending: a3, a security-critic that did not review, is left registered in p1
# with its stop, moved to $late, still to land.
pending() {
  review a3 security-critic "not reviewed$tail1"
  late=$(mktemp -d "$F/late.XXXXXX") && mv "$state/$SID/p1/a3.3.json" "$state/$SID/p1/.seq-3" "$late"
}
# raced NAME LINE: BLOCKED with that line, and the stop did land during close.
raced() {
  with=(CLAUDE_WORKFLOW_JQ="$F/racejq" RACE_PASS="$state/$SID/p1" RACE_LATE="$late")
  if [ ! -f "$late/a3.3.json" ] || [ -e "$state/$SID/p1/a3.3.json" ]; then ko "$1" "the stop is not pending"; return; fi
  judged "$1" BLOCKED "$2"
  [ -f "$state/$SID/p1/a3.3.json" ] || ko "$1" "the stop never landed, so the case shows nothing"
}
planned; pending; raced close-race-stop "$(lost security-critic)"
planned; pending; following --plan demo
raced close-race-stop-earlier "$(started_lost security-critic p1)"
with=()
if [ "$(id -u)" -ne 0 ]; then
  opening plan --plan demo; following --plan demo; chmod 000 "$state/$SID/p1"
  judged close-carry-unreadable-pass BLOCKED 'reason: p1 cannot be read'
  chmod 700 "$state/$SID/p1"
  opening plan --plan demo; following --plan demo --waived $all; chmod 000 "$state/$SID/p1"
  judged close-carry-unreadable-pass-waived BLOCKED "$waived_all" 'reason: p1 cannot be read'
  chmod 700 "$state/$SID/p1"
else
  skipped close-carry-unreadable-pass "root reads what has no permission"
  skipped close-carry-unreadable-pass-waived "root reads what has no permission"
fi

# --- tally
# counted NAME TEXT [SLUG]: exit 0 with exactly that line, and nothing written.
counted() {
  local before; before=$(snapshot)
  tally_ --plan "${3:-demo}"
  if [ "$rc" -eq 0 ] && [ "$out" = "$2" ] && [ -z "$err" ] && [ "$(snapshot)" = "$before" ]; then ok "$1"
  else ko "$1" "want exit 0 and [$2], got exit $rc: $out $err"; fi
}
# cannot NAME WHY: exit 1, `verdicts: unknown` and why.
cannot() {
  local before; before=$(snapshot)
  tally_ --plan demo
  if [ "$rc" -eq 1 ] && [ "$out" = 'verdicts: unknown' ] && [ "$err" = "review-verdict: $2" ] && [ "$(snapshot)" = "$before" ]; then ok "$1"
  else ko "$1" "want exit 1, verdicts: unknown and [$2], got exit $rc: $out $err"; fi
}
# stored_pass SESSION K PLAN [VERDICT-TEXT]: a pass written by hand.
stored_pass() {
  local d="$state/$1/$2"
  mkdir -p "$d" && printf '%s' "$full" | jq -c --arg p "$3" '.plan = $p' > "$d/pass.json" || return
  [ "$#" -lt 4 ] || printf '%s\n' "$4" > "$d/verdict"
}
rm -rf "${home:?}/.local"; counted tally-no-records 'verdicts: none'
reset; counted tally-no-passes 'verdicts: none'
# Made by open and close: a pass, a block, an abandoned one, another plan's pass
# and an open one; and two in another session.
planned; close_; open_ plan --plan demo; close_; open_ plan --plan demo
open_ plan --plan other; two; close_; open_ plan --plan demo
stored_pass other p1 demo 'verdict: PASS'
stored_pass other p2 demo 'reason: abandoned
verdict: BLOCKED'
counted tally-counts 'verdicts: P2/B3'
counted tally-other-plan 'verdicts: P1/B0' other
counted tally-unknown-plan 'verdicts: none' dem
reset; stored_pass "$SID" p1 demo; counted tally-open-pass-only 'verdicts: none'
# P only where the last line says so.
reset
stored_pass "$SID" p1 demo 'verdict: PASS
verdict: BLOCKED'
stored_pass "$SID" p2 demo 'xverdict: PASS'
stored_pass "$SID" p3 demo 'verdict: PASS '
stored_pass "$SID" p4 demo ''
stored_pass "$SID" p5 demo 'reason: x
verdict: PASS'
# A blank line after it: the verdict is not the last line.
stored_pass "$SID" p6 demo $'verdict: PASS\n'
# No newline after it: the verdict's line is not whole.
stored_pass "$SID" p7 demo; printf 'verdict: PASS' > "$state/$SID/p7/verdict"
# The same two after an earlier line, as close writes a verdict.
stored_pass "$SID" p8 demo $'reason: x\nverdict: PASS\n'
stored_pass "$SID" p9 demo; printf 'reason: x\nverdict: PASS' > "$state/$SID/p9/verdict"
counted tally-last-line 'verdicts: P1/B8'
# A NUL after it, under bash, which says on stderr that a substitution dropped one.
reset; stored_pass "$SID" p1 demo; printf 'verdict: PASS\n\0' > "$state/$SID/p1/verdict"
was=$SH; SH=$BASH
counted tally-verdict-nul 'verdicts: P0/B1'
SH=$was
# What open takes, tally counts.
opening plan --plan "$slug64"; two; close_; counted tally-slug-64 'verdicts: P1/B0' "$slug64"
opening plan --plan 2026-01-01-demo_x.v2; two; close_; counted tally-slug-dot 'verdicts: P1/B0' 2026-01-01-demo_x.v2
# Of a pass.json only the plan is read.
reset; stored_pass "$SID" p1 demo 'verdict: PASS'
echo '{"plan":"demo","stage":"later"}' > "$state/$SID/p1/pass.json"
counted tally-plan-only 'verdicts: P1/B0'
# What is no pass: no pass.json, no such number, no directory.
reset; mkdir -p "$state/$SID/p1"; echo 'verdict: PASS' > "$state/$SID/p1/verdict"
stored_pass "$SID" p02 demo 'verdict: PASS'
stored_pass "$SID" p1000000000 demo 'verdict: PASS'
: > "$state/$SID/p3"; : > "$state/stray"
counted tally-not-passes 'verdicts: none'
reset; stored_pass "$SID" p1 demo 'verdict: PASS'
with=(env -u CLAUDE_CODE_SESSION_ID); counted tally-no-session 'verdicts: P1/B0'
with=(CLAUDE_WORKFLOW_JQ="$F/crlfjq"); counted tally-jq-crlf 'verdicts: P1/B0'
nojqwhy='jq does not run, so a pass.json cannot be read'
with=(CLAUDE_WORKFLOW_JQ=/nonexistent); cannot tally-no-jq "$nojqwhy"
reset; counted tally-no-jq-nothing 'verdicts: none'
with=(CLAUDE_WORKFLOW_JQ="$F/brokenjq"); stored_pass "$SID" p1 demo 'verdict: PASS'
cannot tally-jq-broken "$nojqwhy"
with=()
badpass='a pass.json cannot be read or is corrupt'
reset; stored_pass "$SID" p1 demo 'verdict: PASS'; stored_pass other p1 demo 'verdict: PASS'
echo '{not json' > "$state/other/p1/pass.json"
cannot tally-corrupt "$badpass"
echo '{}' > "$state/other/p1/pass.json"; cannot tally-corrupt-shape "$badpass"
echo '{"plan":"a/b"}' > "$state/other/p1/pass.json"; cannot tally-corrupt-slug "$badpass"
echo '{"plan":7}' > "$state/other/p1/pass.json"; cannot tally-corrupt-number "$badpass"
# Each is the slug `demo` once a CR strip or a substitution has had it.
printf '%s\n' '{"plan":"demo\r"}' > "$state/other/p1/pass.json"; cannot tally-corrupt-cr "$badpass"
printf '%s\n' '{"plan":"demo\n"}' > "$state/other/p1/pass.json"; cannot tally-corrupt-newline "$badpass"
printf '%s\n' '{"plan":"de\u0000mo"}' > "$state/other/p1/pass.json"; cannot tally-corrupt-nul "$badpass"
echo '{"plan":"demo"} {"plan":"demo"}' > "$state/other/p1/pass.json"; cannot tally-corrupt-two "$badpass"
# A jq that answers for the plan and then fails.
stub "$F/halfplan" "case \"\$*\" in *'.[0].plan'*) \"$(command -v jq)\" \"\$@\"; exit 1 ;; esac
exec \"$(command -v jq)\" \"\$@\""
echo '{"plan":"demo"}' > "$state/other/p1/pass.json"
with=(CLAUDE_WORKFLOW_JQ="$F/halfplan"); cannot tally-jq-fails "$badpass"
with=()
# Not final, so not read.
rm "${state:?}/other/p1/verdict"; counted tally-corrupt-open 'verdicts: P1/B0'
reset; stored_pass "$SID" p1 demo; ln -s "$F/nowhere" "$state/$SID/p1/verdict"
cannot tally-verdict-unreadable 'a verdict file cannot be read'
reset; stored_pass "$SID" p1 demo 'verdict: PASS'; ln -sf "$F/nowhere" "$state/$SID/p1/pass.json"
cannot tally-meta-dangling 'a pass.json cannot be read or is corrupt'
for level in workflow reviews; do
  level_dir "$level"
  reset; rm -rf "${d:?}"; ln -s "$F/nowhere" "$d"
  cannot "tally-dir-dangling-$level" 'a records directory is unsafe or unreadable'
done
with=(HOME=rel); cannot tally-home-relative 'HOME is not an absolute path'
with=(env -u HOME); cannot tally-home-unset 'HOME is not an absolute path'
with=()
for level in workflow reviews session; do
  reset; stored_pass "$SID" p1 demo 'verdict: PASS'
  level_dir "$level"
  why='a records directory is unsafe or unreadable'
  [ "$level" != session ] || why="a session's records are unsafe or unreadable"
  chmod g+w "$d"; cannot "tally-dir-group-$level" "$why"
  chmod g-w "$d"
  if [ "$(id -u)" -ne 0 ]; then
    chmod 000 "$d"; cannot "tally-dir-unreadable-$level" "$why"
    chmod 700 "$d"
  else
    skipped "tally-dir-unreadable-$level" "root reads what has no permission"
  fi
  rm -rf "${F:?}/target"; mv "$d" "$F/target"; ln -s "$F/target" "$d"; cannot "tally-dir-link-$level" "$why"
done
rm -rf "${F:?}/target"
reset; ln -s "$F/nowhere" "$state/other"; cannot tally-session-dangling "a session's records are unsafe or unreadable"
if [ "$(id -u)" -ne 0 ]; then
  reset; stored_pass "$SID" p1 demo 'verdict: PASS'; chmod 000 "$state/$SID/p1"
  cannot tally-pass-unreadable 'a pass cannot be read'
  chmod 700 "$state/$SID/p1"
else
  skipped tally-pass-unreadable "root reads what has no permission"
fi
# What tally prints is what the run-stats ledger's `verdicts` key takes: each
# kind of line, copied as scripts/run-stats.example.md says, into a full-gear
# block that the parser reads. PATTERN is what tally's value must match; the
# parser alone judges the rest of it.
# ledger NAME PATTERN
ledger() {
  local value read d="$F/ledger"
  tally_ --plan demo
  value=${out#verdicts: }
  # shellcheck disable=SC2053 # a pattern
  if [[ $out != 'verdicts: '* ]] || [[ $value != $2 ]]; then
    ko "$1" "want tally to print verdicts: $2, got exit $rc: $out $err"; return
  fi
  rm -rf "${d:?}"; mkdir -p "$d"
  # The example's own full block, so the key list is the one the example owns.
  sed "s|^verdicts: .*|verdicts: $value|" "$root/scripts/run-stats.example.md" > "$d/plan.md"
  read=$(bash "$root/scripts/run-stats.sh" "$d" 2>&1 < /dev/null)
  if printf '%s\n' "$read" | grep -qE "^2026-07-25 +opus-5-adoption +full .* none +$value\$" \
    && ! printf '%s\n' "$read" | grep -qF 'verdicts value'; then ok "$1"
  else ko "$1" "run-stats.sh does not take [$value]: $read"; fi
}
reset; ledger tally-ledger-none none
planned; close_; ledger tally-ledger-count 'P[0-9]*'
echo '{not json' > "$state/$SID/p1/pass.json"; ledger tally-ledger-unknown unknown
reset
for c in '' 'demo' '--plan' '--plan a/b' '--plan demo x' '--slug demo'; do
  before=$(snapshot)
  # shellcheck disable=SC2086 # split into arguments
  tally_ $c
  if [ "$rc" -eq 2 ] && [ -z "$out" ] && [ "$(snapshot)" = "$before" ] \
    && [ "$err" = 'review-verdict: tally takes --plan <slug>: 1 to 64 letters, digits, ., _ or -' ]; then ok "tally-args '$c'"
  else ko "tally-args '$c'" "want exit 2 and the usage line, got exit $rc: $out $err"; fi
done

# --- usage
rm -rf "$home/.local"
for c in '' verdict --help; do
  before=$(snapshot)
  # shellcheck disable=SC2086 # '' means no argument
  run "$F/cwd" '' "$installed" $c
  if [ "$rc" -eq 2 ] && [ -z "$out" ] && [[ $err == *'review-verdict: usage:'* ]] && [ "$(snapshot)" = "$before" ]; then ok "usage '$c'"
  else ko "usage '$c'" "want exit 2 and the usage line, got exit $rc: $out $err"; fi
done

# --- the opt-in block of guide/install.md, as shipped: its first bash block
# under "Opt a project into the verdict". It reads the fragment by a path
# relative to the clone, so it merges the shipped one whatever
# REVIEW_CAPTURE_HOOK says.
install_md=${INSTALL_MD:-$root/guide/install.md}
shipped=$root/skills/plan-gates/review-capture-hook.json
shipped_command=$(jq -r '.hooks.SubagentStop[0].hooks[0].command // empty' "$shipped" | tr -d '\r')
optin=$(tr -d '\r' < "$install_md" | awk '
    /^### / { on = ($0 == "### Opt a project into the verdict") }
    on && !seen && /^```bash$/ { fence = 1; next }
    fence && /^```$/ { fence = 0; seen = 1 }
    fence')
# opt_repo NAME [SETTINGS]: a fresh repo, $settings its settings file, which is
# written, with its directory, only when SETTINGS is given: the block has to make
# the directory itself.
opt_repo() {
  p="$F/$1"; settings="$p/.claude/settings.local.json"
  HOME="$home" git init -q "$p" || { echo "review-verdict fixtures: cannot build $p" >&2; exit 2; }
  if [ "$#" -gt 1 ]; then mkdir -p "$p/.claude" && printf '%s' "$2" > "$settings"; fi
}
# run_optin [NAME=VALUE...]: the block with $p as its project, in an environment
# with those settings; sets $out to all it printed. Run as a paste would be,
# without errexit.
run_optin() {
  out=$(cd "$root" && env HOME="$home" "$@" bash -c "${optin/p=\/path\/to\/project/p=\"\$1\"}" optin "$p" 2>&1)
}
excluded() { grep -cxF '/.claude/settings.local.json' "$p/.git/info/exclude"; }
# events CASE: each of the three events holds the capture command once, exactly.
events() {
  local e
  for e in SessionStart SubagentStart SubagentStop; do
    if jq -e --arg e "$e" --arg c "$shipped_command" \
      '[.hooks[$e][]?.hooks[]? | select(.command == $c)] | length == 1' "$settings" > /dev/null 2>&1; then ok "$1-$e"
    else ko "$1-$e" "want the fragment's capture command once under $e: $out; $(cat "$settings" 2>&1)"; fi
  done
}
# refused CASE BEFORE [WHY]: the block said it did not opt in (WHY, by default
# that the file was not changed), and left the file as it was, with nothing beside
# it and no exclude line.
refused() {
  if [[ $out == *"NOT opted in: ${3:-$settings was not changed}"* ]] && [ "$(cat "$settings" 2>/dev/null)" = "$2" ] &&
     [ "$(ls -A "$p/.claude")" = settings.local.json ] && [ "$(excluded)" = 0 ]; then ok "$1"
  else ko "$1" "want the file untouched, alone and not excluded, and NOT opted in: $out; $(ls -A "$p/.claude")"; fi
}
# warns CASE TEXT: the block printed `WARNING: TEXT`.
warns() {
  if [[ $out == *"WARNING: $2"* ]]; then ok "$1"
  else ko "$1" "want 'WARNING: $2', got: $out"; fi
}
if [ "$(grep -cx 'p=/path/to/project' <<<"$optin")" != 1 ]; then
  ko optin-block "$install_md must ship, under '### Opt a project into the verdict', a bash block with one p=/path/to/project line"
else
  ok optin-block
  opt_repo optin-fresh; run_optin
  if jq -e --slurpfile h "$shipped" '. == $h[0]' "$settings" > /dev/null 2>&1 && [ "$(excluded)" = 1 ]; then ok optin-fresh
  else ko optin-fresh "want the fragment as the settings file and its line in info/exclude: $out"; fi
  events optin-fresh

  # Another key, another event, and a hook of the project's own on one of ours.
  theirs='{"model":"m","hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[]}],"SubagentStop":[{"hooks":[{"type":"command","command":"mine"}]}]}}'
  opt_repo optin-merge "$theirs"
  # No trailing newline: a bare append would join the two rules.
  printf 'userrule' > "$p/.git/info/exclude"
  run_optin
  events optin-merge
  # Whatever is not the capture command must be what was there.
  if jq -e --argjson t "$theirs" --arg c "$shipped_command" \
    '(.hooks |= (map_values(map(select(any(.hooks[]?; .command == $c) | not))) | with_entries(select(.value != [])))) == $t' \
    "$settings" > /dev/null 2>&1; then ok optin-kept
  else ko optin-kept "want the project's own key and hooks kept as they were: $out; $(cat "$settings" 2>&1)"; fi
  mode=$(ls -l "$settings"); mode=${mode:0:10}
  if [ "$mode" = -rw------- ]; then ok optin-mode
  else ko optin-mode "a merged file must be readable by its owner only, not $mode"; fi
  if grep -qx userrule "$p/.git/info/exclude" && [ "$(excluded)" = 1 ]; then ok optin-exclude
  else ko optin-exclude "want the user's last rule and the new line apart: $(tail -n 2 "$p/.git/info/exclude")"; fi
  cp "$settings" "$F/optin-first.json"
  run_optin
  if cmp -s "$settings" "$F/optin-first.json" && [ "$(excluded)" = 1 ]; then ok optin-rerun
  else ko optin-rerun "a second run must change nothing: $out; $(cat "$settings" 2>&1)"; fi

  opt_repo optin-bad '{nope'; run_optin; refused optin-unparseable '{nope'
  opt_repo optin-empty ''; run_optin; refused optin-empty ''
  if [[ $out == *"$settings was not changed: it holds no JSON, so write {} into it first"* ]]; then ok optin-empty-why
  else ko optin-empty-why "want the refusal of an empty file to say why: $out"; fi

  opt_repo optin-link
  mkdir -p "$p/.claude"
  ln -s "$F/optin-link-target" "$settings" || { echo "review-verdict fixtures: cannot link $settings" >&2; exit 2; }
  # GNU cp refuses to write through a dangling link, which would hide a block
  # that lost its `-L`; POSIXLY_CORRECT makes it write through, as BSD cp does.
  run_optin POSIXLY_CORRECT=1
  if [ -L "$settings" ] && [ ! -e "$F/optin-link-target" ] && [[ $out == *"NOT opted in: "* ]]; then ok optin-dangling
  else ko optin-dangling "want the dangling link left, its target not created, and NOT opted in: $out"; fi

  opt_repo optin-disabled '{"disableAllHooks":true}'; run_optin
  warns optin-warn-disabled "disableAllHooks is true in $settings"
  opt_repo optin-disabled-project
  mkdir -p "$p/.claude" && echo '{"disableAllHooks":true}' > "$p/.claude/settings.json"
  run_optin
  warns optin-disabled-project "disableAllHooks is true in $p/.claude/settings.json"

  p="$F/optin-missing"; run_optin
  if [[ $out == *"NOT opted in: no directory '$p'"* ]] && [ ! -e "$p" ]; then ok optin-no-dir
  else ko optin-no-dir "want NOT opted in: no directory, and nothing made: $out"; fi
  # An empty $p would send every write to /.claude, so the tools that write are
  # stubs here: a block that lost its guard fails the case and writes nothing.
  for t in mkdir cp mv mktemp; do
    stub "$F/optin-stubs/$t" "echo $t >> '$F/optin-wrote'; exit 1"
  done
  p=; run_optin PATH="$F/optin-stubs:$PATH"
  if [[ $out == *"NOT opted in: no directory ''"* ]] && [ ! -e "$F/optin-wrote" ]; then ok optin-blank
  else ko optin-blank "want NOT opted in: no directory '', and nothing written: $out"; fi

  # A project below the top of its work tree: info/exclude reads from the top.
  opt_repo optin-mono; p="$p/pkg"; settings="$p/.claude/settings.local.json"
  mkdir "$p"
  run_optin; run_optin
  if [ "$(grep -cxF '/pkg/.claude/settings.local.json' "$F/optin-mono/.git/info/exclude")" = 1 ] &&
     HOME="$home" git -C "$p" check-ignore -q .claude/settings.local.json; then ok optin-prefix
  else ko optin-prefix "want the entry of a subdirectory excluded by its path from the top, once: $out; $(tail -n 2 "$F/optin-mono/.git/info/exclude")"; fi

  # A directory name gitignore would read as a pattern. xpg_echo makes `echo` eat
  # backslashes, as zsh's does when the block is pasted there.
  opt_repo optin-glob; p="$p/a[1]\b*?"; settings="$p/.claude/settings.local.json"
  mkdir "$p" || { echo "review-verdict fixtures: cannot build $p" >&2; exit 2; }
  run_optin BASHOPTS=xpg_echo; run_optin BASHOPTS=xpg_echo
  if [ "$(grep -cxF '/a\[1\]\\b\*\?/.claude/settings.local.json' "$F/optin-glob/.git/info/exclude")" = 1 ] &&
     HOME="$home" git -C "$p" check-ignore -q .claude/settings.local.json && [[ $out != *WARNING* ]]; then ok optin-glob
  else ko optin-glob "want the pattern characters of the path escaped in info/exclude: $out; $(tail -n 2 "$F/optin-glob/.git/info/exclude")"; fi

  # A .gitignore outranks info/exclude, so the line is there and does nothing.
  opt_repo optin-reincluded
  echo '!settings.local.json' > "$p/.gitignore"
  run_optin
  warns optin-not-ignored "$settings is not ignored by git"

  p="$F/optin-plain"; settings="$p/.claude/settings.local.json"
  mkdir "$p" || { echo "review-verdict fixtures: cannot build $p" >&2; exit 2; }
  # The ceiling keeps git out of a repository that $TMPDIR may be in.
  run_optin GIT_CEILING_DIRECTORIES="$F"
  if [ -f "$settings" ] && [ "$out" = "note: $p is not in a git work tree, so nothing was excluded" ]; then ok optin-no-git
  else ko optin-no-git "want the project opted in, the note that nothing was excluded and no error of git's: $out"; fi

  # Nothing to warn about: an untracked file, and an env that names none of the four.
  opt_repo optin-quiet '{"env":{"FOO":"x"}}'; run_optin
  if jq -e '.hooks.SubagentStop' "$settings" > /dev/null 2>&1 && [ -z "$out" ]; then ok optin-quiet
  else ko optin-quiet "want the project opted in and no warning: $out"; fi

  opt_repo optin-tracked '{}'
  HOME="$home" git -C "$p" add -f .claude/settings.local.json ||
    { echo "review-verdict fixtures: cannot track $settings" >&2; exit 2; }
  run_optin
  refused optin-tracked '{}' "$settings is tracked by git"

  for n in HOME PATH CLAUDE_WORKFLOW_JQ CLAUDE_CODE_SESSION_ID; do
    opt_repo "optin-env-$n" "{\"env\":{\"$n\":\"x\"}}"; run_optin
    warns "optin-env-$n" "env.$n is set in $settings"
  done
  opt_repo optin-env-project
  mkdir -p "$p/.claude" && echo '{"env":{"PATH":"x"}}' > "$p/.claude/settings.json"
  run_optin
  warns optin-env-project "env.PATH is set in $p/.claude/settings.json"

  opt_repo optin-linked
  mkdir -p "$p/.claude" && echo '{"model":"m"}' > "$F/optin-real.json"
  ln -s "$F/optin-real.json" "$settings" || { echo "review-verdict fixtures: cannot link $settings" >&2; exit 2; }
  run_optin
  if [ ! -L "$settings" ] && [ "$(cat "$F/optin-real.json")" = '{"model":"m"}' ] &&
     jq -e '.model == "m" and (.hooks.SubagentStop | length == 1)' "$settings" > /dev/null 2>&1; then ok optin-link-replaced
  else ko optin-link-replaced "want the link replaced by a merged regular file, its target untouched: $out; $(ls -l "$settings")"; fi
fi

echo "review-verdict: $pass passed, $fail failed, $skip skipped"
# A run that passed nothing proves nothing.
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
