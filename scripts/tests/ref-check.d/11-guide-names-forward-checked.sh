[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/ref-check.sh guide-names-forward-checked" >&2; eval 'return 2' 2>/dev/null || exit 2; }
fx="$RUNNER_TEMP/ref-fixture-guide"

# Each fixture starts from scratch, so none depends on another's state.
build_good() {
  rm -rf "$fx"; mkdir -p "$fx/agents" "$fx/skills/demo-skill" "$fx/guide"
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
expect_clean() { # $1 = label
  out=$(REF_CHECK_ALLOW_UNTRACKED=1 sh scripts/ref-check.sh "$fx" 2>&1) \
    && printf '%s\n' "$out" | grep -qF 'ref-check: clean' || {
    echo "::error::$1: expected a clean pass"; printf '%s\n' "$out"; exit 1
  }
  echo "  ok — $1"
}

# the rename case: a bare hyphenated name in a guide that no longer exists
build_good
printf '# G\n\n[c](../agents/demo-critic.md) Run `demo-renamed` first.\n' > "$fx/guide/g.md"
expect_fail 'unresolved reference `demo-renamed` in guide/g.md' 'check 2 (guide names a renamed item)'

# a role-word reference to a missing agent
build_good
printf '# G\n\n[c](../agents/demo-critic.md) The `gone` agent.\n' > "$fx/guide/g.md"
expect_fail 'unresolved reference `gone` in guide/g.md' 'check 2 (guide role-word reference)'

# guide exemptions and `-`-ending fragments pass; a real name resolves
build_good
printf '# G\n\n[c](../agents/demo-critic.md) `demo-critic`, `managed-only`, `claude-` prefixes.\n' > "$fx/guide/g.md"
expect_clean 'check 2 (guide exemption, fragment and a real name pass)'

# the guide-only exemptions do not apply outside guide/
build_good
printf 'The `demo-critic` agent, the `demo-skill` skill, `managed-only`.\n' > "$fx/CLAUDE.md"
printf '# G\n\n[c](../agents/demo-critic.md) `demo-critic`\n' > "$fx/guide/g.md"
expect_fail 'unresolved reference `managed-only` in CLAUDE.md' 'check 2 (guide exemptions stay guide-only)'

# a mention only in guide/ does not satisfy the reverse check
build_good
printf '# R\n\n[c](./agents/demo-critic.md) `demo-skill`\n' > "$fx/README.md"
printf 'The `demo-skill` skill.\n' > "$fx/CLAUDE.md"
printf '# G\n\n[c](../agents/demo-critic.md) The `demo-critic` agent.\n' > "$fx/guide/g.md"
expect_fail 'inventory name `demo-critic` is never referenced' 'check 3 (a guide-only mention does not count)'

# floor — guide files exist but no backtick token is extracted
build_good
printf '# G\n\n[c](../agents/demo-critic.md) no names here\n' > "$fx/guide/g.md"
expect_fail 'zero backtick tokens were extracted from guide/*.md' 'floor (zero guide tokens)'

# git mode reads only TRACKED guide files: an untracked one that
# would fail check 2 is invisible
build_good
printf '# G\n\n[c](../agents/demo-critic.md) `demo-critic`\n' > "$fx/guide/g.md"
( cd "$fx" && git init -q && git add -A ) >/dev/null 2>&1
printf '# S\n\n[c](../agents/demo-critic.md) `private-name-xyz`\n' > "$fx/guide/stray.md"
out=$(sh scripts/ref-check.sh "$fx" 2>&1) && printf '%s\n' "$out" | grep -qF 'ref-check: clean' || {
  echo "::error::git mode (untracked guide file): it was read"; printf '%s\n' "$out"; exit 1
}
echo "  ok — git mode (an untracked guide file is invisible)"
