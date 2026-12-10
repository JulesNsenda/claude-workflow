[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/ref-check.sh fail-loud-floors" >&2; eval 'return 2' 2>/dev/null || exit 2; }
# Three more floors guard against a checker that quietly matches
# nothing: zero backtick tokens extracted at all, zero of those
# tokens surviving Rule A/B classification, and zero relative
# README link targets found. Alongside them: two ways a single
# name or reference can be silently DROPPED rather than flagged —
# check 3's self-exclusion (a name mentioned only inside its own
# defining file must still count as unreferenced, or the check
# falsifies its own point) and the leading-`/` strip (an
# unresolved `/phantom-skill` reference must surface as
# `phantom-skill` in the failure message, not vanish past check
# 2's shape re-validation). Verified against mutants with each
# mechanism removed: the real script fails, the mutant reports
# clean.
fx="$RUNNER_TEMP/ref-fixture-floors"

build_good() {
  rm -rf "$fx"; mkdir -p "$fx/agents" "$fx/skills/demo-skill"
  printf -- '---\nname: demo-critic\n---\nbody\n' > "$fx/agents/demo-critic.md"
  printf -- '---\nname: demo-skill\n---\nbody\n' > "$fx/skills/demo-skill/SKILL.md"
  printf '# R\n\n[c](./agents/demo-critic.md) `demo-critic` `demo-skill`\n' > "$fx/README.md"
  printf 'The `demo-critic` agent and the `demo-skill` skill.\n' > "$fx/CLAUDE.md"
}

expect_fail() { # $1 = message substring, $2 = label
  if out=$(REF_CHECK_ALLOW_UNTRACKED=1 sh scripts/ref-check.sh "$fx" 2>&1); then
    echo "::error::$2: checker reported clean but should have failed"; exit 1
  fi
  printf '%s\n' "$out" | grep -qF "$1" || {
    echo "::error::$2: expected message not found: $1"
    printf '%s\n' "$out"; exit 1
  }
  echo "  ok — $2"
}

# floor — zero backtick tokens extracted at all
build_good
printf 'No backtick tokens here at all, plain prose only.\n' > "$fx/CLAUDE.md"
expect_fail 'zero backtick tokens extracted' 'floor (zero backtick tokens)'

# floor — tokens exist but none survive Rule A/B classification
build_good
printf 'See `foo` and `bar` do their thing, no role words nearby.\n' > "$fx/CLAUDE.md"
expect_fail 'zero Rule-A/B-selected tokens' 'floor (zero classified tokens)'

# floor — README has links, but none are relative
build_good
printf '# R\n\n[ext](https://example.com) [anchor](#top)\n' > "$fx/README.md"
expect_fail 'zero relative link targets' 'floor (zero README link targets)'

# check 3 — a name mentioned ONLY inside its own defining file
build_good
printf -- '---\nname: demo-skill\n---\nSelf mention of the `demo-skill` skill here in its own body.\n' > "$fx/skills/demo-skill/SKILL.md"
printf 'The `demo-critic` agent only, no mention of the skill.\n' > "$fx/CLAUDE.md"
printf '# R\n\n[c](./agents/demo-critic.md) `demo-critic`\n' > "$fx/README.md"
expect_fail 'is never referenced' 'check 3 (self-mention does not count)'

# check 2 — a dangling `/`-prefixed reference must resolve to the
# STRIPPED name in the message, not silently vanish
build_good
printf 'The `demo-critic` agent, `demo-skill` skill, and the `/phantom-skill` skill.\n' > "$fx/CLAUDE.md"
expect_fail 'unresolved reference `phantom-skill`' 'check 2 (leading-slash strip)'
