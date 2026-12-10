[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/ref-check.sh every-check-can-fail" >&2; eval 'return 2' 2>/dev/null || exit 2; }
# A checker that quietly matches nothing exits 0 forever and reads as
# green — worse than no checker. So each of the four checks gets its
# own broken fixture, and each assertion greps for THAT check's
# message rather than only the exit status: asserting exit status
# alone lets three of the four checks be deleted with the job still
# green (measured). This mirrors the run-stats job, which likewise
# asserts computed output rather than a bare exit code.
#
# REF_CHECK_ALLOW_UNTRACKED=1 is required because the fixtures are not
# git repos; the checker otherwise refuses to enumerate untracked
# files, which is what stops it reading a private ~/.claude tree.
fx="$RUNNER_TEMP/ref-fixture"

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

build_good
REF_CHECK_ALLOW_UNTRACKED=1 sh scripts/ref-check.sh "$fx" \
  || { echo "::error::good fixture should pass but did not"; exit 1; }
echo "  ok — good fixture passes"

# check 1 — frontmatter name no longer matches its filename
build_good
printf -- '---\nname: wrong-name\n---\nbody\n' > "$fx/agents/demo-critic.md"
expect_fail 'does not match filename' 'check 1 (frontmatter vs filename)'

# check 2 Rule A — dangling hyphenated reference
build_good
printf 'The `demo-critic` agent, `demo-skill` skill, `nonexistent-critic`.\n' > "$fx/CLAUDE.md"
expect_fail 'unresolved reference' 'check 2 Rule A (hyphenated name)'

# check 2 Rule B — not hyphenated; caught only by the role word,
# across a bold marker, which is the reflow that defeats naive matching
build_good
printf 'The `demo-critic` agent, `demo-skill` skill, **`ghostagent`** subagent.\n' > "$fx/CLAUDE.md"
expect_fail 'unresolved reference' 'check 2 Rule B (role word after bold span)'

# check 3 — an agent that exists but nothing references
build_good
printf -- '---\nname: orphan-agent\n---\nbody\n' > "$fx/agents/orphan-agent.md"
expect_fail 'is never referenced' 'check 3 (orphaned definition)'

# check 4 — a README link whose target does not exist
build_good
printf '# R\n\n[c](./agents/demo-critic.md) [x](./missing.md) `demo-critic` `demo-skill`\n' > "$fx/README.md"
expect_fail 'does not exist' 'check 4 (dangling README link)'
