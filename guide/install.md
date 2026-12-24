# Install, uninstall, the plugin route and your own skills

The [README](../README.md#quick-start) has the two-line version.

## What's in here, in full

| File | What it is |
|---|---|
| [`CLAUDE.md`](../CLAUDE.md) | Always-on rules Claude Code loads every session: the model-tier table, the three gears, and the hard rules. Deliberately small — the procedure lives in the skill below. |
| [`skills/`](../skills/) | On-demand [skills](https://docs.claude.com/en/docs/claude-code/skills). [`plan-gates`](../skills/plan-gates/SKILL.md) is the full plan → gate → commit procedure, and ships the opt-in [plan gate](#plan-gate) hook and [review verdict](#review-verdict) hooks; [`test`](../skills/test/SKILL.md) enforces the "test everything" pass; [`example-skill`](../skills/example-skill/SKILL.md) is a documented template. |
| [`agents/`](../agents/) | [Subagents](https://docs.claude.com/en/docs/claude-code/sub-agents): the adversarial [`security-critic`](../agents/security-critic.md) and [`architecture-critic`](../agents/architecture-critic.md) (read-oriented tools, findings-only output), a diff-stage bug critic, [`bug-hunter`](../agents/bug-hunter.md), that reproduces defects by running code in a disposable copy (findings-only output), an [`implementer`](../agents/implementer.md) that builds strictly from the approved plan (no web/research tools), a [`test-runner`](../agents/test-runner.md) specialist, and an [`Explore`](../agents/explore.md) override pinned to the fast tier. (If your Claude Code version doesn't let a user agent shadow the built-in name, the environment route does not help: `CLAUDE_CODE_SUBAGENT_MODEL` alone — only a *default* since 2.1.251 — leaves the built-in Explore untouched, and adding `CLAUDE_CODE_SUBAGENT_MODEL_FORCE=1` (2.1.257) moves *every* subagent, the `opus`-pinned critics and this override included. Don't set it; a critic report whose `model:` line isn't `opus` is the sign to check your environment for it. Prefer the override file.) |
| [`settings.json`](../settings.json) | Mostly permission hygiene: blocks the **Read tool** from secret paths (`.env*`, `secrets/`, `*.pem`/`*.key`, `~/.ssh`, `~/.aws`), denies the common force-push forms, asks before **every** push, allow-lists routine git commands. Plus one advisory behavioural default — `workflowSizeGuideline: small`, which asks Claude to aim under 5 agents in any *dynamic workflow* it writes. That is a different mechanism from this repo's own subagents, which it does not touch — and it is advice, not a cap. Setting it from a settings file needs ≥ 2.1.219 (`/config` has offered it since 2.1.202; both per the CHANGELOG, and the key is in the 2.1.340 binary). If you merge this file by hand, merge the `permissions` block first and independently: it is the part that is load-bearing. And note the direction the installer's symlink runs — once linked, upstream changes to this file land in your live config on `git pull`, so `cp -L` it to a real file if you want to gate that. |
| [`.claude-plugin/`](../.claude-plugin/plugin.json) | Plugin manifest, so the skills + agents can also be loaded as a namespaced [plugin](https://docs.claude.com/en/docs/claude-code/plugins). |
| [`scripts/`](../scripts/) | The leak guard, [`run-stats.sh`](../scripts/run-stats.sh) (the run-stats aggregator), [`ref-check.sh`](../scripts/ref-check.sh), which asserts the docs and the `agents/`+`skills/` tree still name each other correctly, [`version-check.sh`](../scripts/version-check.sh), which asserts a release tag matches the plugin manifest, and [`plugin-validate.sh`](../scripts/plugin-validate.sh), which asserts the plugin tree validates under a pinned Claude Code, with only the expected warnings. **Not** symlinked by the installer — run these from the clone. |
| [`install.sh`](../install.sh) / [`install.ps1`](../install.ps1) | Symlink the above into `~/.claude`. Idempotent; backs up anything it would overwrite. |
| [`CHANGELOG.md`](../CHANGELOG.md) | What changed per release, and what major/minor/patch mean for a config repo. Tags track the version in the plugin manifest — pin a clone with `git checkout v1.1.0` if you don't want `main` to move under you. |
| [`.claude/CLAUDE.md`](../.claude/CLAUDE.md) | Guidance for working **on this repo** — commands, the layering rules, and the CI invariants that prose edits break. The only tracked file under `.claude/`, and the counterpart to the row at the top of this table: that `CLAUDE.md` is the shipped product and loads everywhere, this one is project memory here and ships to nobody's `~/.claude`. Not installed, not in the reference checker's corpus. |

## Install

```bash
git clone https://github.com/JulesNsenda/claude-workflow.git
cd claude-workflow
```

**macOS / Linux:**

```bash
./install.sh            # or: ./install.sh --dry-run  to preview
```

**Windows (PowerShell):**

```powershell
.\install.ps1           # or: .\install.ps1 -DryRun  to preview
```

Then restart Claude Code.

### What the installer does

It creates symlinks so `~/.claude` points back at this repo — edit a file here and
the change is live everywhere immediately, and `git pull` updates your config:

```
~/.claude/CLAUDE.md          ->  <repo>/CLAUDE.md
~/.claude/settings.json      ->  <repo>/settings.json    (unless a real settings.json exists)
~/.claude/agents/<name>.md   ->  <repo>/agents/<name>.md (one link per agent file)
~/.claude/skills/<name>      ->  <repo>/skills/<name>    (one link per skill folder)
```

It is **safe to re-run**. Any existing *real* file at a target is moved to
`<target>.backup.<timestamp>` before the symlink is created; existing symlinks are
replaced in place. **Exception: `settings.json` is never displaced** — an
existing real settings file holds your accumulated permission decisions and
hook wiring, so the installer skips it and tells you to merge the repo's
[`settings.json`](../settings.json) manually — and until you merge it, **none of
the repo's permission rules are active** for you. A `settings.json` that is a
symlink pointing somewhere else (say, into a dotfiles repo) gets the same
treatment: it is left alone, not re-pointed at this repo. "Is this link
mine?" is decided by file identity (`-ef` in the shell, the resolved path in
PowerShell), not by comparing the link text, so a relative link to this repo's
`settings.json` is recognised as yours and left as is. A **dangling** symlink
(its target is gone, or only unmounted for now) holds no data, so it is
re-linked to the repo — but the link itself is first kept as
`settings.json.backup.<timestamp>`, so the old pointer stays restorable.

To make the merge less of a guess, the installer then runs a **drift report**
and prints every setting the repo has that yours lacks or differs on, e.g.
`settings drift: missing ["permissions","deny"] "Read(.env)"`. It prints paths and the
repo's values only — never a value from your file. Drift arrives with a
`git pull`, not just at install time, so re-run the report afterwards:

```bash
sh scripts/settings-drift.sh settings.json ~/.claude/settings.json
```
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\settings-drift.ps1 -Repo .\settings.json -Live $env:USERPROFILE\.claude\settings.json
```

The installers print this command for you at the end of the report (`sh` plus
shell-quoted paths; on Windows the current PowerShell host with
`-NoProfile -ExecutionPolicy Bypass -File` and single-quoted paths), so it
pastes as it stands.

The shell version needs `jq`; without it, it says `settings drift: not checked - jq
not found` and changes nothing (the PowerShell version has no dependencies). The
report is **one-directional**: it sees what the repo adds, not what it later
removes, so a rule dropped from the repo's `settings.json` stays in your merged
file until you delete it — the CHANGELOG lists such removals.

### Uninstall

```bash
./install.sh --uninstall      # macOS / Linux
```
```powershell
.\install.ps1 -Uninstall      # Windows
```

Removes the links this repo owns and restores the newest backup of anything the
installer displaced. Links pointing anywhere else are left strictly alone. Both
modes accept the dry-run flag.

A project you opted into the [plan gate](#plan-gate) keeps its entry, and with
the script unlinked every edit there is denied: take the entry out of those
projects first. [Review verdict](#review-verdict) entries left behind do nothing:
their command line ends `exit 0` with or without the script.

> **Windows notes:** `install.sh` deliberately **refuses to run under git-bash /
> MSYS / Cygwin** — `ln -s` there silently *copies* instead of linking, which
> would leave stale files that never receive repo updates. Use `install.ps1`.
> File symlinks need Developer Mode (*Settings → Privacy & security → For
> developers*) or an elevated shell; skill *directories* fall back to a Junction,
> which needs neither — so skills always link cleanly, and only the *file* links
> (`CLAUDE.md`, `settings.json`, `agents/*.md`) require the one-time Developer
> Mode toggle.

### Alternative: load as a plugin

The repo doubles as a Claude Code [plugin](https://docs.claude.com/en/docs/claude-code/plugins)
(`.claude-plugin/plugin.json` at the root; `skills/` and `agents/` are
auto-discovered). Loading it as a plugin gets you the skills and agents,
namespaced and conflict-free — but **not** `CLAUDE.md` or `settings.json`:
plugins don't contribute a root `CLAUDE.md` as context, and permission settings
stay yours — so the repo's `settings.json` permission rules (secret-file read
denies, force-push denies, ask-before-push) are not applied; copy its
`permissions` block over if you want them. The symlink
installer remains the full-fidelity path; the plugin is the low-commitment one.
The opt-in [plan gate](#plan-gate) and [review verdict](#review-verdict) need
the symlink install too: their entries run scripts under `~/.claude/skills/`,
which a plugin load does not create.
**Pick one path, not both** — loading both registers every skill and agent twice
(once bare, once plugin-namespaced).

The plugin is named `gated-workflow`, not `claude-workflow` like the repo. Claude
Code's validator (2.1.332, unchanged in 2.1.340) reserves the prefixes `claude-`, `anthropic-`,
`anthropics-` and `cc-plugin-`; the exact names `claude`, `anthropic`,
`anthropics`, `claude-code` and `claude-mods`; and "official" beside
claude/anthropic. (Found by running `claude plugin validate`; the changelog
doesn't mention it. It is `claude plugin validate` — and so marketplace
submission — that refuses the old name; `--plugin-dir` still loads it.)
Everything it ships is namespaced `gated-workflow:<name>`. There is no
marketplace manifest, so there is no `/plugin install` line — a
`.claude-plugin/marketplace.json` would allow a one-step install and is declined
for now: it is a second manifest for `claude plugin validate` to check, with its
own warnings for the CI assertions to absorb. Load it from a clone:

```bash
claude --plugin-dir /path/to/claude-workflow
```

`--plugin-dir` is session-only: pass it on every launch (a shell alias works).

Under a plugin load the `Explore` override is `gated-workflow:Explore` and does
**not** shadow the built-in `Explore` the way the symlinked `agents/explore.md`
does. The shipped skills name agents bare (`Explore`, `security-critic`, …), so
bare `Explore` resolves to the built-in (not the fast tier) and fast-tier
discovery doesn't happen unless you ask for `gated-workflow:Explore`; whether
the bare names of the other agents resolve to their `gated-workflow:` versions
is not verified. The symlink installer is the route where the skills work as
written.

Upgrading from 1.x, where the plugin was named `claude-workflow`:

- **`--plugin-dir` users:** nothing to uninstall. After pulling, the clone's
  manifest says `gated-workflow`; stop pointing at any separate old copy.
- **Self-hosted marketplace installs:** run
  `claude plugin uninstall claude-workflow@<marketplace> --scope <scope>` (the
  scope you installed at; it defaults to `user`), then check `claude plugin list`
  (session-only plugins show there only when you pass the same `--plugin-dir`
  flags). Rename the entry in your `marketplace.json` to `gated-workflow` — the
  old name now fails validation — and run
  `claude plugin install gated-workflow@<marketplace>`.
- **Both:** update any permission rules or hook matchers that name
  `claude-workflow:<name>` to `gated-workflow:<name>` — a deny that matches
  nothing silently stops protecting.

## Plan gate

An opt-in `PreToolUse` hook, wired per project, that holds the full-gear approval
stop. In a project that opts in, a call of the file tools (`Edit`, `Write`,
`NotebookEdit`; the matcher also names `MultiEdit` in case it returns) on a file
inside the project is denied unless a plan is marked approved. Plan files under `docs/plans/` stay writable, so the plan can be
written while the gate is shut, and edits outside the project pass. A project
that has not opted in carries no hook.

What counts as a plan, and as approved, is defined in the header of
[`plan-gate.sh`](../skills/plan-gates/plan-gate.sh). The
[`plan-gates`](../skills/plan-gates/SKILL.md) procedure writes it: a draft plan,
marked approved on your approval, and closed when the run ends or stops.

**It needs:**

- The symlink install. The hook runs
  `~/.claude/skills/plan-gates/plan-gate.sh`; a plugin load alone puts nothing
  there, so every edit is denied with "the gate script is missing".
- `jq` on `PATH`, and `git` to find the project root.
- On Windows, Git Bash as well as `jq` (Git for Windows ships none). Without Git
  Bash, expect every edit in an opted-in project to be blocked, the override
  included, because PowerShell cannot run the hook's command line. Nothing here
  was run on Windows, and which shell Claude Code picks for this hook there is
  unmeasured.
- A Claude Code that honours a hook's `onFailure: "block"`; without that, a hook
  that times out lets the edit through. What was measured, and on which version:
  [harness assumptions](./harness.md#hooks-what-the-plan-gate-relies-on).

### Opt a project in

Opt in at the top of the git work tree
(`git -C /path/to/project rev-parse --show-toplevel`). An entry there covers
every session started anywhere in the work tree or its linked worktrees, while
one in a package of a monorepo runs only for sessions started exactly in that
package (and then gates the whole work tree). That follows from
[where Claude Code loads project settings from](./harness.md#hooks-what-the-plan-gate-relies-on).

The entry goes in `.claude/settings.local.json`, which is yours alone. Paste
this from the clone, with your project in the first line (git 2.31 or later):

```bash
p=/path/to/project
h=skills/plan-gates/plan-gate-hook.json
f=$p/.claude/settings.local.json
merged=
mkdir -p "$p/.claude"
if [ -e "$f" ] || [ -L "$f" ]; then
  t=$(mktemp "$f.XXXXXX") &&
    jq --slurpfile h "$h" '.hooks.PreToolUse = ((.hooks.PreToolUse // []) - $h[0].hooks.PreToolUse + $h[0].hooks.PreToolUse)' "$f" > "$t" &&
    [ -s "$t" ] && mv "$t" "$f" && merged=1
  [ -n "$merged" ] || rm -f "$t"
else
  cp "$h" "$f" && merged=1
fi
if [ -n "$merged" ]; then
  jq -r 'if .disableAllHooks == true then "WARNING: disableAllHooks is true, so the gate will not run" else empty end,
    if .env.CLAUDE_PLAN_GATE == "off" then "WARNING: env.CLAUDE_PLAN_GATE is off, so the gate is overridden" else empty end' "$f"
  if x=$(git -C "$p" rev-parse --path-format=absolute --git-path info/exclude); then
    mkdir -p "${x%/*}"
    [ -z "$(tail -c1 "$x" 2>/dev/null)" ] || echo >> "$x"
    for l in .claude/settings.local.json; do
      grep -qxF "$l" "$x" 2>/dev/null || echo "$l" >> "$x"
    done
  fi
else
  echo "NOT opted in: $f was not changed" >&2
fi
```

The merge keeps your other keys and `PreToolUse` entries, and running it again
adds nothing. A merged file is a regular one that only you can read, also where a
link was. A file it cannot merge (not JSON, empty, a dangling link) is left
alone. The last part keeps the entry out of git through the repository's
`info/exclude`, without touching `.gitignore`; outside git it only says that
there is no repository. To keep your plans out of git as well, add `docs/plans/`
to the `for` line.

Committing the entry in `.claude/settings.json` instead gates every teammate, who
then needs this workflow installed too.

### Check it

A gate that is not loaded looks exactly like one with an approved plan. First
list the plans already marked approved, and close any you do not mean to be open:

```bash
grep -l '^Status: approved' "$p"/docs/plans/*.md
```

"No such file" means there are no plans. The list can name too many: it matches
the line anywhere in a file, while the gate reads only the one above the first
`## ` heading.

Then, in a **new** session in the project, ask Claude to create a new throwaway
file, say `gate-check.txt`. With the gate on, the write fails with
`plan gate: no open approved plan`, Claude asks you to approve a plan, and no
`gate-check.txt` appears. Delete the draft plan it may have left under
`docs/plans/`. If the file is there, the gate did not run, or it was written
through `Bash` (the transcript shows which).

A merged entry is a copy, so after a `git pull` of the clone compare it with the
[drift report](#what-the-installer-does) the installer uses
(`settings-drift.ps1` takes the same two files as `-Repo` and `-Live`):

```bash
sh scripts/settings-drift.sh skills/plan-gates/plan-gate-hook.json /path/to/project/.claude/settings.local.json
```

It compares only the entry's text: a clean report does not say the hook runs
(`disableAllHooks`, say, or a launch that never loads the file). The entry is
compared whole, so once it changes upstream the report calls the new one missing.
Remove your old entry before you paste the block again, or both stay: the report
looks one way only and will not mention the leftover.

### Override

For a hotfix, start Claude Code with the variable set on its process.
`--continue` takes the conversation with you:

```bash
CLAUDE_PLAN_GATE=off claude --continue
```

```powershell
$env:CLAUDE_PLAN_GATE = 'off'; claude --continue
Remove-Item Env:CLAUDE_PLAN_GATE   # afterwards, or the shell keeps it
```

Every edit then passes, and each shows
`plan gate OFF for this session (override set)`. Only the value `off` does this.

### What to expect

- The gate knows nothing of the gears: a one-line fix is denied too. Approve a
  short plan, and have it closed once the fix is in, or use the override.
- One approved plan opens the whole project, for every session, until it is
  closed.
- The project root is the top of the git work tree the session started in, else
  the start directory. Plans go in the root's `docs/plans/` (the deny message
  names the directory).
- A session that moves into another worktree mid-way is still judged by the
  checkout it started in. In a worktree inside that checkout (under
  `.claude/worktrees/`), a plan written to the worktree's own `docs/plans/` is
  denied like any source file; the one that counts is the checkout's. A
  session *started* in a linked worktree of an opted-in repository is gated,
  with that worktree as its root
  ([harness assumptions](./harness.md#hooks-what-the-plan-gate-relies-on)).
- In a permission mode that lets `Bash` write without asking, a small fix often
  goes through `sed` instead
  ([measured](./harness.md#hooks-what-the-plan-gate-relies-on)), which is
  [not gated](#what-it-does-not-gate).
- A target that is a symbolic link is denied wherever it sits, because the gate
  does not follow links and the write does. Edit the file by its own path; for
  the installer's `~/.claude` links, that is the file in the clone.

### What it does not gate

This is the complete list of what gets past it.

Writes it never sees, or lets through:

- Writes through `Bash` (`sed -i`, a heredoc, `cp`) and through MCP or plugin
  file tools. The hook sees only the built-in file tools named above.
- Anything under the root's `docs/plans/`, whatever the file is.
- Edits to the main checkout from a session started in a linked worktree: that
  session's root is the worktree, so the main checkout is outside it.
- Anything outside the project root. From an opted-in project that includes, by
  their paths in the clone, the gate's own script and the `settings.json` that a
  symlink install makes your live user settings.

Sessions where it does not run:

- A session started below the opted-in directory, when that directory is not the
  git top of where the session started: a package-level opt-in, or a project that
  is not a git work tree.
- A session started inside a nested repository, whose git top is its own. A
  submodule is expected to behave the same; not measured.

Ways it opens without your approval, or is switched off:

- The approval marker is written by the model. The gate forces the stop; it is
  not proof that you approved.
- A plan left at `Status: approved` (forgotten, or from a run that ended before
  its close) opens every edit in the project, for every session. A tracked one
  travels with git, and does the same in every clone and checkout that has it.
- The override, `CLAUDE_PLAN_GATE=off` on the Claude Code process.
- Settings: `CLAUDE_PLAN_GATE` in an `env` block, `disableAllHooks`, removing the
  entry, `allowManagedHooksOnly` in managed settings, or a nested `claude` run
  with `--bare` or `--safe-mode`.
- `PATH` or `CLAUDE_WORKFLOW_JQ` set in a project `env` block can put another
  `jq` in place, and another absolute `HOME` another script.
- A Claude Code that ignores `onFailure` allows the edit when the hook times out.

Cases where the root is not the one you would pick:

- If `git` is missing or fails, the root is the start directory, so from a
  subdirectory the edits above it pass. A repository owned by another user
  (containers, shared volumes) is such a case on git older than 2.38, which
  cannot be told to trust it.
- A repository owned by another user *above* a project that is not in git becomes
  the root, and its `docs/plans/` decides.
- A repository's own config can move the root (`core.worktree`).
- A `docs` or `docs/plans` symlink: plans in a target outside the root count; with
  a target inside it, the first plan cannot be written.

## Review verdict

Opt-in hooks, wired per project, that let a script and not the session's reading
of the prose say whether the required reviews are in. The harness captures the
report and the effort of each `security-critic`, `architecture-critic` and
`bug-hunter` run, and the session asks the script for `PASS` or `BLOCKED`
([how it decides](./workflow.md#the-computed-review-verdict-opt-in)). A project
that has not opted in carries no hook and runs as before.

The rules are in the header of
[`review-verdict.sh`](../skills/plan-gates/review-verdict.sh); the
[`plan-gates`](../skills/plan-gates/SKILL.md) procedure says when it is run.

**It needs:**

- The symlink install, as the plan gate does: the hooks and the session both run
  `~/.claude/skills/plan-gates/review-verdict.sh`.
- `jq`, on the `PATH` of the hooks and of the session's `Bash` tool.
- `open`, `close` and `tally` run in the `Bash` tool and use
  `~/.local/state/claude-workflow/`, which `open` and `close` write to. A
  sandboxed `Bash` must allow that path, or every pass is blocked.
- git 2.31 or later for the block below, which uses it to keep the entry out of
  git. The script itself runs no git.
- On Windows, Git Bash as well. The three hooks are unmeasured there: a hook that
  cannot run its command line may be read as blocking, which for `SubagentStop`
  keeps every subagent running.
- A reviewer report that is the subagent's last message. Hosted sessions, where
  a report comes back through a tool call instead, are unmeasured and may block
  every pass.

### Opt a project into the verdict

The entries go in `.claude/settings.local.json` and nowhere else, so that they
are yours alone and no teammate runs them unasked. Which sessions they cover is
as for [the plan gate](#opt-a-project-in). Paste this from the clone, with your
project in the first line:

```bash
p=/path/to/project
if [ ! -d "$p" ]; then
  echo "NOT opted in: no directory '$p'" >&2
elif git -C "$p" ls-files --error-unmatch .claude/settings.local.json > /dev/null 2>&1; then
  echo "NOT opted in: $p/.claude/settings.local.json is tracked by git, so a commit would take these hooks to whoever pulls it; it was not changed" >&2
else
  h=skills/plan-gates/review-capture-hook.json
  f=$p/.claude/settings.local.json
  merged=
  why=
  mkdir -p "$p/.claude"
  if [ -e "$f" ] || [ -L "$f" ]; then
    t=$(mktemp "$f.XXXXXX") &&
      jq --slurpfile h "$h" 'reduce ($h[0].hooks | keys_unsorted[]) as $e (.; .hooks[$e] = ((.hooks[$e] // []) - $h[0].hooks[$e] + $h[0].hooks[$e]))' "$f" > "$t" &&
      { [ -s "$t" ] || { why='it holds no JSON, so write {} into it first'; false; }; } &&
      mv "$t" "$f" && merged=1
    [ -n "$merged" ] || rm -f "$t"
  else
    cp "$h" "$f" && merged=1
  fi
  if [ -n "$merged" ]; then
    for s in "$f" "$p/.claude/settings.json"; do
      [ ! -f "$s" ] || jq -r --arg s "$s" '(if .disableAllHooks == true
          then "WARNING: disableAllHooks is true in \($s), so no report will be captured" else empty end),
        (.env // {} | keys[]
          | select(. == "HOME" or . == "PATH" or . == "CLAUDE_WORKFLOW_JQ" or . == "CLAUDE_CODE_SESSION_ID")
          | "WARNING: env.\(.) is set in \($s), and the verdict depends on it")' "$s"
    done
    if x=$(git -C "$p" rev-parse --path-format=absolute --git-path info/exclude 2>/dev/null); then
      mkdir -p "${x%/*}"
      [ -z "$(tail -c1 "$x" 2>/dev/null)" ] || echo >> "$x"
      l=/$(git -C "$p" rev-parse --show-prefix | sed 's/[][*?\\]/\\&/g').claude/settings.local.json
      grep -qxF "$l" "$x" 2>/dev/null || printf '%s\n' "$l" >> "$x"
      git -C "$p" check-ignore -q .claude/settings.local.json ||
        echo "WARNING: $f is not ignored by git, so a commit can take these hooks to whoever pulls it"
    else
      echo "note: $p is not in a git work tree, so nothing was excluded"
    fi
  else
    echo "NOT opted in: $f was not changed${why:+: $why}" >&2
  fi
fi
```

It merges, and treats a file or link it cannot merge, as
[the plan gate's block](#opt-a-project-in) does. The entry is kept out of git
through `info/exclude`, by its path from the top of the work tree, and the block
warns if git still does not ignore the file, as when a `.gitignore` re-includes
it. An exclude does nothing for a file git already tracks, so the block refuses
that one and changes nothing.

It also warns when `disableAllHooks` is true, or an `env` block sets `HOME`,
`PATH`, `CLAUDE_WORKFLOW_JQ` or `CLAUDE_CODE_SESSION_ID`, on which the hooks and
the session must agree. These checks run once, with the block, and read the
project's `.claude/settings.local.json` and `.claude/settings.json` only: user
settings, managed settings and the shell that launches Claude Code are not
checked. After a `git pull` of the clone, compare the merged entries with
the drift report, as under [*Check it*](#check-it), giving it
`skills/plan-gates/review-capture-hook.json`.

### Check the capture

The opt-in applies at the next session start or subagent event: the harness
reloads hooks when `settings.local.json` changes (measured 2.1.357). Start a
**new** session in the project, so that nothing runs before the first of them,
and ask Claude to run this with its `Bash` tool (from your own terminal there is
no session id, and the answer is always "not opted in"):

```bash
case ${HOME:-} in /*) command -p sh "$HOME"/.claude/skills/plan-gates/review-verdict.sh open plan --plan capture_check ;; *) echo 'HOME is not absolute' >&2; false ;; esac
```

`open` printing `pass: p1` and exiting 0 is the check that capture is wired.
`review-verdict: not opted in` (exit 3) means it is not. There is nothing to
close: the next `open` in that session abandons the pass, and as `tally` counts
by plan name, only a tally of `capture_check` ever sees it. This shows that the
capture hooks loaded, not that all three entries are there: with a `Subagent`
one missing, every reviewer reads as `missing` at the first real `close`.

### Take a project out

Remove the three entries, the ones whose command runs `review-verdict.sh capture`
under `SessionStart`, `SubagentStart` and `SubagentStop`, and **start a new
session**. A session that had the hooks keeps its marker in the records, which
outlives them: resumed, or still open, it counts as opted in while nothing is
captured, so every pass there is `BLOCKED`. `disableAllHooks` added mid-session
does the same. Deleting that session's whole `reviews/<session_id>/` also works,
but drops its verdicts and its carry-over.

### Clean up old records

The records are under `~/.local/state/claude-workflow/reviews/`, one directory
per session, holding the reviewers' full reports. A report may quote a secret
from the code, or a weakness you have not fixed, so how long you keep the records,
and what backs them up, matter. Nothing removes them.

Removing a session shrinks `tally`, which the ledger of a run still open is
checked against, and ends the carry-over for a session you resume later. So
remove only sessions whose plans are all finished. A plan is finished when its
marker is `Status: closed` **and** an `Approved by:` line is still in its header,
above the first `## ` heading: a run that shipped keeps that line, one that was
paused loses it. The header of
[`plan-gate.sh`](../skills/plan-gates/plan-gate.sh) owns the marker rule.

With **no Claude Code session open**, and every project that uses the verdict
listed in the `for d` line by its absolute path, this prints the sessions that
are older than 30 days and hold no pass of an unfinished plan. It runs under
`bash`, whatever your shell is, because zsh aborts on a glob that matches
nothing:

```bash
bash <<'EOF'
cd "$HOME/.local/state/claude-workflow/reviews" || exit
find . -mindepth 1 -maxdepth 1 -type d -mtime +30 | while IFS= read -r s; do
  keep=
  { [ -r "$s" ] && [ -x "$s" ]; } || keep=1
  for q in "$s"/p*; do
    [ -d "$q" ] || continue
    { [ -r "$q" ] && [ -x "$q" ]; } || keep=1
    [ -e "$q/pass.json" ] || continue
    plan=$(jq -r .plan "$q/pass.json") || keep=1
    plan=$(printf '%s\n' "$plan" | tr -d '\r')
    [ "$plan" != capture_check ] || continue
    found=
    for d in /path/to/project /path/to/another; do
      m=$d/docs/plans/$plan.md
      { [ -f "$m" ] && [ ! -L "$m" ]; } || continue
      found=1
      hdr=$(sed '/^## /q' "$m" | tr -d '\r')
      { [ "$(printf '%s\n' "$hdr" | grep '^Status:' | head -n 1)" = 'Status: closed' ] &&
        printf '%s\n' "$hdr" | grep -q '^Approved by:'; } || keep=1
    done
    [ -n "$found" ] || keep=1
  done
  [ -n "$keep" ] || printf '%s\n' "$s"
done
EOF
```

It only prints. To remove what it listed, run it again with the last `printf`
line replaced by `[ -n "$keep" ] || rm -rf -- "${s:?}"`. A pass whose plan file
is in none of the listed projects keeps its session; the
[capture check](#check-the-capture)'s pass counts as no pass. Sessions of plans
closed without approval, abandoned or paused, are kept: remove them by hand once
you decide.

### A corrupt record

A `pass.json` that cannot be parsed, in a pass that has a verdict, makes `tally`
answer `verdicts: unknown` for **every** plan, in every session, and a new
session does not clear it. This lists them, and finds this cause only: for any
other, `tally` says on stderr which it met (the script's header, under TALLY,
lists them).

The `jq` filter below is a copy of the one `tally` reads `plan` with in
`review-verdict.sh`; change them together.

```bash
for f in "$HOME"/.local/state/claude-workflow/reviews/*/p*/pass.json; do
  [ -e "${f%/*}/verdict" ] || continue
  jq -es '
    def alnum: (. >= 48 and . <= 57) or (. >= 65 and . <= 90) or (. >= 97 and . <= 122);
    def made_of(ok; most): type == "string" and (explode | length >= 1 and length <= most and all(.[]; ok));
    def slug: made_of(alnum or . == 95 or . == 45 or . == 46; 64);
    length == 1 and (.[0].plan | slug)' "$f" > /dev/null 2>&1 || printf '%s\n' "$f"
done
```

The remedy is to delete that session's `reviews/<session_id>/`, with the loss
described above, and to start a new session if it is still open.

## Local, private overrides

The bottom of [`CLAUDE.md`](../CLAUDE.md) imports `~/.claude/CLAUDE.local.md` if it
exists (and silently does nothing if it doesn't — verified against Claude Code's
memory loader). Put anything you don't want public — employer conventions,
internal tool/agent names, machine-specific paths — in that file. It lives in
`~/.claude`, never in this repo, so it's impossible to commit by accident.

**One setting can switch all of this off.** Claude Code now also reads
`AGENTS.md` (since 2.1.277, CHANGELOG; the four modes re-checked against the
2.1.340 binary), and a *Project instructions* option — in 2.1.340 a bundled
plugin's configuration, not a `settings.json` key (read from the binary) —
decides which instruction files load: `claude-md-or-agents-md` (the default —
a project with no `CLAUDE.md` gets its `AGENTS.md` instead), `claude-md`,
`claude-md-and-agents-md`, and `managed-only`. The first three leave this
repo's global `CLAUDE.md` alone. **`managed-only` does not**: in the build's
own words (2.1.340), "only auto-memory and your organization's files load at
start" — so under it the tier
table, the gears and the hard rules silently stop loading, while the skills
and agents still install. If the rules seem to have gone quiet on a managed
machine, check that setting first.

## Making your own skill

Copy [`skills/example-skill`](../skills/example-skill/SKILL.md) — it documents the
`SKILL.md` format (kebab-case `name`, a `description` packed with trigger words,
then the procedure body) and how Claude decides when to load a skill.
