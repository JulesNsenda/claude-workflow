[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/run-stats.sh empty-case" >&2; eval 'return 2' 2>/dev/null || exit 2; }
empty="$RUNNER_TEMP/plans-empty"
mkdir -p "$empty"
bash scripts/run-stats.sh "$empty" | grep -q 'nothing to aggregate' \
  || { echo "::error::empty directory not handled"; exit 1; }
