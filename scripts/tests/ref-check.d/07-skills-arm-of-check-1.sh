[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/ref-check.sh skills-arm-of-check-1" >&2; eval 'return 2' 2>/dev/null || exit 2; }
# check 1 runs twice — once per agents/*.md against its filename,
# once per skills/*/SKILL.md against its DIRECTORY name — and
# every fixture above only ever breaks the agents arm.
fx="$RUNNER_TEMP/ref-fixture-skills-check1"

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
printf -- '---\nname: wrong-skill-name\n---\nbody\n' > "$fx/skills/demo-skill/SKILL.md"
expect_fail 'does not match directory name' 'check 1 skills arm (name vs directory)'

build_good
printf -- '---\nname:\n---\nbody\n' > "$fx/skills/demo-skill/SKILL.md"
expect_fail 'has no (or empty) frontmatter' 'check 1 skills arm (empty name)'
