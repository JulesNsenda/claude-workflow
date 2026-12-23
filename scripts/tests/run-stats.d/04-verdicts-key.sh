[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/run-stats.sh verdicts-key" >&2; eval 'return 2' 2>/dev/null || exit 2; }
# The verdicts dimension (scripts/run-stats.example.md owns its meaning):
# none, unknown or P<n>/B<n>, absent reads as none, never a reason to keep a
# run out, and any other value is listed. Each assertion was verified by
# mutation of a copy of scripts/run-stats.sh. The parser exits 0 whatever it
# reads, so messages and rows are all there is to assert on.
fx="$RUNNER_TEMP/rs-verdicts"
rs="$PWD/scripts/run-stats.sh"
title='verdicts value(s) not none, unknown or P<n>/B<n>:'
full='verdicts value(s) on a light or bad-gear run (full gear only):'

fresh() { rm -rf "${fx:?}"; mkdir -p "$fx"; }

# A plan with one complete run: $1 = slug, $2 = the whole verdicts line, or
# empty for a block without the key, $3 = the gear (default full).
plan() {
  printf '# P\n\n## Run stats\n\n```yaml\ndate: 2026-12-01\nslug: %s\ngear: %s\neffort_plan: high\neffort_diff: high\n' "$1" "${3:-full}"
  printf 'findings_plan_actioned: 1\nfindings_plan_rejected: 0\nfindings_plan_dropped: 0\n'
  printf 'findings_diff_actioned: 1\nfindings_diff_rejected: 0\nfindings_diff_dropped: 0\n'
  printf 'escaped: 0\nagents_spawned: 3\ngates_failed: none\nescalated_from: none\n'
  [ -z "$2" ] || printf '%s\n' "$2"
  printf '```\n'
}

run() { out=$(bash "$rs" "$fx" 2>&1 </dev/null); }

fail=0
red() { echo "::error::$1"; printf '%s\n' "$out" | cat -v; fail=1; }
# $1 = fixed string that must appear, $2 = label
expect() {
  if printf '%s\n' "$out" | grep -qF -- "$1"; then echo "  ok - $2"
  else red "$2: expected message not found: $1"; fi
}
# $1 = fixed string that must NOT appear, $2 = label
refute() {
  if printf '%s\n' "$out" | grep -qF -- "$1"; then red "$2: unexpected output present: $1"; fi
}
# The table row of slug $1, gear $2, must END in the cell $3 (an ERE), after
# the FROM cell's "none": $4 = label.
gearrow() {
  if printf '%s\n' "$out" | grep -qE "^2026-[0-9-]+ +$1 +$2 .* none +$3\$"; then echo "  ok - $4"
  else red "$4: the row of $1 does not end in the VERDICTS cell $3"; fi
}
# The same for a full run: $1 = slug, $2 = the cell (an ERE), $3 = label.
row() { gearrow "$1" full "$2" "$3"; }
# What plan-gates' close check reads: one complete run, and nothing after the
# last ratio line (run() folds stderr in, so a warning fails it too).
closes() {
  expect 'Ratios over 1 complete run(s).' "$1 (the run counts)"
  case $(printf '%s\n' "$out" | grep -v '^$' | tail -1) in
    *'dropped without individual reasons'*) echo "  ok - $1 (nothing after the last ratio line)" ;;
    *) red "$1: something printed after the last ratio line" ;;
  esac
}

# 1 - each accepted value, and the absent key, fills the cell, is not listed
# and leaves the close check green.
for entry in 'absent||none' 'none|verdicts: none|none' 'unknown|verdicts: unknown|unknown' \
  'zero|verdicts: P0/B0|P0/B0' 'many|verdicts: P12/B3|P12/B3'; do
  slug=${entry%%|*}; rest=${entry#*|}; line=${rest%%|*}; cell=${rest#*|}
  fresh; plan "$slug" "$line" > "$fx/a.md"
  run
  row "$slug" "$cell" "accepted $slug"
  refute 'verdicts value' "accepted $slug (not listed)"
  closes "accepted $slug"
done
expect 'FROM     VERDICTS' 'the table has a VERDICTS column'

# 2 - a wrong value is listed by file:line with its own message, and the run
# still counts. One fixture per way to be wrong.
while IFS= read -r bad; do
  fresh; plan bad "verdicts: $bad" > "$fx/a.md"
  run
  expect "1 $title" "wrong value '$bad' is listed"
  expect "  $fx/a.md:3" "wrong value '$bad' is listed by file:line"
  expect 'Ratios over 1 complete run(s).' "wrong value '$bad' does not exclude the run"
  refute 'still pending' "wrong value '$bad' does not hold the run open"
  case $(printf '%s\n' "$out" | grep -v '^$' | tail -1) in
    *'dropped without individual reasons'*) red "wrong value '$bad' left nothing after the last ratio line: the close check would pass" ;;
  esac
done <<'VALUES'
pending
None
nonex
xnone
unknownx
xunknown
P1
B1
P/B1
P1/B
p1/b1
P-1/B0
P1/B-1
B1/P0
P1 B2
P1/B1x
xP1/B1
P1/B1/P1
P1/B0, P2/B0
verdicts: P1/B1
VALUES

# 3 - the cell shows a wrong value as written, cut to 15, and a valid one whole.
fresh; plan long 'verdicts: 0123456789abcdefghij' > "$fx/a.md"
run
row long '0123456789abcde' 'a long wrong value is cut to 15 characters'
fresh; plan wide 'verdicts: P1234567/B7654321' > "$fx/a.md"
run
row wide 'P1234567/B7654321' 'a long valid value is shown whole'
refute 'verdicts value' 'a long valid value (not listed)'

# 4 - the duplicate check reads the key: a different value is not a duplicate,
# and an absent key is the same block as a written none.
fresh; plan twin 'verdicts: P1/B0' > "$fx/a.md"; plan twin 'verdicts: P2/B0' > "$fx/b.md"
run
refute 'duplicate block' 'blocks differing only in verdicts are not duplicates'
expect '1 (date, slug) pair(s) appear in more than one file' 'they are reported as differing values'
fresh; plan twin '' > "$fx/a.md"; plan twin 'verdicts: none' > "$fx/b.md"
run
expect '1 duplicate block(s) (identical values)' 'an absent key and verdicts: none are the same block'

# 5 - the format doc's own example carries the key, and the parser reads it.
want=$(sed -n 's/^verdicts: *//p' scripts/run-stats.example.md | tr -d '\r')
fresh; cp scripts/run-stats.example.md "$fx/a.md"
run
case $want in
  P[0-9]*/B[0-9]*) row opus-5-adoption "$want" "the example's verdicts value reaches its row" ;;
  *) red "the example block has no P<n>/B<n> verdicts value to check" ;;
esac
refute 'unparsable' "the example's verdicts line is a recognised key"

# The entry $2 must stand in the listing headed by the title $1: the same
# file:line can be in several listings. $3 = label.
under() {
  if printf '%s\n' "$out" | awk -v t="$1" 'index($0, t) { on = 1; next } /^$/ { on = 0 } on' \
    | grep -qxF -- "  $2"; then echo "  ok - $3"
  else red "$3: $2 is not listed under: $1"; fi
}

# 6 - a wrong value is listed whatever else is true of the run: pending, bad-gear
# or light. Off the full gear it is listed twice, under each title.
fresh; plan open 'verdicts: nonsense' | sed 's/^agents_spawned: 3$/agents_spawned: pending/' > "$fx/a.md"
run
expect '1 run(s) still pending' 'the fixture run is pending'
under "1 $title" "$fx/a.md:3" 'a wrong value on a pending run is listed'
fresh; plan odd 'verdicts: nonsense' heavy > "$fx/a.md"
run
expect '1 gear value(s) not full or light' 'the fixture run is bad-gear'
under "1 $title" "$fx/a.md:3" 'a wrong value on a bad-gear run is listed'
under "1 $full" "$fx/a.md:3" 'a wrong value on a bad-gear run is listed as off the full gear too'
fresh; plan thin 'verdicts: junk' light > "$fx/a.md"
run
under "1 $title" "$fx/a.md:3" 'a wrong value on a light run is listed'
under "1 $full" "$fx/a.md:3" 'a wrong value on a light run is listed as off the full gear too'
expect 'light gear: escaped review 0.0% (1 runs;' 'a wrong value on a light run does not exclude it from the light line'

# 7 - the key is full gear only: on a light or bad-gear run any value of it, none
# included, is listed with its own message; without it the cell is ? like any
# absent key, and nothing is listed.
for gear in light heavy; do
  for value in none P1/B0; do
    fresh; plan thin "verdicts: $value" "$gear" > "$fx/a.md"
    run
    under "1 $full" "$fx/a.md:3" "verdicts: $value on a $gear run is listed"
    gearrow thin "$gear" "$value" "verdicts: $value on a $gear run fills the cell"
    refute "$title" "verdicts: $value on a $gear run (not a wrong value)"
    [ "$gear" != light ] || expect 'light gear: escaped review 0.0% (1 runs;' "verdicts: $value on a light run stays in the light line"
  done
  fresh; plan thin '' "$gear" > "$fx/a.md"
  run
  gearrow thin "$gear" '\?' "an absent key on a $gear run shows ?"
  refute 'verdicts value' "an absent key on a $gear run (not listed)"
done
# The ? is the cell only: in the duplicate check an absent key is none there too.
fresh
plan twin '' light > "$fx/a.md"
plan twin 'verdicts: none' light > "$fx/b.md"
run
expect '1 duplicate block(s) (identical values)' 'on a light run too, an absent key and verdicts: none are the same block'
fresh; plan whole 'verdicts: P1/B0' > "$fx/a.md"
run
refute "$full" 'a full run with the key (not listed as light or bad-gear)'

exit "$fail"
