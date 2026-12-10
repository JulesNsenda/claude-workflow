[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/ref-check.sh readme-link-target-edge-cases" >&2; eval 'return 2' 2>/dev/null || exit 2; }
fx="$RUNNER_TEMP/ref-fixture-links"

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

# an absolute link target is rejected outright, distinctly from
# "does not exist"
build_good
printf '# R\n\n[c](./agents/demo-critic.md) [abs](/etc/passwd) `demo-critic` `demo-skill`\n' > "$fx/README.md"
expect_fail 'is absolute' 'check 4 (absolute link target)'

# a target containing a `..` path component is likewise rejected
# outright
build_good
printf '# R\n\n[c](./agents/demo-critic.md) [dd](../outside.md) `demo-critic` `demo-skill`\n' > "$fx/README.md"
expect_fail 'contains a `..` path component' 'check 4 (.. path component)'

# README.md missing entirely
build_good
rm -f "$fx/README.md"
expect_fail 'README.md not found at repo root' 'check 4 (missing README.md)'

# guide/*.md — the long-form docs, one level down. A target there
# may climb back to the root with exactly one leading `../`.
# The good case must pass clean, so a check that rejected every
# `../` would fail here rather than read as a stricter guard.
build_good
mkdir -p "$fx/guide"
printf '# G\n\n[c](../agents/demo-critic.md) [o](./other.md) [r](../README.md#top) `demo-critic`\n' > "$fx/guide/g.md"
printf '# O\n\n[g](./g.md)\n' > "$fx/guide/other.md"
if ! out=$(REF_CHECK_ALLOW_UNTRACKED=1 sh scripts/ref-check.sh "$fx" 2>&1); then
  echo "::error::check 4 (good guide links): checker failed on valid guide links"
  printf '%s\n' "$out"; exit 1
fi
echo "  ok — check 4 (good guide links pass)"

# a guide link to a file that does not exist, resolved from guide/
printf '# G\n\n[c](../agents/demo-critic.md) [x](../missing.md)\n' > "$fx/guide/g.md"
expect_fail 'guide/g.md links to `../missing.md`, which does not exist' 'check 4 (dangling guide link)'

# a sibling link is resolved from guide/, not from the root: the
# target exists at the root but not next to the guide file
printf '# G\n\n[c](../agents/demo-critic.md) [x](./README.md)\n' > "$fx/guide/g.md"
expect_fail 'guide/g.md links to `./README.md`, which does not exist' 'check 4 (guide link resolved from its own folder)'

# a second `..` would leave the repo
printf '# G\n\n[c](../agents/demo-critic.md) [x](../../outside.md)\n' > "$fx/guide/g.md"
expect_fail 'has a `..` beyond the one leading `../`' 'check 4 (guide link escaping the repo)'

# an absolute target is rejected in guide/ too
printf '# G\n\n[c](../agents/demo-critic.md) [x](/etc/passwd)\n' > "$fx/guide/g.md"
expect_fail 'guide/g.md link target `/etc/passwd` is absolute' 'check 4 (absolute guide link)'

# floor — guide files exist but no relative link is extracted
printf '# G\n\n[ext](https://example.com)\n' > "$fx/guide/g.md"
printf '# O\n\nno links\n' > "$fx/guide/other.md"
expect_fail 'zero relative link targets found in guide/*.md' 'floor (zero guide link targets)'
