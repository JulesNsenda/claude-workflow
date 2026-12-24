# claude-workflow

[![CI](https://github.com/JulesNsenda/claude-workflow/actions/workflows/ci.yml/badge.svg)](https://github.com/JulesNsenda/claude-workflow/actions/workflows/ci.yml)

My global [Claude Code](https://claude.com/claude-code) configuration — a small,
curated set of working preferences and skills that I symlink into `~/.claude`.

It's public because the core of it is a **plan-then-implement workflow** and a
**model-routing convention** that I think are good defaults for agentic coding.
Copy what's useful.

## Quick start

Needs Claude Code ≥ 2.1.292. On Windows, file symlinks need Developer Mode.

```bash
git clone https://github.com/JulesNsenda/claude-workflow.git && cd claude-workflow
./install.sh --dry-run      # macOS / Linux: preview what it would change
```

```powershell
.\install.ps1 -DryRun       # Windows (PowerShell): preview what it would change
```

Read the preview, then run the same command without the flag
(`./install.sh` or `.\install.ps1`) and restart Claude Code.

- **An existing real `~/.claude/settings.json` is left alone**, so none of this
  repo's permission rules apply until you merge them by hand; the installer
  prints a drift report listing what is missing.
- **Once linked, `git pull` changes your live config**, permission rules
  included.

What the installer touches, how to uninstall, and how to load it as a plugin
instead: [guide/install.md](./guide/install.md).

## What's in here

| Path | What it is |
|---|---|
| [`CLAUDE.md`](./CLAUDE.md) | Always-on rules loaded in every session: the model-tier table, the three gears, the hard rules. Deliberately small. |
| [`skills/`](./skills/) | [`plan-gates`](./skills/plan-gates/SKILL.md), the full plan → gate → commit procedure; [`test`](./skills/test/SKILL.md), the testing pass; [`example-skill`](./skills/example-skill/SKILL.md), a template. |
| [`agents/`](./agents/) | Subagents: the adversarial reviewers [`security-critic`](./agents/security-critic.md) and [`architecture-critic`](./agents/architecture-critic.md), [`bug-hunter`](./agents/bug-hunter.md) (reproduces defects by running code in a disposable copy), [`implementer`](./agents/implementer.md), [`test-runner`](./agents/test-runner.md), and an [`Explore`](./agents/explore.md) override pinned to the fast tier. |
| [`settings.json`](./settings.json) | Permission hygiene: secret paths blocked from the Read tool, the common force-push forms denied, every push asks first. |
| [`.claude-plugin/`](./.claude-plugin/plugin.json) | Plugin manifest, for loading the skills and agents as a namespaced plugin: skills and agents only (no `CLAUDE.md` or `settings.json`), and not combined with the symlink install. |
| [`scripts/`](./scripts/) | The CI checks and [`run-stats.sh`](./scripts/run-stats.sh); their fixture suites are in [`scripts/tests/`](./scripts/tests/). Not installed; run them from the clone. |
| [`install.sh`](./install.sh) / [`install.ps1`](./install.ps1) | Symlink the above into `~/.claude`. Idempotent; backs up anything it would overwrite. |
| [`guide/`](./guide/) | The long-form docs listed below. |
| [`CHANGELOG.md`](./CHANGELOG.md) | What changed per release. |

Every row in full, caveats included: [guide/install.md](./guide/install.md#whats-in-here-in-full).

## The workflow, in one screen

**Orient → Plan → Implement → Review the diff → Test → Verify at runtime →
Commit per item**, with the model tier matched to each phase and the rigor
matched to the risk.

- **Orient first.** Recall project memory in the main session — subagents don't
  inherit it — then map the affected subsystem with cheap fast-tier agents,
  before planning: a wrong mental model poisons everything downstream.
- **Adversarial planning.** Draft on the strongest model, then ≥3 parallel
  critics who read the *actual repo*, not just the plan text. **Security and
  architecture are mandatory angles on every plan**; further angles fit the
  task. Reconcile the critiques into a plan file, then **stop for approval**
  before any production code. A project can
  [opt into a hook](./guide/install.md#plan-gate) that denies the file tools'
  edits until a plan is marked approved.
- **Implement on mid-tier agents, fanned out** — one per cohesive unit, strictly
  to the plan; deviations get surfaced, not improvised.
- **Gate hard after coding:** plan-conformance check, security + architecture
  review of the *diff* (bugs live in code, not plans), a dedicated test pass
  that must cover every change, and an end-to-end runtime check, plus an
  executing `bug-hunter` at the diff review and a final simplify gate. Nothing is
  done until it's green, covered, and observed working. A project can
  [opt into a computed review verdict](./guide/install.md#review-verdict): the
  harness captures the named reviewers' reports and a script, not the session's
  reading of them, answers `PASS` or `BLOCKED`.
- **Commit per plan-item**, then a plain-language change summary for the PR
  and durable lessons to memory as they surface, with a final sweep.
- **Three gears — skip / light / full** — so rigor scales with risk instead of
  being bypassed.


Drawn as a flowchart, with the model tier of each step: [guide/workflow.md](./guide/workflow.md).

## Read more

- [Models and effort](./guide/models-and-effort.md): why each tier runs where it does, and what the effort pins mean.
- [Harness assumptions](./guide/harness.md): what the workflow assumes about Claude Code, version-stamped.
- [The executing critic](./guide/executing-critic.md): design notes for `bug-hunter`.
- [Measuring the workflow](./guide/run-stats.md): the run-stats ledger each full run keeps.
- [Memory](./guide/memory.md): how the built-in memory is used.
- [Install, uninstall and the plugin route](./guide/install.md), plus local, private overrides.
- [Design notes](./guide/design-notes.md): why so few hooks.
- [Gate audit](./guide/gate-audit.md): which gates fail when they did no work, and which still pass.
- Making your own skill: copy [`skills/example-skill`](./skills/example-skill/SKILL.md); see [guide/install.md](./guide/install.md#making-your-own-skill).
- [Maintaining this repo](./guide/maintaining.md): CI, repo hygiene, releases.

## Releases

Tags track the `version` in the plugin manifest; pin a clone to one of the
[releases](https://github.com/JulesNsenda/claude-workflow/releases) with
`git checkout <tag>` if you don't want `main` to move under you. How releases
are cut and guarded: [guide/maintaining.md](./guide/maintaining.md#releases).

## License

[MIT](./LICENSE) — take it, fork it, adapt it.
