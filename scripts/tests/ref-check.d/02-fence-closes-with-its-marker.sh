[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/ref-check.sh fence-closes-with-its-marker" >&2; eval 'return 2' 2>/dev/null || exit 2; }
# A ~~~ line inside a ``` block must not close it. If it does, the
# rest of the block is tokenized and every backticked example in a
# code block becomes a build failure. Asserting the CLEAN case is
# what makes this a real test: with fence matching broken, the
# phantom reference escapes the block and the run fails.
fx="$RUNNER_TEMP/ref-fixture-fence"
rm -rf "$fx"; mkdir -p "$fx/agents" "$fx/skills/demo-skill"
printf -- '---\nname: demo-critic\n---\nbody\n' > "$fx/agents/demo-critic.md"
printf -- '---\nname: demo-skill\n---\nbody\n' > "$fx/skills/demo-skill/SKILL.md"
printf '# R\n\n[c](./agents/demo-critic.md) `demo-critic` `demo-skill`\n' > "$fx/README.md"
{
  printf 'The `demo-critic` agent, `demo-skill` skill.\n'
  printf '```\n~~~\n`phantom-critic`\n```\n'
} > "$fx/CLAUDE.md"
REF_CHECK_ALLOW_UNTRACKED=1 sh scripts/ref-check.sh "$fx" || {
  echo "::error::a ~~~ inside a \`\`\` block closed it early — fence marker matching is broken"
  exit 1
}
echo "  ok — mismatched fence markers do not close a block"
