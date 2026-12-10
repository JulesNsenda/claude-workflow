[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/ref-check.sh frontmatter-extraction-edge-cases" >&2; eval 'return 2' 2>/dev/null || exit 2; }
# BOM strip, quoted-name strip, and fence handling are all
# "silent success" risks: a fixture that never actually exercises
# the feature ALSO prints clean. Each positive case below pairs a
# phantom reference that would only surface if the feature were
# broken (verified against mutants with each mechanism removed —
# real script clean, mutant fails), plus two negative cases with
# distinct messages.
fx="$RUNNER_TEMP/ref-fixture-parsing"

build_good() {
  rm -rf "$fx"; mkdir -p "$fx/agents" "$fx/skills/demo-skill"
  printf -- '---\nname: demo-critic\n---\nbody\n' > "$fx/agents/demo-critic.md"
  printf -- '---\nname: demo-skill\n---\nbody\n' > "$fx/skills/demo-skill/SKILL.md"
  printf '# R\n\n[c](./agents/demo-critic.md) `demo-critic` `demo-skill`\n' > "$fx/README.md"
  printf 'The `demo-critic` agent and the `demo-skill` skill.\n' > "$fx/CLAUDE.md"
}

expect_clean() { # $1 = label
  if ! out=$(REF_CHECK_ALLOW_UNTRACKED=1 sh scripts/ref-check.sh "$fx" 2>&1); then
    echo "::error::$1: expected clean but checker failed:"; printf '%s\n' "$out"; exit 1
  fi
  printf '%s\n' "$out" | grep -qF 'ref-check: clean' || {
    echo "::error::$1: did not print the clean line"; printf '%s\n' "$out"; exit 1
  }
  echo "  ok — $1"
}

# BOM: a leading UTF-8 BOM on a frontmatter file must not defeat
# the "line 1 is ---" guard
build_good
bom=$(printf '\357\273\277')
printf '%s---\nname: demo-critic\n---\nbody\n' "$bom" > "$fx/agents/demo-critic.md"
expect_clean 'BOM-prefixed frontmatter still parses'

# quoted name: name: "demo-critic" must strip to demo-critic, not
# fail shape validation on the quote marks themselves
build_good
printf -- '---\nname: "demo-critic"\n---\nbody\n' > "$fx/agents/demo-critic.md"
expect_clean 'quoted frontmatter name strips correctly'

# a ~~~ fence and an indented ``` fence must both suppress the
# backtick tokens inside them
build_good
printf 'The `demo-critic` agent and the `demo-skill` skill.\n\n~~~\nSee `phantom-agent` agent, not real, inside a tilde fence.\n~~~\n\n    ```\n    Also `ghost-skill` skill inside an indented backtick fence.\n    ```\n' > "$fx/CLAUDE.md"
expect_clean '~~~ and indented ``` fences both suppress their contents'

# an unclosed fence must fail loudly, not silently swallow the
# rest of the file
build_good
printf 'The `demo-critic` agent and the `demo-skill` skill.\n\n```\nunclosed fence never ends\n' > "$fx/CLAUDE.md"
if out=$(REF_CHECK_ALLOW_UNTRACKED=1 sh scripts/ref-check.sh "$fx" 2>&1); then
  echo "::error::unclosed fence: checker reported clean but should have failed"; exit 1
fi
printf '%s\n' "$out" | grep -qF 'unclosed fenced code block' || {
  echo "::error::unclosed fence: expected message not found"; printf '%s\n' "$out"; exit 1
}
echo "  ok — unclosed fence"

# an invalid-shape name must be rejected AND never echoed back —
# the header promises the value itself never appears in output
build_good
printf -- '---\nname: XSENTINEL_INVALID_SHAPE_VALUE\n---\nbody\n' > "$fx/agents/demo-critic.md"
if out=$(REF_CHECK_ALLOW_UNTRACKED=1 sh scripts/ref-check.sh "$fx" 2>&1); then
  echo "::error::invalid name shape: checker reported clean but should have failed"; exit 1
fi
printf '%s\n' "$out" | grep -qF 'has an invalid shape' || {
  echo "::error::invalid name shape: expected message not found"; printf '%s\n' "$out"; exit 1
}
if printf '%s\n' "$out" | grep -qF 'XSENTINEL_INVALID_SHAPE_VALUE'; then
  echo "::error::invalid name shape: the rejected value was echoed into output — leak risk"
  exit 1
fi
echo "  ok — invalid name shape rejected and never echoed"
