[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/ref-check.sh untracked-needs-opt-in" >&2; eval 'return 2' 2>/dev/null || exit 2; }
# The guard that stops `ref-check.sh ~/.claude` printing private
# agent and skill names out of an untracked tree.
fx="$RUNNER_TEMP/ref-fixture-optin"
rm -rf "$fx"; mkdir -p "$fx/agents"
printf -- '---\nname: demo-critic\n---\nbody\n' > "$fx/agents/demo-critic.md"
printf '# R\n' > "$fx/README.md"
printf '`demo-critic` agent\n' > "$fx/CLAUDE.md"
if out=$(sh scripts/ref-check.sh "$fx" 2>&1); then
  echo "::error::non-git tree was enumerated without REF_CHECK_ALLOW_UNTRACKED"; exit 1
fi
printf '%s\n' "$out" | grep -qF 'refusing to enumerate untracked files' || {
  echo "::error::non-git tree failed, but not via the opt-in guard"
  printf '%s\n' "$out"; exit 1
}
echo "  ok — untracked enumeration requires opt-in"
