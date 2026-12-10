[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/ref-check.sh stray-cr-cannot-disarm-classifier" >&2; eval 'return 2' 2>/dev/null || exit 2; }
# Markdown checks out CRLF on Windows while CI checks out LF, so a
# \r regression is invisible here unless a CR is injected on purpose.
#
# Fixture design matters more than it looks. Appending CR to every
# line end (`sed 's/$/\r/'`) is TAUTOLOGICAL — measured: the fixture
# still fails with the \r strip removed, because some awks (notably
# GNU awk under Git Bash) strip a trailing CR from $0 themselves, and
# because a Rule-A break fails either way. The CR only bites in one
# position: between a backtick span and the role word that makes
# Rule B fire, where the gap class [ \t]* does not match it.
#
# So the fixture puts it exactly there, and the assertion greps for
# the message rather than the exit status. Verified against a mutant
# with the \r strip deleted: real script exits 1 naming the token,
# mutant reports "clean".
fx="$RUNNER_TEMP/ref-fixture-crlf"
rm -rf "$fx"; mkdir -p "$fx/agents" "$fx/skills/demo-skill"
printf -- '---\nname: demo-critic\n---\nbody\n' > "$fx/agents/demo-critic.md"
printf -- '---\nname: demo-skill\n---\nbody\n' > "$fx/skills/demo-skill/SKILL.md"
printf '# R\n\n[c](./agents/demo-critic.md) `demo-critic` `demo-skill`\n' > "$fx/README.md"
printf 'The `demo-critic` agent, `demo-skill` skill.\nSee **`ghostagent`**\r subagent here.\n' > "$fx/CLAUDE.md"
if out=$(REF_CHECK_ALLOW_UNTRACKED=1 sh scripts/ref-check.sh "$fx" 2>&1); then
  echo "::error::CR-bearing corpus reported clean — the \\r strip is broken"; exit 1
fi
printf '%s\n' "$out" | grep -qF 'unresolved reference' || {
  echo "::error::CR corpus failed for the wrong reason — Rule B did not fire, so the \\r strip is broken"
  printf '%s\n' "$out"; exit 1
}
echo "  ok — Rule B still fires with a CR between the span and the role word"
