[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/run-stats.sh canonical-format" >&2; eval 'return 2' 2>/dev/null || exit 2; }
# docs/ is gitignored, so CI never has real plan files. The tracked
# example doubles as the fixture: if its keys drift from the parser,
# this fails instead of the drift going unnoticed. Use a dedicated
# directory — never $RUNNER_TEMP itself, which every step of a run shares
# (the RUNNER_TEMP paragraph of scripts/tests/steps.sh).
fixture="$RUNNER_TEMP/plans-fixture"
mkdir -p "$fixture"
cp scripts/run-stats.example.md "$fixture/"
# Which awk ran is part of the evidence: the parser is only ever
# exercised on this runner's default, and mawk vs gawk differences
# (see fixture 29 in 03-every-parser-path-can-fail.sh) are exactly what a
# bare green hides.
{ awk -W version 2>/dev/null </dev/null || awk --version </dev/null; } | head -1 || true
# stderr is captured apart from stdout: any warning at all (near-miss
# heading, unclosed fence, second block) means the example drifted.
out=$(bash scripts/run-stats.sh "$fixture" 2>"$RUNNER_TEMP/rs-canonical.err")
err=$(cat "$RUNNER_TEMP/rs-canonical.err")
echo "$out"
# Assert computed values, not boilerplate: a key rename in either the
# fixture or the parser changes these numbers or trips a warning.
echo "$out" | grep -q '^Ratios over 1 complete run(s)\.$' \
  || { echo "::error::fixture did not yield one complete run"; exit 1; }
echo "$out" | grep -q '^Actioned findings + escapes: 14 ' \
  || { echo "::error::arithmetic changed — expected a denominator of 14"; exit 1; }
echo "$out" | grep -q 'escaped both passes      7.1%' \
  || { echo "::error::escape rate changed — expected 7.1%"; exit 1; }
# The fix-loop tally is computed from the example's own gates_failed, so
# a rename of that key, or a parser that stops reading it, goes red. The
# tally line sits under the table, before the ratios, so it does not
# disturb the last-line check below.
gf=$(sed -n 's/^gates_failed: *//p' scripts/run-stats.example.md | tr -d '[] \r')
want="runs with a fix loop, by gate (1 runs with gates_failed):"
for g in 1 2 3 4 5; do
  c=0; case ",$gf," in *",$g,"*) c=1 ;; esac
  want="$want G$g $c"; [ "$g" = 5 ] || want="$want ·"
done
echo "$out" | grep -qF -- "$want" \
  || { echo "::error::gate tally changed — expected: $want"; exit 1; }
# The light example sits outside the stats section, so the parser must
# not read it as a run. A leaked example would NOT move the numbers
# above (the full run's headline is unchanged), so this refute is the
# only guard: a light line here means the example leaked into the corpus.
if echo "$out" | grep -q 'light gear:'; then
  echo "::error::the light example was parsed as a run"; exit 1
fi
# Same for the late-escape line: the example carries escaped_late: 0, and
# the line prints only for a sum above 0, so seeing it here means the
# guard is gone (or the example stopped being zero).
if echo "$out" | grep -q 'escaped incl. found after merge'; then
  echo "::error::the late-escape line printed for a zero sum"; exit 1
fi
# Two checks that do not depend on any message's wording. The example
# must be warning-free (stderr empty), and nothing may print after the
# last ratio line: diagnostics() and the listings come after it, so if
# a counter, a skipped block, an unfilled section or a duplicate ever
# shows up, the last non-empty line is no longer the "dropped" line.
# Print what is there, so the failure says which.
last=$(printf '%s\n' "$out" | grep -v '^$' | tail -1)
case $last in
  *'dropped without individual reasons'*) ;;
  *) printf '%s\n' "$out" | tail -5 | sed 's/^/::error::example produced a trailing diagnostic: /'; exit 1 ;;
esac
if [ -n "$err" ]; then
  printf '%s\n' "$err" | sed 's/^/::error::example produced a warning: /'; exit 1
fi
