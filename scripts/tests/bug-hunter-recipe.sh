#!/usr/bin/env bash
#
# bug-hunter-recipe.sh — fixture tests for the disposable-copy block in
# agents/bug-hunter.md. That block is load-bearing shell shipped as prose: it
# took six review passes to converge, and each pass found regressions the
# previous fix introduced. Only fixtures caught them, so they run in CI.
#
# The block is extracted from the agent file itself (the only ```bash fence
# there), so what is tested is what ships. BH_RECIPE=<file> tests another
# copy instead — that is how a mutant is checked: an older or broken block
# must fail at least one case here.
#
# Each case asserts the specific outcome or refusal message, never only an
# exit status. Usage, from anywhere:  bash scripts/tests/bug-hunter-recipe.sh

set -u

root=$(cd "$(dirname "$0")/../.." && pwd) || { echo "bug-hunter-recipe: cannot find the repo root" >&2; exit 2; }
F=$(mktemp -d) || { echo "bug-hunter-recipe: mktemp failed" >&2; exit 2; }
trap 'rm -rf "$F"' EXIT
# Fixture setup must not inherit the caller's git state (a hook exports
# GIT_DIR / GIT_INDEX_FILE) or global config (hooks, templates, signing).
# The recipe runs under its own scrub; the inherited-state cases below
# re-add what they test, per call.
for v in $(compgen -e); do case $v in GIT_*) unset "$v" ;; esac; done
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

R="$F/recipe.sh"
if [ -n "${BH_RECIPE:-}" ]; then
  cp "$BH_RECIPE" "$R" || exit 2
else
  # Fences in the agent file are indented two spaces (they sit in a list).
  tr -d '\r' < "$root/agents/bug-hunter.md" \
    | awk '/^  ```bash$/ { n++; f = 1; next } f && /^  ```$/ { f = 0 } f { sub(/^  /, ""); print } END { if (n != 1) exit 3 }' > "$R" \
    || { echo "bug-hunter-recipe: expected exactly one \`\`\`bash block in agents/bug-hunter.md" >&2; exit 2; }
fi
grep -q -- '--- reproduction from here on ---' "$R" \
  || { echo "bug-hunter-recipe: extracted block has no reproduction marker — extraction is broken" >&2; exit 2; }

pass=0; fail=0
ok() { echo "ok   $1"; pass=$((pass + 1)); }
ko() { echo "FAIL $1: $2"; fail=$((fail + 1)); }

# A directory link pointing outside the repo. On Windows (Git Bash) `ln -s`
# silently deep-copies, so use a junction — what Git for Windows walks into.
linkdir() { # $1 = link path (in the current dir), $2 = target dir
  case $(uname -s) in
    # Unquoted on purpose: quotes inside `cmd //c` do not survive Git Bash's
    # argument conversion. A path with a space fails here, and the existence
    # check in the caller then reports it instead of passing vacuously.
    MINGW*|MSYS*|CYGWIN*) cmd //c "mklink /J $1 $(cygpath -w "$2")" > /dev/null ;;
    *) ln -s -- "$2" "$1" ;;
  esac
}
unlinkdir() { # $1 = absolute link path
  case $(uname -s) in
    MINGW*|MSYS*|CYGWIN*) cmd //c "rmdir $(cygpath -w "$1")" > /dev/null 2>&1 ;;
    *) rm -f "$1" ;;
  esac
}

# --- fixture repo: tracked, deleted (including the LAST file listed, which
# once aborted the copy under pipefail), a name with a space, a plan file, an
# ignored secret, an untracked file, and a nested repo with its own secret.
repo="$F/repo"; mkdir -p "$repo"; cd "$repo" || exit 2
git init -q; git config user.email t@t.invalid; git config user.name t
# A set core.autocrlf, so the autocrlf-carried case checks a real value.
git config core.autocrlf false
printf 'a\n' > tracked.txt; printf 'gone\n' > deleted.txt; mkdir -p sub docs/plans
printf 'x\n' > "sub/with space.txt"; printf 'p\n' > docs/plans/2026-01-01-x.md
printf '.env\n' > .gitignore; printf 'SECRET=1\n' > .env
printf 'z\n' > zz-deleted.txt
git add -A; git commit -qm init; rm deleted.txt zz-deleted.txt
printf 'new\n' > untracked.txt
mkdir nested; (cd nested && git init -q && printf 'k\n' > .env && printf '.env\n' > .gitignore && printf 'pub\n' > pub.txt)
hk="$F/hooks"; mkdir -p "$hk"; printf '#!/bin/sh\necho HOOK-OUTSIDE\n' > "$hk/pre-commit"; chmod +x "$hk/pre-commit"
mkdir -p "$F/tpl/hooks"; cp "$hk/pre-commit" "$F/tpl/hooks/"
mkdir -p "$F/outside"; echo CANARY > "$F/outside/id_rsa"

run() { # $1 = cwd, rest = the reproduction appended to the block
  local cwd=$1; shift
  (cd "$cwd" && bash -c "$(cat "$R")
$*" 2>&1)
}

# copy holds tracked + untracked files, not plans, ignored files, deleted
# files or the nested repo's ignored secret
o=$(run "$repo" 'ls -A; ls -A sub; [ -e docs/plans/2026-01-01-x.md ] && echo HASPLANS; [ -e .env ] && echo HASENV; [ -e deleted.txt ] && echo HASDEL; [ -e nested/.env ] && echo HASNESTEDENV')
case $o in *HASPLANS*|*HASENV*|*HASDEL*|*HASNESTEDENV*) ko copy-contents "$o" ;; *untracked.txt*"with space.txt"*) ok copy-contents ;; *) ko copy-contents "$o" ;; esac

o=$(run "$repo/sub" 'ls tracked.txt untracked.txt')
case $o in *tracked.txt*untracked.txt*) ok from-subdirectory ;; *) ko from-subdirectory "$o" ;; esac

o=$(GIT_DIR="$F/nope/.git" run "$repo" 'ls tracked.txt')
case $o in *tracked.txt*) ok inherited-GIT_DIR ;; *) ko inherited-GIT_DIR "$o" ;; esac

# hooks injected through inherited git config never fire in the copy
for mode in params count template; do
  case $mode in
    params) o=$(GIT_CONFIG_PARAMETERS="'core.hookspath'='$hk'" run "$repo" 'git init -q && git add -A && git commit -qm x && git rev-list --count HEAD') ;;
    count) o=$(GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0="$hk" run "$repo" 'git init -q && git add -A && git commit -qm x && git rev-list --count HEAD') ;;
    template) o=$(GIT_TEMPLATE_DIR="$F/tpl" run "$repo" 'git init -q && git add -A && git commit -qm x && git rev-list --count HEAD') ;;
  esac
  case $o in *HOOK-OUTSIDE*) ko "hook-$mode" "$o" ;; *1) ok "hook-$mode" ;; *) ko "hook-$mode" "$o" ;; esac
done

# a temp dir inside the repo is refused, with its message, and leaves nothing.
# The upper-case variant matters on case-insensitive filesystems (Windows,
# macOS); on Linux that path does not exist and mktemp refuses instead.
mkdir -p "$repo/tmpin"
o=$(TMPDIR="$repo/tmpin" run "$repo" 'echo REACHED')
case $o in *REACHED*) ko tmp-inside-repo "$o" ;; *"temp dir is inside the repo; refused"*) ok tmp-inside-repo ;; *) ko tmp-inside-repo "$o" ;; esac
up=$(printf %s "$repo/tmpin" | tr '[:lower:]' '[:upper:]')
if [ -d "$up" ]; then
  o=$(TMPDIR="$up" run "$repo" 'echo REACHED')
  case $o in *REACHED*) ko tmp-inside-upper-case "$o" ;; *"temp dir is inside the repo; refused"*) ok tmp-inside-upper-case ;; *) ko tmp-inside-upper-case "$o" ;; esac
else
  echo "skip tmp-inside-upper-case (case-sensitive filesystem; nothing to test)"
fi
if [ -z "$(ls -A "$repo/tmpin")" ]; then ok tmp-inside-nothing-left; else ko tmp-inside-nothing-left "$(ls -A "$repo/tmpin")"; fi

# the environment scrub is an allowlist: unknown secrets are gone, git works
o=$(FAKE_SMTP_PASS=1 FAKE_JWT=1 REDIS_URL=redis://u:p@h gh_token_fake=1 KUBECONFIG=/k run "$repo" 'env | cut -d= -f1 | sort | tr "\n" " "; echo; command -v git >/dev/null && echo GITOK')
case $o in *FAKE_*|*REDIS_URL*|*gh_token*|*KUBECONFIG*) ko env-allowlist "$o" ;; *GITOK*) ok env-allowlist ;; *) ko env-allowlist "$o" ;; esac

# shellcheck disable=SC2016 # $bh expands inside the block, not here
o=$(run "$repo" 'echo BH=$bh'); d=${o##*BH=}
if [ -n "$d" ] && [ ! -e "$d" ]; then ok trap-removes-copy; else ko trap-removes-copy "$o"; fi

o=$(run "$F" 'echo REACHED')
case $o in *REACHED*) ko outside-any-repo "$o" ;; *"bug-hunter: not inside a git work tree"*) ok outside-any-repo ;; *) ko outside-any-repo "$o" ;; esac

o=$(run "$repo" 'git config --get core.autocrlf || echo UNSET')
exp=$(cd "$repo" && { git config --get core.autocrlf || echo UNSET; })
if [ "${o##*$'\n'}" = "$exp" ]; then ok autocrlf-carried; else ko autocrlf-carried "got $o want $exp"; fi

o=$(run "$repo" 'true')
if [ -z "$o" ]; then ok quiet; else ko quiet "$o"; fi

st=$(cd "$repo" && git status --porcelain | sort | tr '\n' '|')
if [ "$st" = " D deleted.txt| D zz-deleted.txt|?? nested/|?? untracked.txt|" ]; then ok real-repo-untouched; else ko real-repo-untouched "$st"; fi

# a directory link to outside the repo is not followed into the copy —
# including one whose name starts with a dash (it once read as an option)
for name in junc -j; do
  (cd "$repo" && linkdir "$name" "$F/outside")
  # A link that failed to appear would make this case pass vacuously.
  if [ ! -e "$repo/$name/id_rsa" ]; then ko "dir-link-$name" "the link was not created"; continue; fi
  o=$(run "$repo" "ls -A; [ -e ./$name/id_rsa ] && echo COPIED-SECRET")
  case $o in *COPIED-SECRET*) ko "dir-link-$name" "$o" ;; *tracked.txt*) ok "dir-link-$name" ;; *) ko "dir-link-$name" "$o" ;; esac
  unlinkdir "$repo/$name"
done

# a spoofed BASH_VERSION under another shell is refused
if command -v dash > /dev/null; then
  o=$(cd "$repo" && BASH_VERSION=5 dash -c "$(cat "$R")
echo REACHED" 2>&1)
  case $o in *REACHED*) ko bash-guard-spoof "$o" ;; *"run this block in bash"*) ok bash-guard-spoof ;; *) ko bash-guard-spoof "$o" ;; esac
else
  ko bash-guard-spoof "dash is not installed, so the case cannot run"
fi

# an inherited exported function shadowing git never runs
# shellcheck disable=SC2329 # invoked indirectly, through the exported function
git() { echo FUNC-GIT-RAN; command git "$@"; }
export -f git
o=$(cd "$repo" && bash -c "$(cat "$R")
git --version" 2>&1)
unset -f git
case $o in *FUNC-GIT-RAN*) ko exported-function "$o" ;; *"git version"*) ok exported-function ;; *) ko exported-function "$o" ;; esac

echo "bug-hunter-recipe: $pass passed, $fail failed"
# A run that passed nothing proves nothing.
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
