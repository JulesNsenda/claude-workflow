#!/usr/bin/env bash
#
# Canary for the shellcheck job (.github/workflows/ci.yml): proves its linter can
# still fail. That job uses the runner image's own shellcheck, unpinned, so an image
# update can change it with no commit here, and nothing else proves it can
# still flag anything: a linter that stopped flagging looks the same as a clean
# tree. A known-bad input must be refused and name SC2086, a known-good one
# must pass, and each assertion has its own message.
# SHELLCHECK=<file> runs another binary in its place — that is how a stub is
# checked.
#
# Usage, from anywhere:  bash scripts/tests/shellcheck-canary.sh

set -u

sc=${SHELLCHECK:-shellcheck}
# The inputs live outside the tree: the lint globs never pick up the bad one.
F=$(mktemp -d) || { echo "shellcheck-canary: mktemp failed" >&2; exit 1; }
trap 'rm -rf "$F"' EXIT

cat > "$F/bad.sh" <<'EOF' || exit 1
#!/usr/bin/env bash
x=$1
echo $x
EOF
cat > "$F/good.sh" <<'EOF' || exit 1
#!/usr/bin/env bash
x=$1
echo "$x"
EOF

# -x and the unset SHELLCHECK_OPTS mirror the lint step of the `shellcheck` job in
# .github/workflows/ci.yml and must stay in step with it. That step must not gain
# -S / --severity above info either: SC2086 is info, so the lint would stop
# reporting the rule proven here while this stayed green. --norc and no
# SHELLCHECK_OPTS: a user's own disable=SC2086 (an rc file or the variable) would
# turn this red locally with the linter working.
run_sc() { env -u SHELLCHECK_OPTS "$sc" --norc -x "$1" 2>&1; }

out=$(run_sc "$F/bad.sh"); rc=$?
[ "$rc" -ne 0 ] || {
  echo "::error::shellcheck canary: $sc exited 0 on known-bad input"; printf '%s\n' "$out"; exit 1
}
printf '%s\n' "$out" | grep -qF 'SC2086' || {
  echo "::error::shellcheck canary: $sc did not name SC2086 on known-bad input (exit $rc)"; printf '%s\n' "$out"; exit 1
}

out=$(run_sc "$F/good.sh"); rc=$?
[ "$rc" -eq 0 ] || {
  echo "::error::shellcheck canary: $sc flagged known-good input (exit $rc)"; printf '%s\n' "$out"; exit 1
}

version=$("$sc" --version | sed -n 's/^version: //p')
echo "  ok — shellcheck $version refuses the known-bad input (SC2086) and passes the known-good one"
