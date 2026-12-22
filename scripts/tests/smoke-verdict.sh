#!/usr/bin/env bash
#
# smoke-verdict.sh — fixture tests for two shell blocks that decide whether the
# weekly run is red (.github/workflows/smoke.yml): the verdict step of its
# `report` job, and the leak job's scan step in ci.yml, which records `scanned`
# for that verdict. The failing branches of both are not taken in a healthy
# week: a verdict that stopped failing would look the same as one that passed.
#
# Each block is extracted from its workflow by step id (`verdict` in `report`,
# `scan` in `leak-check`), so what is tested is what ships. SMOKE_YML=<file> and
# CI_YML=<file> test another copy instead — that is how a mutant is checked: a
# broken block must fail at least one case here.
#
# The blocks run alone, under `bash -e`, so this suite refuses (exit 2, not a
# case failure) what would make the runner treat the verdict differently: `if:`,
# `continue-on-error:` or `shell:` on the verdict step, and on the `report` job
# any key outside the allowlist below, or an `if:` other than `always()`. The
# allowlist is name, needs, if, runs-on, timeout-minutes, permissions, steps; a
# change that gives the job another key adds it there, with its reason.
# Not tested: either step's `env:` wiring, the value of `needs:`, workflow-level
# keys, and the `scanned` -> leak_scanned output mapping in ci.yml.
#
# Each case asserts the exit status AND the specific messages or records, and a
# failing one lists every assertion it missed. Usage, from anywhere:  bash scripts/tests/smoke-verdict.sh

set -u

root=$(cd "$(dirname "$0")/../.." && pwd) || { echo "smoke-verdict: cannot find the repo root" >&2; exit 2; }
F=$(mktemp -d) || { echo "smoke-verdict: mktemp failed" >&2; exit 2; }
trap 'rm -rf "$F"' EXIT

src=${SMOKE_YML:-$root/.github/workflows/smoke.yml}
ci_src=${CI_YML:-$root/.github/workflows/ci.yml}

# extract FILE JOB ID: finds the one step with that id in that job and writes
# three kinds of line: `J|` a key of the job, `S|` a key of the step, `B|` a line
# of its `run: |` block. Exit 3 unless exactly one step has the id. A job is a
# key at indent 2, its keys at indent 4, its steps at 6 and their keys at 8; a
# workflow laid out any other way is not found, or its lines read as job keys,
# and either is a refusal. CRs are stripped: a Windows checkout has them.
extract() {
  tr -d '\r' < "$1" \
    | awk -v job="$2" -v id="$3" '
        function flush() {
          if (instep && sid == id) { n++; keys = skeys; block = sblock }
          instep = 0; run = 0; sid = ""; skeys = ""; sblock = ""
        }
        /^[^ #]/ { flush(); in_job = 0; next }
        /^  [^ #]/ { flush(); in_job = ($0 ~ ("^  " job ":[ \t]*(#.*)?$")); next }
        !in_job { next }
        run && (/^          / || /^[ \t]*$/) { sub(/^          /, ""); sblock = sblock "B|" $0 "\n"; next }
        { run = 0 }
        /^[ \t]*(#.*)?$/ { next }
        /^    [^ ]/ { flush(); jkeys = jkeys "J|" substr($0, 5) "\n"; next }
        /^      - / { flush(); instep = 1 }
        instep && /^      (- |  )[^ ]/ {
          line = substr($0, 9)
          skeys = skeys "S|" line "\n"
          if (line ~ /^id:/) { sid = line; sub(/^id:[ \t]*/, "", sid); sub(/[ \t]*(#.*)?$/, "", sid) }
          if (line ~ /^run:[ \t]*[|][ \t]*$/) run = 1
        }
        END { flush(); if (n != 1) exit 3; printf "%s%s%s", jkeys, keys, block }
      '
}

# block FILE JOB ID TAGGED OUT: extract, then keep the run block in OUT.
block() {
  extract "$1" "$2" "$3" > "$4" \
    || { echo "smoke-verdict: expected exactly one step with \`id: $3\` in the \`$2\` job of $1" >&2; exit 2; }
  sed -n 's/^B|//p' "$4" > "$5"
  grep -q '[^[:space:]]' "$5" \
    || { echo "smoke-verdict: the \`id: $3\` step of $1 has no \`run: |\` block — nothing to test" >&2; exit 2; }
}

R="$F/report.sh"
S="$F/scan.sh"
block "$src" report verdict "$F/report.tagged" "$R"
block "$ci_src" leak-check scan "$F/scan.tagged" "$S"

# The verdict step: nothing that skips it, swallows its exit or changes its shell.
# Quotes and spaces are stripped from the key, so `"if" :` is the same refusal.
bad=$(sed -n 's/^S|//p' "$F/report.tagged" \
  | awk -F: '{ k = $1; gsub(/["\047 \t]/, "", k) } k == "if" || k == "continue-on-error" || k == "shell" { print k }')
[ -z "$bad" ] \
  || { echo "smoke-verdict: refused: the \`verdict\` step of $src has a step-level \`${bad//$'\n'/ }:\`; this suite runs the block alone and cannot vouch for it under that key" >&2; exit 2; }
# The `report` job: an allowlist, so a key nobody thought of is refused too.
always=''
while IFS= read -r line; do
  case ${line%%:*} in
    name|needs|runs-on|timeout-minutes|permissions|steps) ;;
    if)
      [ "${line%"${line##*[![:space:]]}"}" = 'if: always()' ] \
        || { echo "smoke-verdict: refused: the \`report\` job of $src has \`$line\`; its \`if:\` must be exactly always(), or a failed \`ci\` can leave no verdict" >&2; exit 2; }
      always=1 ;;
    *)
      echo "smoke-verdict: refused: the \`report\` job of $src has the key \`${line%%:*}\`, which is not on this suite's allowlist (name, needs, if, runs-on, timeout-minutes, permissions, steps)" >&2
      exit 2 ;;
  esac
done < <(sed -n 's/^J|//p' "$F/report.tagged")
[ -n "$always" ] \
  || { echo "smoke-verdict: refused: the \`report\` job of $src has no \`if: always()\`, so a failed \`ci\` skips the verdict" >&2; exit 2; }

pass=0; fail=0
ok() { echo "ok   $1"; pass=$((pass + 1)); }
ko() { echo "FAIL $1: $2"; fail=$((fail + 1)); }

# run_case RESULT SCANNED EVENT WANT
# WANT: pass (ok line only) | notice (notice and ok line) | result (the result
# error) | scan (the scan error) | both (those two) | unknown (the result error
# and the scan-unknown error)
run_case() {
  local result=$1 scanned=$2 event=$3 want=$4
  local name="ci=${result:-''} scanned=${scanned:-''} $event -> $want"
  local out rc want_rc=0 errors=0 why=''
  # env -i: nothing from the caller's environment reaches the block. bash -e is
  # what GitHub runs a `run:` block with when it names no shell.
  out=$(env -i PATH="$PATH" CI_RESULT="$result" LEAK_SCANNED="$scanned" GITHUB_EVENT_NAME="$event" bash -e "$R" 2>&1); rc=$?
  local e_result="::error::smoke: job ci ended '$result', not success"
  local e_scan="::error::smoke: the leak guard reported no scan (leak_scanned='$scanned') on a $event run. Set the LEAK_BLOCKLIST secret"
  local e_masked="or the runner dropped the output as masked: look for Skip output 'scanned' in the leak job's log."
  local e_unknown="::error::smoke: the leak scan result is unknown because ci did not succeed (leak_scanned is empty): fix ci first."
  local notice="::notice::smoke: the leak guard reported no scan on a pull_request run"
  local okline="ok — smoke passed (ci: $result, leak_scanned: '$scanned')"
  case $want in
    result) want_rc=1; errors=1; [[ $out == *"$e_result"* ]] || why+="no result error; " ;;
    scan)
      want_rc=1; errors=1
      [[ $out == *"$e_scan"* ]] || why+="no scan error; "
      [[ $out == *"$e_masked"* ]] || why+="the scan error does not name a masked output; " ;;
    both) want_rc=1; errors=2; [[ $out == *"$e_result"* && $out == *"$e_scan"* ]] || why+="not both errors; " ;;
    unknown)
      want_rc=1; errors=2
      [[ $out == *"$e_result"* && $out == *"$e_unknown"* ]] || why+="no scan-unknown error; "
      [[ $out != *"Set the LEAK_BLOCKLIST secret"* ]] || why+="says to set the secret when ci did not succeed; " ;;
    pass|notice) ;;
    *) why+="unknown expectation $want; " ;;
  esac
  [ "$rc" -eq "$want_rc" ] || why+="exit $rc, wanted $want_rc; "
  [ "$(printf '%s\n' "$out" | grep -c '^::error::')" -eq "$errors" ] || why+="wanted $errors ::error:: line(s); "
  if [ "$want" = notice ]; then
    [[ $out == *"$notice"* ]] || why+="no notice; "
  else
    [[ $out != *"::notice::"* ]] || why+="unexpected notice; "
  fi
  if [ "$want_rc" -eq 0 ]; then
    [[ $out == *"$okline"* ]] || why+="no ok line; "
  else
    [[ $out != *"ok — smoke passed"* ]] || why+="ok line on a failure; "
  fi
  if [ -z "$why" ]; then ok "$name"; else ko "$name" "${why}exit $rc, output: $out"; fi
}

# A healthy run, on each event.
for event in schedule workflow_dispatch pull_request; do
  run_case success true "$event" pass
done

# No scan: red on every event but a pull request. `push` stands for a trigger
# added later, and an empty value for a broken output mapping.
for event in schedule workflow_dispatch push; do
  run_case success false "$event" scan
  run_case success '' "$event" scan
done
# Only exactly `true` counts.
run_case success yes schedule scan
# Only exactly `pull_request` may do without: these carry the same prefix.
run_case success false pull_request_target scan
run_case success false pull_request_review scan
run_case success false pull_request notice
run_case success '' pull_request notice

# Anything but success is red, a pull request included.
for result in failure cancelled skipped ''; do
  run_case "$result" true schedule result
done
run_case failure true workflow_dispatch result
run_case failure true pull_request result

# Both bad: both named.
run_case failure false schedule both
run_case cancelled false workflow_dispatch both

# A failed `ci` may pass no output: that is unknown, not an unset secret.
run_case failure '' schedule unknown
run_case cancelled '' workflow_dispatch unknown
run_case failure '' pull_request unknown

# scan_case NAME BLOCKLIST SCAN_EXIT WANT_RC WANT_SCANNED
# Runs ci.yml's scan block in a directory of its own, where scripts/leak-check.sh
# is a stub that records its arguments and exits SCAN_EXIT.
n_scan=0
scan_case() {
  local name="scan step: $1" blocklist=$2 scan_exit=$3 want_rc=$4 want=$5
  local d out rc why=''
  n_scan=$((n_scan + 1)); d="$F/scan-$n_scan"
  mkdir -p "$d/scripts" "$d/tmp" || { echo "smoke-verdict: cannot make $d" >&2; exit 2; }
  # The single quotes are the point: the stub expands these, not this shell.
  # shellcheck disable=SC2016
  printf '%s\n' 'printf "%s\n" "$*" >> "$STUB_LOG"; exit "$STUB_EXIT"' > "$d/scripts/leak-check.sh"
  : > "$d/output"
  out=$(cd "$d" && env -i PATH="$PATH" BLOCKLIST="$blocklist" RUNNER_TEMP="$d/tmp" GITHUB_OUTPUT="$d/output" \
    STUB_LOG="$d/calls" STUB_EXIT="$scan_exit" bash -e "$S" 2>&1); rc=$?
  local notice="::notice::LEAK_BLOCKLIST secret not set - leak guard skipped."
  [ "$rc" -eq "$want_rc" ] || why+="exit $rc, wanted $want_rc; "
  [ "$(cat "$d/output")" = "scanned=$want" ] || why+="GITHUB_OUTPUT holds '$(cat "$d/output")', wanted 'scanned=$want'; "
  if [ "$want" = false ]; then
    [[ $out == *"$notice"* ]] || why+="no skip notice; "
    [ ! -e "$d/calls" ] || why+="the scanner ran with no blocklist; "
  else
    [[ $out != *"$notice"* ]] || why+="skip notice on a scan; "
    if [ ! -e "$d/calls" ]; then why+="the scanner did not run; "
    elif [ "$(cat "$d/calls")" != "$d/tmp/blocklist.txt" ]; then why+="the scanner got '$(cat "$d/calls")'; "
    elif [ "$(cat "$d/tmp/blocklist.txt")" != "$blocklist" ]; then why+="the blocklist file does not hold the secret; "
    fi
  fi
  if [ -z "$why" ]; then ok "$name"; else ko "$name" "${why}exit $rc, output: $out"; fi
}

scan_case "an empty secret is skipped and recorded" '' 0 0 false
scan_case "a set secret is scanned and recorded" $'first-pattern\nsecond-pattern' 0 0 true
# The record precedes the scan, so a hit does not also read as "no blocklist".
scan_case "a scan that fails fails the step, still recorded" some-pattern 1 1 true

echo "smoke-verdict: $pass passed, $fail failed"
# A run that passed nothing proves nothing.
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
