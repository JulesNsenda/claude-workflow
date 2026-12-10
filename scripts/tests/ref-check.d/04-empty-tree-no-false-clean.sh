[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/ref-check.sh empty-tree-no-false-clean" >&2; eval 'return 2' 2>/dev/null || exit 2; }
empty="$RUNNER_TEMP/ref-empty"
rm -rf "$empty"; mkdir -p "$empty"
printf '# R\n' > "$empty/README.md"
printf 'nothing here\n' > "$empty/CLAUDE.md"
if out=$(REF_CHECK_ALLOW_UNTRACKED=1 sh scripts/ref-check.sh "$empty" 2>&1); then
  echo "::error::empty inventory reported clean instead of failing loudly"; exit 1
fi
printf '%s\n' "$out" | grep -qF 'refusing to report a false clean pass' || {
  echo "::error::empty tree failed, but not via the fail-loud floor"
  printf '%s\n' "$out"; exit 1
}
echo "  ok — empty tree fails loudly"
