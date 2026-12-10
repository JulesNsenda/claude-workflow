[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/version-check.sh every-check-can-fail" >&2; eval 'return 2' 2>/dev/null || exit 2; }
fx="$RUNNER_TEMP/version-fixture"
rm -rf "$fx"; mkdir -p "$fx"
printf '{\n  "name": "x",\n  "version": "1.2.3"\n}\n' > "$fx/good.json"

expect_clean() { # $1 = tag, $2 = manifest, $3 = label
  if ! out=$(sh scripts/version-check.sh "$1" "$2" 2>&1); then
    echo "::error::$3: expected clean but the checker failed:"; printf '%s\n' "$out"; exit 1
  fi
  printf '%s\n' "$out" | grep -qF 'version-check: clean' || {
    echo "::error::$3: did not print the clean line"; printf '%s\n' "$out"; exit 1
  }
  echo "  ok — $3"
}

expect_fail() { # $1 = tag, $2 = manifest, $3 = message substring, $4 = label
  # Note the `if`: steps run as `bash -e`, so a bare
  # `out=$(failing-cmd)` would abort before the assertion below.
  if out=$(sh scripts/version-check.sh "$1" "$2" 2>&1); then
    echo "::error::$4: checker reported clean but should have failed"; exit 1
  fi
  printf '%s\n' "$out" | grep -qF "$3" || {
    echo "::error::$4: expected message not found: $3"
    printf '%s\n' "$out"; exit 1
  }
  echo "  ok — $4"
}

expect_clean 'v1.2.3' "$fx/good.json" 'matching tag and manifest pass'

# a prerelease tag is a first-class case, not a loud failure at the
# worst possible moment
printf '{\n  "version": "1.3.0-rc.1"\n}\n' > "$fx/rc.json"
expect_clean 'v1.3.0-rc.1' "$fx/rc.json" 'prerelease tag accepted'

expect_fail 'v1.2.4' "$fx/good.json" 'does not match' 'mismatched tag'

# THE WIRING BUG. `github.ref` is refs/tags/v1.2.3 and `github.ref_name`
# is v1.2.3; passing the wrong one would fail every release forever, and
# no bare-tag fixture can catch it. Hence its own message and its own
# case — deleting the guard makes this fail on shape instead, which is
# a different string, which is why the assertion greps the message.
expect_fail 'refs/tags/v1.2.3' "$fx/good.json" 'looks like a full git ref' 'full ref passed instead of ref_name'

expect_fail '1.2.3' "$fx/good.json" 'has an invalid shape' 'tag missing its v prefix'
expect_fail 'v1.2.3' "$fx/absent.json" 'not found (run from the repo root' 'missing manifest'

printf '{\n  "name": "x"\n}\n' > "$fx/nokey.json"
expect_fail 'v1.2.3' "$fx/nokey.json" 'has no "version" key' 'floor (no version key)'

printf '{\n  "version": "1.2.3",\n  "dep": { "version": "9.9.9" }\n}\n' > "$fx/twokeys.json"
expect_fail 'v1.2.3' "$fx/twokeys.json" 'ambiguous, refusing to guess' 'floor (ambiguous version keys)'

# THE REGRESSION. Same two keys, ONE line — which is what any reflow
# (`jq -c`, a formatter) produces. Counting matching LINES instead of
# occurrences made this a silent false clean: `v9.9.9` passed while the
# top-level version was 1.2.3, and the correct `v1.2.3` was rejected.
# Both directions are asserted, because the version that fails on the
# right tag is only half the symptom.
printf '{"name":"x","version":"1.2.3","dep":{"version":"9.9.9"}}\n' > "$fx/oneline.json"
expect_fail 'v9.9.9' "$fx/oneline.json" 'ambiguous, refusing to guess' 'regression (single-line nested version, wrong tag)'
expect_fail 'v1.2.3' "$fx/oneline.json" 'ambiguous, refusing to guess' 'regression (single-line nested version, right tag)'

printf '{\n  "version": 123\n}\n' > "$fx/unquoted.json"
expect_fail 'v1.2.3' "$fx/unquoted.json" 'could not extract its value' 'floor (unparseable value)'

printf '{\n  "version": "not-a-version"\n}\n' > "$fx/junk.json"
expect_fail 'v1.2.3' "$fx/junk.json" 'version has an invalid shape' 'manifest value rejected on shape'

# The arity guard exits 2, not 1, so expect_fail's helpers would read
# it as an ordinary failure — assert it on its own terms.
for args in '' 'a b c'; do
  # shellcheck disable=SC2086 # deliberate word splitting: '' means no args
  if out=$(sh scripts/version-check.sh $args 2>&1); then
    echo "::error::arity guard: reported clean with [$args]"; exit 1
  fi
  printf '%s\n' "$out" | grep -qF 'usage: version-check.sh' || {
    echo "::error::arity guard: no usage message with [$args]"; printf '%s\n' "$out"; exit 1
  }
done
echo "  ok — wrong argument count prints usage"
