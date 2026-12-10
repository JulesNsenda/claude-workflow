# Install, uninstall, the plugin route and your own skills

The [README](../README.md#quick-start) has the two-line version.

## What's in here, in full

| File | What it is |
|---|---|
| [`CLAUDE.md`](../CLAUDE.md) | Always-on rules Claude Code loads every session: the model-tier table, the three gears, and the hard rules. Deliberately small — the procedure lives in the skill below. |
| [`skills/`](../skills/) | On-demand [skills](https://docs.claude.com/en/docs/claude-code/skills). [`plan-gates`](../skills/plan-gates/SKILL.md) is the full plan → gate → commit procedure; [`test`](../skills/test/SKILL.md) enforces the "test everything" pass; [`example-skill`](../skills/example-skill/SKILL.md) is a documented template. |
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
