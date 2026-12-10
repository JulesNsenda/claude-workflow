[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/ref-check.sh root-resolution-edge-cases" >&2; eval 'return 2' 2>/dev/null || exit 2; }
# A non-directory root, and no root argument outside a git repo
# entirely — neither needs REF_CHECK_ALLOW_UNTRACKED, since both
# fail before that gate is even reached. $RUNNER_TEMP is a
# sibling of the checkout, not nested inside it, and has no git
# repo anywhere in its ancestor chain, so the second case is
# deterministic on a standard GitHub-hosted runner.
# Note the `if`: GitHub runs steps as `bash -e`, so a bare
# `out=$(failing-cmd)` aborts the step before the next line runs.
# Every negative assertion here must keep the substitution inside an
# `if`/`||` for that reason.
if out=$(sh scripts/ref-check.sh "$RUNNER_TEMP/ref-does-not-exist-xyz" 2>&1); then
  echo "::error::non-existent root: checker reported clean but should have failed"; exit 1
fi
printf '%s\n' "$out" | grep -qF 'is not a directory' || {
  echo "::error::non-existent root: expected message not found"; printf '%s\n' "$out"; exit 1
}
echo "  ok — non-directory root rejected"

nogit="$RUNNER_TEMP/ref-no-git-dir"
rm -rf "$nogit"; mkdir -p "$nogit"
script_abs="$PWD/scripts/ref-check.sh"
if out=$(cd "$nogit" && sh "$script_abs" 2>&1); then
  echo "::error::no root outside a git repo: checker reported clean but should have failed"; exit 1
fi
printf '%s\n' "$out" | grep -qF 'not inside a git repo' || {
  echo "::error::no root outside a git repo: expected message not found"; printf '%s\n' "$out"; exit 1
}
echo "  ok — no root argument outside a git repo rejected"
