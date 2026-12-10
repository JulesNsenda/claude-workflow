#!/bin/sh
#
# plugin-validate.sh — assert the plugin validates cleanly under a PINNED
# Claude Code, and that "cleanly" means what we think it means.
#
# Why this exists: a Claude Code release's `claude plugin validate` rejected this
# repo's old plugin name (`claude-workflow` — names may not start with
# `claude-`), and nothing here ever ran the validator, so the failure was found
# by hand. This is that check, run against an exact CLI version in CI.
#
# Usage:
#   sh scripts/plugin-validate.sh <claude-binary> <plugin-dir> <expected-version>
#
# All three arguments are required. The version is deliberately NOT defaulted
# here: a default would be a third place the pin lives, and bumping it would
# have to be remembered alongside ci.yml. The CI job passes its own
# $CLAUDE_PIN_VERSION, so the pin and its sha512 integrity (adjacent lines in
# ci.yml) are the only things that move together.
#
# Needs jq. Exit 0 and print `plugin-validate: clean` when every check passes;
# exit 1 with one distinct `plugin-validate: ...` message per failure mode;
# exit 2 ONLY for wrong arguments or a missing jq — an unrunnable or wrong
# binary is a check failing, so it exits 1. Every failure prints its OWN
# message: asserting the exit status alone lets guards be deleted with the build
# still green (measured in this repo — see the ref-check CI job), so the CI
# fixtures grep for these strings.
#
# What it reads: the JSON `claude plugin validate <dir> --json` prints on
# stdout. The exit code is deliberately NOT consulted (0 valid, 1 invalid): the
# JSON carries the same verdict plus the reason, and a crash that prints
# nothing is caught by the empty-stdout check instead.
#
# What it asserts, in order (a later check is only meaningful if the earlier
# ones held, which is why they are ordered and each fails alone):
#   1. the binary runs and the first line of its `--version` STDOUT starts with
#      "<expected-version> ". This catches honest mistakes — a wrong install, an
#      `npm install --ignore-scripts` bin that never became the real binary, a
#      bumped pin with a forgotten argument. It is NOT what pins the binary: in
#      CI the sha512 check in ci.yml does that, and locally nothing does (a
#      binary can print any version). Only stdout is compared, so a notice on
#      stderr cannot cause a false mismatch;
#   2. validate wrote something on stdout, it parses, it is exactly ONE JSON
#      value (`jq -e` on two concatenated objects checks each and passes if the
#      last does), and that value is an object — a checker that reads nothing
#      and then "finds no problems" is a false clean pass;
#   3. `.success == true` (on failure the validator's own errors are printed,
#      so a reserved-name rejection shows up as "is reserved");
#   4. manifest errors, manifest warnings AND content errors are empty LISTS (a
#      missing or non-list field fails, not just a non-empty one). Content
#      errors are checked even though success=true normally rules them out: the
#      verdict is the validator's to define, and a version that reports an error
#      without failing would otherwise read clean here;
#   5. content warnings are EXACTLY ONE and it is the known root-CLAUDE.md one.
#      Not "at most one": zero means the root CLAUDE.md moved or the validator
#      stopped saying it, which is a change a human should look at; two means a
#      new warning arrived and nobody read it. The warning itself is expected —
#      the repo-root CLAUDE.md is the shipped product for a clone install, and
#      a plugin install does not load it (see guide/install.md);
#   6. every directory finding is ICON_MISSING. Any finding with another code
#      is refused whatever its severity, so a new "error" or "info" finding
#      forces a conscious allowlist edit instead of passing unread (a real icon
#      file the validator cannot use is ICON_INVALID, a warning with
#      success=true, so nothing else would catch it).
#      ICON_MISSING is allowed because the plugin has no icon and does not need
#      one to load.
#
# Deliberately out of scope:
#   - `advice[]`. It never changes the validator's exit code (per the 2.1.295
#     changelog) — it is marketing-install nudging (a marketplace README line)
#     for a repo that has no marketplace.json by choice — so asserting on it
#     would pin a moving target for no safety.
#   - `directory.undecided`. Seen in real output (empty here); it lists items
#     the directory review could not decide, which is not a verdict and has no
#     documented meaning to assert on.
#   - `directory.incomplete`/`directory.failure`: not asserted; the directory
#     review is local and was complete in every run measured, but that is an
#     observation, not a documented guarantee.
#   - `--strict`. It promotes warnings to errors, and the root-CLAUDE.md
#     warning in check 5 is permanent here (that file IS the product), so a
#     strict run can never pass. The exact-allowlist above is the strict mode
#     this repo can actually satisfy.
#   - Field names and values in agent/skill/command frontmatter. Measured at
#     the pin current when this was written: the validator reports missing frontmatter or a missing
#     `description:` as a content WARNING (so check 5's exactly-one trips) and
#     some unparseable YAML as an error (check 3), but accepts `effort: bogus`
#     and a misspelt `modle:` without a word. A green here says nothing about
#     whether a pin means anything; ref-check.sh covers the name rules.
#   - Any meaning beyond "the validator of THIS version is content". A newer
#     Claude Code may reject or warn on more; bumping the pin is how that is
#     found, on purpose, in a PR.

set -eu

# The validator and its host must not phone home or self-update mid-check; CI
# sets the same two variables on the job, this keeps a local run equivalent.
DISABLE_AUTOUPDATER=1
CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
export DISABLE_AUTOUPDATER CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC

usage() {
  echo "plugin-validate: usage: plugin-validate.sh <claude-binary> <plugin-dir> <expected-version>" >&2
  exit 2
}

[ "$#" -ge 3 ] || usage
[ "$#" -le 3 ] || usage
# An empty argument is a usage mistake too — most often a pin that a `sed` over
# ci.yml failed to extract — and would otherwise surface as a misleading
# "version mismatch ... starting with " "".
[ -n "$1" ] && [ -n "$2" ] && [ -n "$3" ] || usage

bin=$1
dir=$2
expected=$3

# Print $1 if it holds anything, else say nothing was extracted and quote the
# start of the validator's JSON, so a failure is never reported without a reason.
or_raw() {
  if [ -n "$1" ]; then
    printf '%s' "$1"
  else
    printf '  (nothing extracted; JSON starts: %s)' "$(head -c 400 "$json")"
  fi
}

# printf-style failure with the shared prefix. The format is always a literal at
# the call sites below.
die() {
  fmt=$1; shift
  # shellcheck disable=SC2059 # fmt is a literal at every call site
  printf "plugin-validate: $fmt\n" "$@" >&2
  exit 1
}

command -v jq >/dev/null 2>&1 || {
  echo "plugin-validate: jq is required but was not found on PATH" >&2
  exit 2
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Signal handlers just exit (with the conventional 128+signum code); that exit
# *also* fires the EXIT trap above, so cleanup still runs. Same pattern, same
# reason, as scripts/ref-check.sh: a handler that only removed $tmp would clean
# up and then keep running with a deleted tmpdir instead of stopping.
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
json=$tmp/validate.json

# --- 1. the binary runs and is the expected version ---
# stdout and stderr are kept apart: only the first line of stdout is the
# version, and stderr is only for saying why the binary could not run.
if ! ver_out=$("$bin" --version 2>"$tmp/version.err"); then
  die 'binary "%s" could not be run (--version failed) — stdout: %s; stderr: %s' "$bin" "$ver_out" "$(head -c 400 "$tmp/version.err")"
fi
ver=$(printf '%s\n' "$ver_out" | head -n 1)
case $ver in
  "$expected "*) ;;
  *) die 'version mismatch: "%s --version" printed "%s", expected a line starting with "%s " — wrong install or a forgotten pin bump' "$bin" "$ver" "$expected" ;;
esac

# --- 2. output exists and is a JSON object ---
# Exit status ignored on purpose (see header); stderr kept aside so an empty
# stdout can say why.
"$bin" plugin validate "$dir" --json >"$json" 2>"$tmp/validate.err" || true

if [ ! -s "$json" ]; then
  die 'validate produced no stdout for "%s" — refusing to report a false clean pass. stderr: %s' "$dir" "$(head -c 400 "$tmp/validate.err")"
fi

if ! jq empty "$json" >/dev/null 2>&1; then
  die 'validate stdout does not parse as JSON. First bytes: %s' "$(head -c 200 "$json")"
fi
if ! jq -se 'length == 1' "$json" >/dev/null 2>&1; then
  die 'validate stdout is not exactly one JSON value — refusing to read a stream. First bytes: %s' "$(head -c 200 "$json")"
fi
if ! jq -e 'type == "object"' "$json" >/dev/null 2>&1; then
  die 'validate stdout is not a JSON object — refusing to read it. First bytes: %s' "$(head -c 200 "$json")"
fi

# --- 3. the verdict ---
# `|| true`: a malformed errors list must not abort the printing before the die.
# Directory findings of severity "error" are included because a failure can be
# carried by them alone; if nothing at all could be extracted, or_raw prints the
# start of the JSON instead.
if ! jq -e '.success == true' "$json" >/dev/null 2>&1; then
  detail=$(jq -r '[.manifest.errors[]?, .contents[]?.errors[]?, (.directory.findings[]? | select(.severity == "error"))][] | "  - \(.path // .code // "?"): \(.message)"' "$json" 2>/dev/null || true)
  die 'validator reported success=false for "%s":\n%s' "$dir" "$(or_raw "$detail")"
fi

# --- 4. manifest errors, manifest warnings, content errors ---
for kind in errors warnings; do
  if ! jq -e --arg k "$kind" '(.manifest[$k] | type) == "array" and (.manifest[$k] | length) == 0' "$json" >/dev/null 2>&1; then
    detail=$(jq -r --arg k "$kind" '.manifest[$k][]? | "  - \(.path // .code // "?"): \(.message)"' "$json" 2>/dev/null || true)
    die 'manifest %s is not an empty list:\n%s' "$kind" "$(or_raw "$detail")"
  fi
done
if ! jq -e '(.contents | type) == "array" and all(.contents[]; (.errors | type) == "array") and ([.contents[].errors[]] | length) == 0' "$json" >/dev/null 2>&1; then
  detail=$(jq -r '.contents[]? | .file as $f | .errors[]? | "  - \($f): \(.path // .code // "?"): \(.message)"' "$json" 2>/dev/null || true)
  die 'content errors is not an empty list (despite success=true):\n%s' "$(or_raw "$detail")"
fi

# --- 5. content warnings: exactly one, and it is the known one ---
root_msg='CLAUDE.md at the plugin root is not loaded as project context'
# Same shape rule as check 4's content errors: `.warnings[]?` would iterate an
# object's values, so an object holding the root message would count as "one".
if ! jq -e '(.contents | type) == "array" and all(.contents[]; (.warnings | type) == "array")' "$json" >/dev/null 2>&1; then
  die 'content warnings are not all lists — refusing to count them:\n%s' "$(or_raw '')"
fi
n=$(jq '[.contents[]?.warnings[]?] | length' "$json" 2>/dev/null) || n=-1
if [ "$n" != 1 ]; then
  detail=$(jq -r '.contents[]? | .file as $f | .warnings[]? | "  - \($f): \(.message)"' "$json" 2>/dev/null || true)
  die 'expected exactly 1 content warning (the root CLAUDE.md one), found %s:\n%s' "$n" "$(or_raw "$detail")"
fi
if ! jq -e --arg m "$root_msg" '[.contents[]?.warnings[]?][0].message | type == "string" and startswith($m)' "$json" >/dev/null 2>&1; then
  detail=$(jq -r '.contents[]? | .file as $f | .warnings[]? | "  - \($f): \(.message)"' "$json" 2>/dev/null || true)
  die 'the one content warning is not the root CLAUDE.md warning:\n%s' "$(or_raw "$detail")"
fi
# ...and it is attached to THIS plugin's root CLAUDE.md, not the same text on
# another file. 2.1.332 and 2.1.340 report `.file` as an absolute path; both the logical
# and the physical (symlink-resolved) spelling of the root are accepted.
root_l="$(CDPATH='' cd -- "$dir" && pwd -L)/CLAUDE.md"
root_p="$(CDPATH='' cd -- "$dir" && pwd -P)/CLAUDE.md"
if ! jq -e --arg l "$root_l" --arg p "$root_p" '[.contents[] | select((.warnings | length) > 0) | .file][0] | . == $l or . == $p' "$json" >/dev/null 2>&1; then
  detail=$(jq -r '.contents[]? | select((.warnings | length) > 0) | "  - \(.file)"' "$json" 2>/dev/null || true)
  die 'the root CLAUDE.md warning is attached to another file (expected %s):\n%s' "$root_l" "$(or_raw "$detail")"
fi

# --- 6. directory findings: ICON_MISSING only ---
if ! jq -e '(.directory.findings | type) == "array"' "$json" >/dev/null 2>&1; then
  die 'directory.findings is missing or not a list — the directory review did not report; refusing to report a false clean pass'
fi
bad=$(jq -r '[.directory.findings[] | select((.code // "") != "ICON_MISSING") | "  - \(.code // "?") (\(.severity // "?")): \(.message // "")"][]' "$json" 2>/dev/null) \
  || die 'could not evaluate directory.findings — malformed entries'
if [ -n "$bad" ]; then
  die 'directory findings other than ICON_MISSING:\n%s' "$bad"
fi

echo "plugin-validate: clean — $ver accepts \"$dir\" with only the expected root CLAUDE.md warning and ICON_MISSING"
