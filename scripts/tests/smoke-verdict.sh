#!/usr/bin/env bash
#
# smoke-verdict.sh — fixture tests for the shell that decides what the weekly run
# says (.github/workflows/smoke.yml): the verdict step of its `report` job, the
# issue step after it, and the leak job's scan step in ci.yml, which records
# `scanned` for the verdict. The failing branches are not taken in a healthy
# week: a verdict that stopped failing, or an issue that stopped being opened,
# would look the same as one that was never needed.
#
# Each block is extracted from its workflow by step id (`verdict` and `issue` in
# `report`, `scan` in `leak-check`), so what is tested is what ships. The issue
# block runs against a stub `gh` that records every call and answers the lookup
# with canned pages, through the block's own --jq filter (so this needs jq). The
# issue block hashes a long ref with sha256sum, so it needs that too.
# SMOKE_YML=<file> and CI_YML=<file> test another copy instead — that is how a
# mutant is checked: a broken block must fail at least one case here.
#
# The blocks run alone, so this suite refuses (exit 2) whatever would make the
# runner treat the `report` job differently from that: a top-level key outside
# TOP_KEYS; a job or step key outside JOB_KEYS, VERDICT_KEYS or ISSUE_KEYS (a
# change that needs another adds it to its list below, with its reason); a job
# `if:` other than `always()`; job permissions other than JOB_PERMISSIONS; no
# `concurrency:` block with a `group:`, a key under it outside CONCURRENCY_KEYS,
# or a `cancel-in-progress:` other than false; any step but `verdict`, first, and then
# `issue`; a `uses:` step; an `issue` step without exactly `if: always()` and
# `shell: bash`; a value continued onto another line; an `env:` other than
# VERDICT_ENV or ISSUE_ENV; and `${{` anywhere in either `run:` block, which
# GitHub would fill in before the shell saw it (refused in ci.yml's scan block
# too). The lists match a key as written,
# so a quoted or re-cased spelling, a merge key or a `? ` key is refused rather
# than interpreted. Nor is a comment read on a key's line: comments go above a
# key, never after it. Each refusal has a fixture: a copy of smoke.yml's top
# level and `report` job, or of ci.yml for the scan block, with that one edit.
#
# What is not tested is listed in one place, the smoke run row of
# guide/gate-audit.md.
#
# Each case asserts the exit status AND the specific messages or records, and a
# failing one lists every assertion it missed. Usage, from anywhere:  bash scripts/tests/smoke-verdict.sh

set -u

root=$(cd "$(dirname "$0")/../.." && pwd) || { echo "smoke-verdict: cannot find the repo root" >&2; exit 2; }
F=$(mktemp -d) || { echo "smoke-verdict: mktemp failed" >&2; exit 2; }
trap 'rm -rf "$F"' EXIT
command -v jq >/dev/null || { echo "smoke-verdict: needs jq, which the gh stub runs the issue step's --jq filter with" >&2; exit 2; }
# A stock macOS may have only shasum: say so here, not as a red long-title case.
command -v sha256sum >/dev/null || { echo "smoke-verdict: needs sha256sum, which the issue step hashes a long ref with" >&2; exit 2; }

src=${SMOKE_YML:-$root/.github/workflows/smoke.yml}
ci_src=${CI_YML:-$root/.github/workflows/ci.yml}

TOP_KEYS='name on permissions jobs'
JOB_KEYS='name needs if runs-on timeout-minutes permissions concurrency steps'
VERDICT_KEYS='name id env run'
ISSUE_KEYS='name id if shell env run'
CONCURRENCY_KEYS='group cancel-in-progress'
# The job's whole `permissions:`, sorted: `contents` to read a ref's head,
# `issues` to write them, and nothing that a later step could misuse.
JOB_PERMISSIONS='contents: read
issues: write'
# The job keys whose value may go on to further lines.
NESTED_JOB_KEYS='needs permissions concurrency steps'
# Each step's whole `env:`, sorted. The verdict cases below set these variables
# themselves, so only this sees one hard-wired or read from somewhere else.
# shellcheck disable=SC2016
VERDICT_ENV='CI_RESULT: ${{ needs.ci.result }}
LEAK_SCANNED: ${{ needs.ci.outputs.leak_scanned }}'
# shellcheck disable=SC2016
ISSUE_ENV='CI_RESULT: ${{ needs.ci.result }}
GH_TOKEN: ${{ github.token }}
LEAK_SCANNED: ${{ needs.ci.outputs.leak_scanned }}
VERDICT: ${{ steps.verdict.outcome }}'

# parse FILE JOB: one tagged line per line of that job. `H|` the line naming it,
# `J|` a key of the job, `D|key|` a further line of one, `T|n|` a key of step n, `E|n|` a line of its
# `env:`, `B|n|` a line of its `run: |` block, `C|n|key|` a further line of any
# other step key, `X|` a line that is none of these. A job is a key at indent 2,
# its keys at indent 4, its steps at 6 and their keys at 8. CRs are stripped: a
# Windows checkout has them.
parse() {
  tr -d '\r' < "$1" \
    | awk -v job="$2" '
        function rtrim(s) { sub(/[ \t]+$/, "", s); return s }
        /^[^ #]/ { in_job = 0; run = 0; next }
        /^  [^ #]/ { in_job = ($0 ~ ("^  " job ":[ \t]*(#.*)?$")); run = 0; if (in_job) print "H|" substr($0, 3); next }
        !in_job { next }
        run && (/^          / || /^[ \t]*$/) { sub(/^          /, ""); print "B|" n "|" $0; next }
        { run = 0 }
        /^[ \t]*(#.*)?$/ { next }
        /^    [^ ]/ { line = rtrim(substr($0, 5)); jkey = line; sub(/:.*/, "", jkey); print "J|" line; next }
        jkey == "steps" && (/^      - [^ ]/ || (n && /^        [^ ]/)) {
          if (/^      - /) n++
          line = rtrim(substr($0, 9)); skey = line; sub(/:.*/, "", skey)
          print "T|" n "|" line
          if (line ~ /^run:[ \t]*[|]$/) run = 1
          next
        }
        jkey == "steps" && n && /^          / {
          if (skey == "env") print "E|" n "|" rtrim(substr($0, 11))
          else print "C|" n "|" skey "|"
          next
        }
        jkey != "steps" && /^      / { print "D|" jkey "|" rtrim(substr($0, 7)); next }
        { print "X|" $0 }
      '
}

# ids TAGGED: `n|id` for every step that has an id. The one place an id is read.
ids() { sed -n 's/^T|\([0-9]*\)|id:[[:space:]]*/\1|/p' "$1" | sed 's/[[:space:]]*#.*$//'; }

# step_no TAGGED ID: the number of each step with that id.
step_no() { ids "$1" | awk -F'|' -v id="$2" '$2 == id { print $1 }'; }

# step_id TAGGED N: the id of step n.
step_id() { ids "$1" | sed -n "s/^$2|//p"; }

refuse() { echo "smoke-verdict: refused: $1" >&2; exit 2; }

# has LIST WORD: WORD is one of the space-separated words of LIST.
has() {
  case $2 in ''|*' '*) return 1 ;; esac
  case " $1 " in *" $2 "*) return 0 ;; esac
  return 1
}

# block TAGGED FILE ID OUT: keep the `run: |` block of the one step with that id.
block() {
  local n
  n=$(step_no "$1" "$3")
  case $n in
    ''|*[!0-9]*) refuse "expected exactly one step with \`id: $3\` in $2" ;;
  esac
  sed -n "s/^B|$n|//p" "$1" > "$4"
  grep -q '[^[:space:]]' "$4" || refuse "the \`$3\` step of $2 has no \`run: |\` block — nothing to test"
}

# allow LIST SUBJECT KEY [WHERE]: refuse a key that is not on its allowlist.
allow() {
  has "$1" "$3" || refuse "$2 \`$3\`${4-}, which is not on this suite's allowlist ($1)"
}

# no_expr BLOCKFILE SUBJECT: refuse a `${{` in a `run:` block.
no_expr() {
  # shellcheck disable=SC2016
  ! grep -qF '${{' "$1" \
    || refuse "$2 has \`\${{\` in its \`run:\` block: GitHub fills it in before the shell sees it, so this suite would not test what runs. Pass the value through \`env:\`"
}

# check_step N ID KEYS ENV: step N of the `report` job, whose id is ID, has no
# key beyond KEYS, exactly ENV as its `env:`, and a `run:` block to extract with
# no `${{` in it. Reads `contract`'s f and t.
check_step() {
  local n=$1 id=$2 allowed=$3 want=$4 line got
  while IFS= read -r line; do
    allow "$allowed" "the \`$id\` step of $f has the key" "${line%%:*}"
  done < <(sed -n "s/^T|$n|//p" "$t")
  got=$(sed -n "s/^E|$n|//p" "$t" | LC_ALL=C sort)
  [ "$got" = "$want" ] \
    || refuse "the \`$id\` step's \`env:\` in $f is not the one this suite tests. Wanted:"$'\n'"$want"$'\n'"Found:"$'\n'"$got"
  block "$t" "$f" "$id" "$F/$id.check"
  no_expr "$F/$id.check" "the \`$id\` step of $f"
}

# contract FILE TAGGED: what the header says of the `report` job. Exits 2 with
# the reason, so call it in a subshell to test a refusal.
contract() {
  local f=$1 t=$2 line key v n steps id top
  top=$(tr -d '\r' < "$f" | grep '^[^[:space:]#]')
  while IFS= read -r line; do
    # A here-string gives one empty line for an empty `top`.
    [ -n "$line" ] || continue
    allow "$TOP_KEYS" "$f has the top-level key" "${line%%:*}"
  done <<< "$top"

  parse "$f" report > "$t" || refuse "cannot read $f"
  grep -q '^J|' "$t" || refuse "$f has no \`report\` job laid out as this suite reads one"
  # Before the rules below, which would report a commented line as some other
  # fault: top-level keys, then every key line of the job.
  v=$({ printf '%s\n' "$top"
        sed -n -e 's/^[HJ]|//p' -e 's/^D|[^|]*|//p' -e 's/^[TE]|[0-9]*|//p' "$t"; } | grep '[[:space:]]#' | head -n 1)
  [ -z "$v" ] || refuse "$f has a comment after a key (\`$v\`): comments go above a key, never after it"
  v=$(sed -n 's/^X|//p' "$t" | head -n 1)
  [ -z "$v" ] || refuse "the \`report\` job of $f has a line this suite cannot place: \`$v\`"
  while IFS= read -r line; do
    key=${line%%:*}
    allow "$JOB_KEYS" "the \`report\` job of $f has the key" "$key"
    if [ "$key" = if ]; then
      [ "$line" = 'if: always()' ] \
        || refuse "the \`report\` job of $f has \`$line\`; its \`if:\` must be exactly always(), or a failed \`ci\` can leave no verdict"
    fi
  done < <(sed -n 's/^J|//p' "$t")
  grep -qxF 'J|if: always()' "$t" || refuse "the \`report\` job of $f has no \`if: always()\`, so a failed \`ci\` skips the verdict"
  while IFS='|' read -r _ key _; do
    has "$NESTED_JOB_KEYS" "$key" || refuse "the \`report\` job of $f continues \`$key:\` onto another line"
  done < <(grep '^D|' "$t")
  while IFS='|' read -r _ _ key _; do
    refuse "the \`report\` job of $f continues a step's \`$key:\` onto another line"
  done < <(grep '^C|' "$t")

  if ! grep -qx 'J|permissions:' "$t" || [ "$(sed -n 's/^D|permissions|//p' "$t" | LC_ALL=C sort)" != "$JOB_PERMISSIONS" ]; then
    refuse "the \`report\` job of $f must have exactly these permissions, one to a line: ${JOB_PERMISSIONS//$'\n'/ and }"
  fi
  # A block, so that its keys are lines of their own and each is read below.
  if ! grep -qx 'J|concurrency:' "$t" || ! grep -q '^D|concurrency|group: ' "$t"; then
    refuse "the \`report\` job of $f must have \`concurrency:\` as a block with a \`group:\`, one key to a line: without it two runs can both find no issue and open one"
  fi
  while IFS= read -r line; do
    key=${line%%:*}
    allow "$CONCURRENCY_KEYS" "the \`report\` job of $f has the key" "$key" " under \`concurrency:\`"
    # False, or a later run cancels a report part way through closing.
    if [ "$key" = cancel-in-progress ] && [ "$line" != 'cancel-in-progress: false' ]; then
      refuse "the \`report\` job of $f has \`$line\`; it must be false, or a report can be cancelled part way through closing"
    fi
  done < <(sed -n 's/^D|concurrency|//p' "$t")

  ! grep -q '^T|[0-9]*|uses:' "$t" || refuse "the \`report\` job of $f has a \`uses:\` step; the job runs nothing but the two blocks tested here"
  for id in verdict issue; do
    [ "$(step_no "$t" "$id" | grep -c .)" -le 1 ] || refuse "the \`report\` job of $f has two steps with \`id: $id\`"
  done
  steps=$(awk -F'|' '$1 == "T" { n = $2 } END { print n + 0 }' "$t")
  id=$(step_id "$t" 1)
  [ "$id" = verdict ] \
    || refuse "the first step of the \`report\` job of $f is not \`id: verdict\` (its id is \`$id\`): a step before it could change what it reads"
  n=2
  while [ "$n" -le "$steps" ]; do
    id=$(step_id "$t" "$n")
    [ "$id" = issue ] || refuse "step $n of the \`report\` job of $f has the id \`$id\`; only \`verdict\` and then \`issue\` may be there"
    n=$((n + 1))
  done
  [ "$steps" -ge 2 ] || refuse "the \`report\` job of $f has no \`id: issue\` step, so a failure opens nothing"

  check_step 1 verdict "$VERDICT_KEYS" "$VERDICT_ENV"
  check_step 2 issue "$ISSUE_KEYS" "$ISSUE_ENV"
  grep -qxF 'T|2|if: always()' "$t" \
    || refuse "the \`issue\` step of $f must have \`if: always()\` exactly, or it is skipped after the failed verdict it exists to report"
  grep -qxF 'T|2|shell: bash' "$t" \
    || refuse "the \`issue\` step of $f must have \`shell: bash\` exactly: this suite runs it with the flags that gives"
}

# scan_block FILE OUT: keep the leak job's scan block, under the same `${{` rule
# as the `report` job's two.
scan_block() {
  parse "$1" leak-check > "$F/scan.tagged"
  block "$F/scan.tagged" "$1" scan "$2"
  no_expr "$2" "the leak job's \`scan\` step in $1"
}

contract "$src" "$F/report.tagged"
R="$F/report.sh"
I="$F/issue.sh"
S="$F/scan.sh"
block "$F/report.tagged" "$src" verdict "$R"
block "$F/report.tagged" "$src" issue "$I"
scan_block "$ci_src" "$S"

pass=0; fail=0
ok() { echo "ok   $1"; pass=$((pass + 1)); }
ko() { echo "FAIL $1: $2"; fail=$((fail + 1)); }

# run_case RESULT SCANNED EVENT WANT
# WANT: pass (ok line only) | notice (notice and ok line) | result (the result
# error) | scan (the scan error) | both (those two) | unknown (the result error
# and the scan-unknown error) | result-notice (the result error and the notice)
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
    result|result-notice) want_rc=1; errors=1; [[ $out == *"$e_result"* ]] || why+="no result error; " ;;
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
  if [ "$want" = notice ] || [ "$want" = result-notice ]; then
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
# Only exactly `false` is a skip: anything else is a broken output.
run_case success '' pull_request scan
run_case success yes pull_request scan
# A skipped scan does not excuse a failed `ci`.
run_case failure false pull_request result-notice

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
  out=$(cd "$d" && env -i PATH="$PATH" HOME="$d" GITHUB_WORKSPACE="$d" \
    BLOCKLIST="$blocklist" RUNNER_TEMP="$d/tmp" GITHUB_OUTPUT="$d/output" \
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

# The stand-in for gh: it takes `gh api` with the flags the issue step uses and
# refuses anything else, records one line per call in $GH_DIR/calls and keeps
# what each write sent. It answers the lookup by running the step's own --jq
# filter over $GH_DIR/page*.json, one page unless the call paginates, as gh does,
# and the head lookup with GH_HEAD. It takes the CRs off jq's output, which gh
# does not write and a Windows jq does. GH_FAIL names the kind of call that fails.
mkdir "$F/bin" || { echo "smoke-verdict: cannot make $F/bin" >&2; exit 2; }
cat > "$F/bin/gh" <<'STUB'
#!/usr/bin/env bash
bad() { echo "unexpected $url" >> "$GH_DIR/calls"; echo "stub gh: unexpected $1" >&2; exit 64; }
url='' method='' filter='' paginate=0 title='' body='' state='' reason=''
[ "$1" = api ] || bad "command: $*"
shift
while [ $# -gt 0 ]; do
  case $1 in
    --paginate) paginate=1 ;;
    --silent) ;;
    --jq) filter=$2; shift ;;
    -X) method=$2; shift ;;
    -f)
      case $2 in
        title=*) title=${2#title=} ;;
        body=*) body=${2#body=} ;;
        state=*) state=${2#state=} ;;
        state_reason=*) reason=${2#state_reason=} ;;
        *) bad "field $2" ;;
      esac
      shift ;;
    -*) bad "flag $1" ;;
    *) url=$1 ;;
  esac
  shift
done
record() {
  echo "$1" >> "$GH_DIR/calls"
  if [ "$GH_FAIL" = "${1%% *}" ]; then echo "stub gh: the ${1%% *} fails" >&2; exit 1; fi
}
# filtered JSON-FILE: the file through the call's --jq filter.
filtered() {
  local o
  o=$(jq -r "$filter" "$1") || exit 1
  [ -z "$o" ] || printf '%s\n' "${o//$'\r'/}"
}
base="repos/$GITHUB_REPOSITORY/issues"
case $url in
  "repos/$GITHUB_REPOSITORY/commits/"*)
    [ "$filter" = .sha ] && [ -z "$method$title$body$state" ] || bad "head lookup"
    record "head ${url#"repos/$GITHUB_REPOSITORY/commits/"}"
    printf '{"sha":"%s"}\n' "$GH_HEAD" > "$GH_DIR/head.json"
    filtered "$GH_DIR/head.json" ;;
  "$base?state=open&per_page=100")
    [ -n "$filter" ] && [ -z "$method$title$body$state" ] || bad "lookup"
    record lookup
    for page in "$GH_DIR"/page*.json; do
      filtered "$page"
      [ "$paginate" = 1 ] || break
    done ;;
  "$base")
    [ -n "$title" ] && [ -n "$body" ] && [ -z "$method" ] || bad "create"
    printf '%s' "$title" > "$GH_DIR/title"
    printf '%s\n' "$body" > "$GH_DIR/body.create"
    record create ;;
  "$base"/*/comments)
    n=${url#"$base"/}; n=${n%/comments}
    [ -n "$body" ] && [ -z "$method$title" ] || bad "comment"
    printf '%s\n' "$body" > "$GH_DIR/body.$n"
    record "comment $n" ;;
  "$base"/*)
    [ "$method" = PATCH ] && [ "$state" = closed ] && [ -z "$title$body" ] || bad "update"
    record "close ${url#"$base"/} $reason" ;;
  *) bad "url $url" ;;
esac
STUB
chmod +x "$F/bin/gh" || { echo "smoke-verdict: cannot make the gh stub runnable" >&2; exit 2; }

# issue NUMBER TITLE LOGIN [PR]: one issue as the list endpoint gives it, which
# adds a `pull_request` key to a pull request and to nothing else. jq writes it,
# since a title may hold a quote or a backslash.
issue() {
  jq -cn --argjson number "$1" --arg title "$2" --arg login "$3" --arg pr "${4-}" \
    '{number: $number, title: $title, user: {login: $login}} + (if $pr == "" then {} else {pull_request: {}} end)'
}

main_title='Scheduled smoke run failed'
topic_title='Scheduled smoke run failed (refs/heads/topic)'
bot='github-actions[bot]'
planted='planted-blocklist-pattern'
token='stub-token-7f3a9c'
sha=0123456789abcdef0123456789abcdef01234567
newer=fedcba9876543210fedcba9876543210fedcba98

# issue_case NAME VERDICT EVENT REF MATCHES FAIL WANT_RC WANT_TITLE WANT_CALLS WANT_TEXT
# MATCHES: how many open issues are this ref's (none | one, on the second page |
# two, one on each), or otherbot: none, and another bot's issue with the title.
# Beside them the first page always holds what must be left
# alone: another author's issue and a pull request with the same title, a longer
# title, and the other ref's issue. WANT_CALLS is the calls in order, joined by
# `;`. WANT_TEXT is what the output must say. Before a call, head_sha=<text> says
# what the head lookup answers (without it, the commit the run checked), and
# leak=<value> what LEAK_SCANNED holds, with leak_shown=<word> for the body where
# that differs. Every body sent must be exactly the expected lines.
n_issue=0
issue_case() {
  local name="issue step: $1" verdict=$2 event=$3 ref=$4 matches=$5 gh_fail=$6 want_rc=$7 title=$8 want=$9 text=${10}
  local d out rc calls first other why='' page1 page2='' f head=${head_sha-$sha} scanned=${leak-true}
  local shown=${leak_shown-$scanned}
  n_issue=$((n_issue + 1)); d="$F/issue-$n_issue"
  mkdir -p "$d" || { echo "smoke-verdict: cannot make $d" >&2; exit 2; }
  if [ "$title" = "$main_title" ]; then other=$topic_title; else other=$main_title; fi
  page1="$(issue 91 "$title" someone),$(issue 92 "$title" "$bot" pr),$(issue 93 "$title (old)" "$bot"),$(issue 94 "$other" "$bot")"
  case $matches in
    none) ;;
    one) page2=$(issue 12 "$title" "$bot") ;;
    two) page1="$page1,$(issue 11 "$title" "$bot")"; page2=$(issue 12 "$title" "$bot") ;;
    otherbot) page2=$(issue 95 "$title" 'dependabot[bot]') ;;
    *) why+="unknown matches $matches; " ;;
  esac
  printf '[%s]\n' "$page1" > "$d/page1.json"
  printf '[%s]\n' "$page2" > "$d/page2.json"
  : > "$d/calls"
  # The flags are what `shell: bash` gives a step. LEAK_BLOCKLIST stands for a
  # secret within the step's reach: nothing it writes or prints may hold it.
  out=$(cd "$d" && env -i PATH="$F/bin:$PATH" HOME="$d" GITHUB_WORKSPACE="$d" GH_DIR="$d" GH_FAIL="$gh_fail" \
    GH_HEAD="$head" GH_TOKEN="$token" VERDICT="$verdict" CI_RESULT=ci-result-here LEAK_SCANNED="$scanned" \
    LEAK_BLOCKLIST="$planted" BLOCKLIST="$planted" \
    GITHUB_EVENT_NAME="$event" GITHUB_REF="$ref" GITHUB_REPOSITORY=owner/repo GITHUB_SHA="$sha" \
    GITHUB_SERVER_URL=https://github.example GITHUB_RUN_ID=42 \
    bash --noprofile --norc -eo pipefail "$I" 2>&1); rc=$?
  calls=$(tr '\n' ';' < "$d/calls"); calls=${calls%;}
  [ "$rc" -eq "$want_rc" ] || why+="exit $rc, wanted $want_rc; "
  [ "$calls" = "$want" ] || why+="gh calls were '$calls', wanted '$want'; "
  [[ $out == *"$text"* ]] || why+="output does not say '$text'; "
  [[ $out != *"$planted"* ]] || why+="the output holds the secret; "
  [[ $out != *"$token"* ]] || why+="the output holds the token; "
  if [[ ";$want;" == *';create;'* ]]; then
    [ "$(cat "$d/title" 2>/dev/null)" = "$title" ] || why+="opened the title '$(cat "$d/title" 2>/dev/null)', wanted '$title'; "
  fi
  if [ "$verdict" = success ]; then first='The smoke run passed again.'; else first='The smoke run failed.'; fi
  # Exact, so that nothing more, a secret or the token included, can ride along.
  printf '%s\n' "$first" '' '~~~' "verdict: $verdict" "ci: ci-result-here" "leak_scanned: '$shown'" \
    "ref: $ref" "commit: $sha" '~~~' '' "run: https://github.example/owner/repo/actions/runs/42" > "$d/want.body"
  for f in "$d"/body.*; do
    [ -e "$f" ] || continue
    cmp -s "$d/want.body" "$f" || why+="${f##*/} is not the expected body: $(diff "$d/want.body" "$f"); "
  done
  if [ -z "$why" ]; then ok "$name"; else ko "$name" "${why}exit $rc, output: $out"; fi
}

main=refs/heads/main
topic=refs/heads/topic
at_main="head $main"
at_topic="head $topic"
issue_case "red with no issue opens one" failure schedule $main none '' 0 "$main_title" "$at_main;lookup;create" "opened the issue '$main_title'"
issue_case "red with an issue comments on it, from a later page" failure schedule $main one '' 0 "$main_title" "$at_main;lookup;comment 12" "commented on issue #12"
issue_case "red with two comments on both" failure workflow_dispatch $main two '' 0 "$main_title" "$at_main;lookup;comment 11;comment 12" "commented on issue #12"
issue_case "green comments on and closes every one" success schedule $main two '' 0 "$main_title" \
  "$at_main;lookup;comment 11;close 11 completed;comment 12;close 12 completed" "closed issue #12"
issue_case "green with no issue writes nothing" success schedule $main none '' 0 "$main_title" "$at_main;lookup" "no issue is open for this ref"
issue_case "a cancelled verdict is a failure" cancelled schedule $main none '' 0 "$main_title" "$at_main;lookup;create" "opened the issue"
issue_case "a skipped verdict is a failure" skipped schedule $main one '' 0 "$main_title" "$at_main;lookup;comment 12" "commented on issue #12"
issue_case "another bot's issue with the title is not ours" failure schedule $main otherbot '' 0 "$main_title" "$at_main;lookup;create" \
  "opened the issue '$main_title'"
issue_case "an empty verdict is a failure" '' schedule $main none '' 0 "$main_title" "$at_main;lookup;create" "opened the issue"
issue_case "a branch opens its own titled issue" failure workflow_dispatch $topic none '' 0 "$topic_title" "$at_topic;lookup;create" "opened the issue '$topic_title'"
issue_case "a branch that passes closes only its own" success workflow_dispatch $topic one '' 0 "$topic_title" \
  "$at_topic;lookup;comment 12;close 12 completed" "closed issue #12"
issue_case "only exactly main has the plain title" failure workflow_dispatch refs/heads/main-2 none '' 0 \
  "$main_title (refs/heads/main-2)" 'head refs/heads/main-2;lookup;create' "opened the issue"
issue_case "a tag is a ref of its own" failure workflow_dispatch refs/tags/main none '' 0 \
  "$main_title (refs/tags/main)" 'head refs/tags/main;lookup;create' "opened the issue"
# A ref name is somebody's choice. Markdown in it stays inside the fence, a quote
# or a backslash must not reach the jq program, and what a URL or gh would read
# as something else is encoded in the head lookup, every occurrence.
hostile='refs/heads/a`@x'
issue_case "a ref with a backtick and a mention stays fenced" failure workflow_dispatch "$hostile" none '' 0 \
  "$main_title ($hostile)" "head $hostile;lookup;create" "opened the issue"
quoted='refs/heads/a"b\c'
issue_case "a ref with a quote and a backslash is matched as written" failure workflow_dispatch "$quoted" one '' 0 \
  "$main_title ($quoted)" "head $quoted;lookup;comment 12" "commented on issue #12"
issue_case "a ref with # and % is looked up as itself" failure workflow_dispatch 'refs/heads/a#1#%%' none '' 0 \
  "$main_title (refs/heads/a#1#%%)" 'head refs/heads/a%231%23%25%25;lookup;create' "opened the issue"
issue_case "a ref with braces is not filled in by gh" failure workflow_dispatch 'refs/heads/{owner}{repo}' none '' 0 \
  "$main_title (refs/heads/{owner}{repo})" 'head refs/heads/%7Bowner%7D%7Brepo%7D;lookup;create' "opened the issue"

# A long title is cut by characters and ends in a hash of the whole ref. The
# hashes are written out: sha256 of each ref, so that the step is not checked
# against its own arithmetic. 206 and `x` * 206 fill it to 245 characters.
e206=$(printf 'é%.0s' {1..206}); x206=$(printf 'x%.0s' {1..206})
long=refs/heads/$(printf 'é%.0s' {1..300})
issue_case "a long title is cut on a character" failure workflow_dispatch "$long" none '' 0 \
  "$main_title (refs/heads/$e206 [6608fc59]" "head $long;lookup;create" "opened the issue"
long=refs/heads/$(printf 'x%.0s' {1..300})
issue_case "a long ref's title ends in its hash" failure workflow_dispatch "${long}a" none '' 0 \
  "$main_title (refs/heads/$x206 [153e234f]" "head ${long}a;lookup;create" "opened the issue"
issue_case "a ref differing past the cut has its own title" failure workflow_dispatch "${long}b" one '' 0 \
  "$main_title (refs/heads/$x206 [3fbc9385]" "head ${long}b;lookup;comment 12" "commented on issue #12"

# The threshold itself. `Scheduled smoke run failed (refs/heads/)` is 40
# characters, so a branch name of 216 makes a title of 256, the longest left
# whole, and one of 217 the shortest that is cut.
x216=$(printf 'x%.0s' {1..216})
t256="$main_title (refs/heads/$x216)"
issue_case "a title of 256 characters is not cut" failure workflow_dispatch "refs/heads/$x216" none '' 0 \
  "$t256" "head refs/heads/$x216;lookup;create" "opened the issue '$t256'"
t257="$main_title (refs/heads/$x206 [c0bd3c08]"
issue_case "a title of 257 characters is cut" failure workflow_dispatch "refs/heads/${x216}x" none '' 0 \
  "$t257" "head refs/heads/${x216}x;lookup;create" "opened the issue '$t257'"

leak=false issue_case "the body says a skipped scan" failure schedule $main none '' 0 "$main_title" "$at_main;lookup;create" "opened the issue"
leak='' issue_case "the body says an unknown scan" failure schedule $main none '' 0 "$main_title" "$at_main;lookup;create" "opened the issue"
leak=$'true\n~~~\n@somebody' leak_shown=other issue_case "any other scan value is not repeated" failure schedule $main none '' 0 \
  "$main_title" "$at_main;lookup;create" "opened the issue"

# `repository_dispatch` ends as `workflow_dispatch` does, and is not on the list.
for event in pull_request pull_request_target workflow_run repository_dispatch; do
  for verdict in failure success; do
    issue_case "a $event run touches nothing, $verdict" "$verdict" "$event" refs/pull/1/merge one '' 0 "$main_title" '' \
      "a $event run does not touch issues"
  done
done
# A temporary commit that adds push to the step's allowlist, to try it on a
# branch, drops this case with it.
issue_case "a push run touches nothing" failure push $main one '' 0 "$main_title" '' "a push run does not touch issues"

moved="::notice::smoke: $main is at $newer now, not at $sha, which this run checked"
head_sha=$newer issue_case "a moved ref: a green run closes nothing" success schedule $main one '' 0 "$main_title" "$at_main" \
  "$moved: this pass says nothing about the newer commit, so no issue is commented on or closed."
head_sha=$newer issue_case "a moved ref: a red run still comments" failure schedule $main one '' 0 "$main_title" "$at_main;lookup;comment 12" \
  "$moved: the failure is filed all the same, naming the commit it checked."
head_sha=$newer issue_case "a moved ref: a red run still opens" failure schedule $main none '' 0 "$main_title" "$at_main;lookup;create" \
  "$moved: the failure is filed all the same, naming the commit it checked."
unread="::error::smoke: could not read the head of $main, so no issue was touched."
issue_case "a failed head lookup fails, green, and writes nothing" success schedule $main one head 1 "$main_title" "$at_main" "$unread"
head_sha='' issue_case "an empty head is a failed lookup, green" success schedule $main one '' 1 "$main_title" "$at_main" "$unread"
head_sha=0123abc issue_case "a short head is a failed lookup, green" success schedule $main one '' 1 "$main_title" "$at_main" "$unread"
# Only a close needs the head, so an unread one must not lose a failure.
warned="::warning::smoke: could not read the head of $main, so whether it has moved is unknown: the failure is filed all the same, naming the commit it checked."
issue_case "a failed head lookup, red, still opens" failure schedule $main none head 0 "$main_title" "$at_main;lookup;create" "$warned"
issue_case "a failed head lookup, red, still comments" failure schedule $main one head 0 "$main_title" "$at_main;lookup;comment 12" "$warned"
head_sha='' issue_case "an empty head, red, still opens" failure schedule $main none '' 0 "$main_title" "$at_main;lookup;create" "$warned"
head_sha=0123abc issue_case "a short head, red, still comments" failure schedule $main one '' 0 "$main_title" "$at_main;lookup;comment 12" "$warned"
# Only 40 lowercase hex digits are a commit id. Each of these is one step off,
# and taken for one it would read as a ref that has moved.
for shape in "39 hex digits:${sha%?}" "41 hex digits:${sha}0" \
  "40 uppercase hex digits:0123456789ABCDEF0123456789ABCDEF01234567" \
  "40 characters, one not hex:g123456789abcdef0123456789abcdef01234567"; do
  head_sha=${shape#*:} issue_case "a head of ${shape%%:*} is no commit id, green" success schedule $main one '' 1 \
    "$main_title" "$at_main" "$unread"
  head_sha=${shape#*:} issue_case "a head of ${shape%%:*} is no commit id, red" failure schedule $main none '' 0 \
    "$main_title" "$at_main;lookup;create" "$warned"
done
issue_case "a failed lookup fails, red, and writes nothing" failure schedule $main one lookup 1 "$main_title" "$at_main;lookup" \
  "::error::smoke: could not list the open issues"
issue_case "a failed lookup fails, green, and writes nothing" success schedule $main one lookup 1 "$main_title" "$at_main;lookup" \
  "::error::smoke: could not list the open issues"
issue_case "a failed create fails the step" failure schedule $main none create 1 "$main_title" "$at_main;lookup;create" \
  "::error::smoke: could not open the issue."
issue_case "a failed comment fails the step, closing nothing" success schedule $main two comment 1 "$main_title" "$at_main;lookup;comment 11" \
  "::error::smoke: could not comment on issue #11."
issue_case "a failed comment fails the step on a failure too" failure schedule $main two comment 1 "$main_title" "$at_main;lookup;comment 11" \
  "::error::smoke: could not comment on issue #11."
issue_case "a failed close fails the step" success schedule $main one close 1 "$main_title" "$at_main;lookup;comment 12;close 12 completed" \
  "::error::smoke: could not close issue #12."

# The refusals: each a copy of smoke.yml with one edit, which `contract` must
# turn away with that reason. The copy holds the top level and then the `report`
# job alone, so that an anchor or an appended step cannot land in another job
# wherever smoke.yml puts it.
tr -d '\r' < "$src" | awk '
  /^[^ #]/ { in_jobs = ($0 ~ /^jobs:/); if (in_jobs) { jobs = $0; next } }
  !in_jobs { print; next }
  /^  [^ #]/ { in_report = ($0 ~ /^  report:[ \t]*(#.*)?$/) }
  in_report { report = report $0 "\n" }
  END { print jobs; printf "%s", report }' > "$F/src.yml"

# edit MODE ANCHOR TEXT [NTH]: the copy (or EDIT_SRC), edited at the NTH (first)
# line that is exactly ANCHOR. MODE: before | after | replace | cut (the anchor
# and all after it) | swap (TEXT for the anchor and the line after it) | end
# (TEXT after the last line; no anchor).
edit() {
  awk -v mode="$1" -v anchor="$2" -v text="$3" -v nth="${4:-1}" '
    skip { skip = 0; next }
    mode != "end" && $0 == anchor && ++seen == nth {
      if (mode == "cut") exit
      if (mode == "swap") { print text; skip = 1; next }
      if (mode == "before") { print text; print }
      else if (mode == "after") { print; print text }
      else if (mode == "replace") print text
      next
    }
    { print }
    END { if (mode == "end") print text }' "${EDIT_SRC:-$F/src.yml}"
}

# refusal NAME MESSAGE MODE ANCHOR TEXT [NTH]
# Before a call, EDIT_SRC=<file> edits that file instead of smoke.yml's copy, and
# CHECK=<function> is what must refuse it, in place of `contract`. Its second
# argument is a scratch file that it writes.
refusal() {
  local name="refuses $1" msg=$2 m="$F/mutant.yml" from=${EDIT_SRC:-smoke.yml} out rc
  shift 2
  edit "$@" > "$m"
  if cmp -s "$m" "${EDIT_SRC:-$F/src.yml}"; then ko "$name" "the edit did not apply: ${from##*/} has no line '$2'"; return; fi
  out=$("${CHECK:-contract}" "$m" "$F/mutant.tagged" 2>&1); rc=$?
  if [ "$rc" -eq 2 ] && [[ $out == *"smoke-verdict: refused: "*"$msg"* ]]; then ok "$name"
  else ko "$name" "exit $rc, wanted 2 and '$msg', output: $out"; fi
}

# accepts NAME MODE ANCHOR TEXT: the copy with that edit must pass `contract`.
# With MODE `end` and no TEXT it is the copy itself, without which a refusal
# could be met by a fault the copy already had.
accepts() {
  local name="accepts $1" m="$F/mutant.yml" out rc
  shift
  edit "$@" > "$m"
  out=$(contract "$m" "$F/mutant.tagged" 2>&1); rc=$?
  if [ "$rc" -eq 0 ]; then ok "$name"; else ko "$name" "exit $rc, wanted 0, output: $out"; fi
}

# The single quotes are the point: backticks and ${{ }} are literal text here.
# shellcheck disable=SC2016
refusals() {
  local vid='        id: verdict' iid='        id: issue' jif='    if: always()' sif='        if: always()'
  local shell='        shell: bash' list="which is not on this suite's allowlist"

  refusal "if: on the verdict step" "has the key \`if\`, $list ($VERDICT_KEYS)" after "$vid" '        if: false'
  refusal "continue-on-error on the verdict step" "has the key \`continue-on-error\`, $list" after "$vid" '        continue-on-error: true'
  refusal "shell: on the verdict step" "has the key \`shell\`, $list ($VERDICT_KEYS)" after "$vid" '        shell: sh'
  refusal "a re-cased key" "has the key \`If\`, $list" after "$vid" '        If: false'
  refusal "a quoted key" "has the key \`\"if\"\`, $list" after "$vid" '        "if": false'
  refusal "a merge key" "has the key \`<<\`, $list" after "$vid" '        <<: *defaults'
  refusal "an explicit key" "has the key \`? if\`, $list" after "$vid" $'        ? if\n        : false'
  refusal "two allowed words as one key" "has the key \`name id\`, $list" after "$vid" '        name id: x'
  refusal "continue-on-error on the issue step" "has the key \`continue-on-error\`, $list ($ISSUE_KEYS)" \
    after "$iid" '        continue-on-error: true'

  refusal "a step before the verdict" 'is not `id: verdict` (its id is `first`)' \
    after '    steps:' $'      - name: first\n        id: first\n        run: echo'
  refusal "a verdict step with no id" 'is not `id: verdict` (its id is ``)' replace "$vid" ''
  refusal "a uses: step" 'has a `uses:` step' end '' '      - uses: actions/checkout@v4'
  refusal "a third step" 'step 3 of the `report` job' end '' $'      - name: extra\n        id: extra\n        run: echo'
  refusal "a second id: verdict" 'two steps with `id: verdict`' end '' $'      - id: verdict\n        run: echo'
  refusal "a second id: issue" 'two steps with `id: issue`' end '' $'      - id: issue\n        run: echo'
  refusal "no issue step" 'has no `id: issue` step' cut '      - name: open, comment on or close the failure issue' ''
  refusal "a step with no run block" 'the `issue` step of '"$F"'/mutant.yml has no `run: |` block' cut '        run: |' '' 2
  refusal "a line out of place" 'has a line this suite cannot place' after '    steps:' '      -'
  refusal "no report job" 'has no `report` job' replace '  report:' '  reports:'

  refusal "a job key off the list" "has the key \`continue-on-error\`, $list ($JOB_KEYS)" after "$jif" '    continue-on-error: true'
  refusal "another job if:" 'its `if:` must be exactly always()' replace "$jif" '    if: success()'
  refusal "no job if:" 'has no `if: always()`' replace "$jif" ''
  refusal "a continued job if:" 'continues `if:` onto another line' after "$jif" '      && false'
  refusal "top-level defaults:" "has the top-level key \`defaults\`, $list ($TOP_KEYS)" before 'jobs:' $'defaults:\n  run:\n    shell: sh'
  refusal "top-level env:" "has the top-level key \`env\`, $list" before 'jobs:' $'env:\n  CI_RESULT: success'

  refusal "another issue if:" 'must have `if: always()` exactly' replace "$sif" '        if: success()'
  refusal "no issue if:" 'must have `if: always()` exactly' replace "$sif" ''
  refusal "another issue shell:" 'must have `shell: bash` exactly' replace "$shell" '        shell: sh'
  refusal "no issue shell:" 'must have `shell: bash` exactly' replace "$shell" ''
  refusal "a continued step value" "continues a step's \`if:\` onto another line" after "$sif" '          && false'

  refusal "a hard-wired CI_RESULT" 'the `verdict` step'"'"'s `env:`' \
    replace '          CI_RESULT: ${{ needs.ci.result }}' '          CI_RESULT: success'
  refusal "LEAK_SCANNED from the secret" 'the `verdict` step'"'"'s `env:`' \
    replace '          LEAK_SCANNED: ${{ needs.ci.outputs.leak_scanned }}' '          LEAK_SCANNED: ${{ secrets.LEAK_BLOCKLIST }}'
  refusal "another variable for the verdict" 'the `verdict` step'"'"'s `env:`' after '        env:' '          BASH_ENV: x'
  refusal "a hard-wired VERDICT" 'the `issue` step'"'"'s `env:`' \
    replace '          VERDICT: ${{ steps.verdict.outcome }}' '          VERDICT: success'

  refusal "an expression in the verdict block" 'the `verdict` step of '"$F"'/mutant.yml has `${{` in its `run:` block' \
    after '          rc=0' '          [ "${{ github.event_name }}" != schedule ] || rc=1'
  refusal "an expression in the issue block" 'the `issue` step of '"$F"'/mutant.yml has `${{` in its `run:` block' \
    after '          fail() { echo "::error::smoke: $1"; exit 1; }' "          : '\${{ secrets.LEAK_BLOCKLIST }}'"

  refusal "a wider permission" 'must have exactly these permissions' after '      contents: read' '      actions: write'
  refusal "no issues permission" 'must have exactly these permissions' replace '      issues: write' ''
  refusal "no contents permission" 'must have exactly these permissions' replace '      contents: read' ''
  refusal "permissions on one line" 'must have exactly these permissions' replace '    permissions:' '    permissions: write-all'
  local con='    concurrency:' block='must have `concurrency:` as a block with a `group:`'
  refusal "no concurrency" "$block" swap "$con" ''
  refusal "concurrency with no group" "$block" swap "$con" $'    concurrency:\n      cancel-in-progress: false'
  refusal "concurrency on one line" "$block" swap "$con" '    concurrency: {group: x, cancel-in-progress: true}'
  # Its group is on a line of its own, and what it hides is not.
  refusal "a mapping opened on the concurrency line" "$block" swap "$con" \
    $'    concurrency: {cancel-in-progress: true,\n      group: x}'
  refusal "another concurrency key" "has the key \`\"cancel-in-progress\"\` under \`concurrency:\`, $list ($CONCURRENCY_KEYS)" \
    after "$con" '      "cancel-in-progress": true'
  refusal "cancel-in-progress" 'has `cancel-in-progress: true`; it must be false' after "$con" '      cancel-in-progress: true'

  local after='comments go above a key, never after it'
  refusal "a comment after a top-level key" "$after" replace 'jobs:' 'jobs: # x'
  refusal "a comment after the job's name" "$after" replace '  report:' '  report: # x'
  refusal "a comment after a job key" "$after" replace "$jif" "$jif # x"
  refusal "a comment after a permission" "$after" replace '      contents: read' '      contents: read # x'
  refusal "a comment after a step key" "$after" replace "$iid" "$iid # x"
  refusal "a comment after an env entry" "$after" \
    replace '          GH_TOKEN: ${{ github.token }}' '          GH_TOKEN: ${{ github.token }} # x'

  accepts "the copy the fixtures edit" end '' ''
  accepts "cancel-in-progress: false" after "$con" '      cancel-in-progress: false'
}
refusals

# The one refusal about ci.yml, so its copy is of that file.
tr -d '\r' < "$ci_src" > "$F/ci.yml"
# shellcheck disable=SC2016
EDIT_SRC="$F/ci.yml" CHECK=scan_block refusal "an expression in the scan block" \
  'the leak job'"'"'s `scan` step in '"$F"'/mutant.yml has `${{` in its `run:` block' \
  after '          if [ -z "$BLOCKLIST" ]; then' "            : '\${{ secrets.LEAK_BLOCKLIST }}'"

echo "smoke-verdict: $pass passed, $fail failed"
# A run that passed nothing proves nothing.
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
