[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/ref-check.sh git-ls-files-tracked-only" >&2; eval 'return 2' 2>/dev/null || exit 2; }
# Every fixture above is a plain (non-git) tree, so only the glob
# fallback gets exercised by a controlled fixture — the git
# ls-files branch otherwise runs only against this very checkout,
# which never has a stray untracked agents/*.md lying around to
# prove the filter with. `git init` + `git add` (no commit — a
# stock runner has no configured identity, and none is needed:
# `git ls-files` reads the INDEX, which `add` alone populates)
# builds a fixture that takes the git branch on purpose.
gx="$RUNNER_TEMP/ref-fixture-git"
rm -rf "$gx"; mkdir -p "$gx/agents" "$gx/skills/demo-skill"
printf -- '---\nname: demo-critic\n---\nbody\n' > "$gx/agents/demo-critic.md"
printf -- '---\nname: demo-skill\n---\nbody\n' > "$gx/skills/demo-skill/SKILL.md"
printf '# R\n\n[c](./agents/demo-critic.md) `demo-critic` `demo-skill`\n' > "$gx/README.md"
printf 'The `demo-critic` agent and the `demo-skill` skill.\n' > "$gx/CLAUDE.md"
( cd "$gx" && git init -q && git add -A ) >/dev/null 2>&1

# an UNTRACKED file with frontmatter that would fail check 1 if
# read — proves the git branch enumerates the index, not the disk
printf -- '---\nname: totally-broken-name\n---\nbody\n' > "$gx/agents/leaked-secret.md"

if ! out=$(sh scripts/ref-check.sh "$gx" 2>&1); then
  echo "::error::git-tracked fixture failed — the untracked stray file leaked into the check:"
  printf '%s\n' "$out"
  exit 1
fi
printf '%s\n' "$out" | grep -qF 'ref-check: clean' || {
  echo "::error::git-tracked fixture did not print the clean line"
  printf '%s\n' "$out"; exit 1
}
echo "  ok — untracked stray file is invisible to the git ls-files branch"
