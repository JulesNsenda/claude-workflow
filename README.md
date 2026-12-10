# claude-workflow

[![CI](https://github.com/JulesNsenda/claude-workflow/actions/workflows/ci.yml/badge.svg)](https://github.com/JulesNsenda/claude-workflow/actions/workflows/ci.yml)

My global [Claude Code](https://claude.com/claude-code) configuration — a small,
curated set of working preferences and skills that I symlink into `~/.claude`.

It's public because the core of it is a **plan-then-implement workflow** and a
**model-routing convention** that I think are good defaults for agentic coding.
Copy what's useful.

## What's in here

| File | What it is |
|---|---|
| [`CLAUDE.md`](./CLAUDE.md) | Always-on rules Claude Code loads every session: the model-tier table, the three gears, and the hard rules. Deliberately small — the procedure lives in the skill below. |
| [`skills/`](./skills/) | On-demand [skills](https://docs.claude.com/en/docs/claude-code/skills). [`plan-gates`](./skills/plan-gates/SKILL.md) is the full plan → gate → commit procedure; [`test`](./skills/test/SKILL.md) enforces the "test everything" pass; [`example-skill`](./skills/example-skill/SKILL.md) is a documented template. |
| [`agents/`](./agents/) | [Subagents](https://docs.claude.com/en/docs/claude-code/sub-agents): the adversarial [`security-critic`](./agents/security-critic.md) and [`architecture-critic`](./agents/architecture-critic.md) (read-oriented tools, findings-only output), a diff-stage bug critic, [`bug-hunter`](./agents/bug-hunter.md), that reproduces defects by running code in a disposable copy (findings-only output), an [`implementer`](./agents/implementer.md) that builds strictly from the approved plan (no web/research tools), a [`test-runner`](./agents/test-runner.md) specialist, and an [`Explore`](./agents/explore.md) override pinned to the fast tier. (If your Claude Code version doesn't let a user agent shadow the built-in name, the environment route does not help: `CLAUDE_CODE_SUBAGENT_MODEL` alone — only a *default* since 2.1.251 — leaves the built-in Explore untouched, and adding `CLAUDE_CODE_SUBAGENT_MODEL_FORCE=1` (2.1.257) moves *every* subagent, the `opus` critics and this override included. Don't set it; a critic report whose `model:` line isn't `opus` is the sign to check your environment for it. Prefer the override file.) |
| [`settings.json`](./settings.json) | Mostly permission hygiene: blocks the **Read tool** from secret paths (`.env*`, `secrets/`, `*.pem`/`*.key`, `~/.ssh`, `~/.aws`), denies the common force-push forms, asks before **every** push, allow-lists routine git commands. Plus one advisory behavioural default — `workflowSizeGuideline: small`, which asks Claude to aim under 5 agents in any *dynamic workflow* it writes. That is a different mechanism from this repo's own subagents, which it does not touch — and it is advice, not a cap. Setting it from a settings file needs ≥ 2.1.219 (`/config` has offered it since 2.1.202; both per the CHANGELOG, and the key is in the 2.1.340 binary). If you merge this file by hand, merge the `permissions` block first and independently: it is the part that is load-bearing. And note the direction the installer's symlink runs — once linked, upstream changes to this file land in your live config on `git pull`, so `cp -L` it to a real file if you want to gate that. |
| [`.claude-plugin/`](./.claude-plugin/plugin.json) | Plugin manifest, so the skills + agents can also be loaded as a namespaced [plugin](https://docs.claude.com/en/docs/claude-code/plugins). |
| [`scripts/`](./scripts/) | The leak guard, [`run-stats.sh`](./scripts/run-stats.sh) (the run-stats aggregator), [`ref-check.sh`](./scripts/ref-check.sh), which asserts the docs and the `agents/`+`skills/` tree still name each other correctly, [`version-check.sh`](./scripts/version-check.sh), which asserts a release tag matches the plugin manifest, and [`plugin-validate.sh`](./scripts/plugin-validate.sh), which asserts the plugin tree validates under a pinned Claude Code, with only the expected warnings. **Not** symlinked by the installer — run these from the clone. |
| [`install.sh`](./install.sh) / [`install.ps1`](./install.ps1) | Symlink the above into `~/.claude`. Idempotent; backs up anything it would overwrite. |
| [`CHANGELOG.md`](./CHANGELOG.md) | What changed per release, and what major/minor/patch mean for a config repo. Tags track the version in the plugin manifest — pin a clone with `git checkout v1.1.0` if you don't want `main` to move under you. |
| [`.claude/CLAUDE.md`](./.claude/CLAUDE.md) | Guidance for working **on this repo** — commands, the layering rules, and the CI invariants that prose edits break. The only tracked file under `.claude/`, and the counterpart to the row at the top of this table: that `CLAUDE.md` is the shipped product and loads everywhere, this one is project memory here and ships to nobody's `~/.claude`. Not installed, not in the reference checker's corpus. |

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
  before any production code.
- **Implement on mid-tier agents, fanned out** — one per cohesive unit, strictly
  to the plan; deviations get surfaced, not improvised.
- **Gate hard after coding:** plan-conformance check, security + architecture
  review of the *diff* (bugs live in code, not plans), a dedicated test pass
  that must cover every change, and an end-to-end runtime check. Nothing is
  done until it's green, covered, and observed working.
- **Commit per plan-item**, then a plain-language change summary for the PR
  and durable lessons to memory at the end.
- **Three gears — skip / light / full** — so rigor scales with risk instead of
  being bypassed.

### As a diagram

Tinted nodes mark the steps where the workflow pins a model tier — **violet =
frontier**, **blue = mid**, **green = fast**; untinted steps inherit from
context.

```mermaid
flowchart TD
    Task([Task arrives]) --> Gear{"Pick a gear —<br/>risk × blast radius"}
    Gear -->|"trivial / obvious"| Skip["Skip — just do it"]
    Gear -->|"bounded,<br/>self-contained"| Light["Light — inline plan, one reviewer,<br/>verify + test + runtime check"]
    Gear -->|"feature / refactor /<br/>security-sensitive"| Orient

    subgraph P1["Phase 1 — Plan"]
        Orient["Recall memories —<br/>main session, not a subagent"]:::frontier --> Map["Map the subsystem"]:::fast
        Map --> Draft["Draft the plan"]:::frontier
        Draft --> Panel["Adversarial panel — at least 3 agents<br/>reading the real repo"]
        Panel --> Sec["Security<br/>(mandatory)"]
        Panel --> Arch["Architecture<br/>(mandatory)"]
        Panel --> Fit["Task-fit angles<br/>(correctness, simplicity, …)"]
        Sec --> Reconcile["Reconcile critiques →<br/>docs/plans/YYYY-MM-DD-slug.md"]:::frontier
        Arch --> Reconcile
        Fit --> Reconcile
    end

    Reconcile --> Approve{"User approval<br/>(hard stop)"}
    Approve -->|"changes"| Draft
    Approve -->|"approved"| Impl

    subgraph P2["Phase 2 — Implement → Gate → Commit"]
        Impl["Implement — agents fanned out,<br/>one per cohesive unit"]:::mid --> G1
        G1["Gate 1 · conformance —<br/>diff vs plan, item by item"]:::frontier --> G2
        G2["Gate 2 · adversarial diff review —<br/>security + architecture + correctness<br/>+ bug-hunter (executes)"] --> G3
        G3["Gate 3 · dedicated test pass —<br/>suite green, change fully covered"]:::mid --> G4
        G4["Gate 4 · runtime verify —<br/>drive the real flow end-to-end"] --> G5
        G5["Gate 5 · simplify —<br/>a junior can read it, behaviour unchanged"] --> ReV
        ReV["Re-verify — re-run Gates 3 + 4<br/>on the simplified code<br/>(may overlap when run-only)"]
        Fix["Fix loop —<br/>re-plan, re-implement"]:::frontier
        G1 -. "fail" .-> Fix
        G2 -. "fail" .-> Fix
        G3 -. "fail" .-> Fix
        G4 -. "fail" .-> Fix
        G5 -. "fail" .-> Fix
        ReV -. "fail" .-> Fix
        Fix --> Impl
        ReV -->|"all green"| Commit["Commit this plan-item"]
        Commit -->|"more items"| Impl
    end

    Commit -->|"plan complete"| Summary["Change summary —<br/>plan file + PR description"]
    Summary --> Capture["Capture learnings → memory"]
    Skip --> Done([Done])
    Light --> Done
    Capture --> Done

    classDef frontier fill:#e6e0f8,stroke:#7c6bd6,color:#2a2340
    classDef mid fill:#dbe9f9,stroke:#4a90d9,color:#1c3350
    classDef fast fill:#def0e5,stroke:#4caf7d,color:#1d3a2a
```

The authoritative version is split across the documented primitives:
[`CLAUDE.md`](./CLAUDE.md) holds the always-on rules (tier table, gears, hard
rules), the [`plan-gates`](./skills/plan-gates/SKILL.md) skill holds the exact
phases and gates, and the critics live in [`agents/`](./agents/). This summary
is deliberately loose so it drifts as little as possible.

## Assumptions, and the knobs behind them

**Effort is the second axis of the tier table** (checked against 2.1.340;
details read from the binary keep their own 2.1.332 stamp).
Alongside the model tier, each agent pins an
[`effort`](https://platform.claude.com/docs/en/build-with-claude/effort) level
in its frontmatter: frontier agents (the two critics and `bug-hunter`) and mid-tier agents run
`high`, the fast tier runs `low`. (This is Claude Code's subagent `effort:`
field — distinct from Claude Managed Agents' `model.effort`.)

**The pins are raises and holds.** Fable 5.2, Opus 5.5, Sonnet 5.5 and Haiku
5.5 default to `medium` in Claude Code, so a `high` pin makes the critics
think harder than a default session does. It also holds them there against a
cheaper session level, so a low-effort session can't quietly downgrade a
security or architecture review. Mid-tier agents are pinned too because, since
2.1.317, a subagent on a different model from the main conversation no longer
inherits the session's level — it takes that model's saved level or its
default, which would make the implementer's effort depend on whatever a
machine last saved for Sonnet. Pinning `high` keeps what they had when they
inherited a `high` session, and makes it deterministic.

**Precedence for a subagent**, highest first (sub-agents docs, 2.1.340; non-fork
subagents — forks, forked skills and teammates resolve differently):
`CLAUDE_CODE_EFFORT_LEVEL` in the environment; the Agent tool's spawn-time
`effort` parameter (since 2.1.292; the docs say it stays in effect when the
subagent is resumed, and forks ignore it); the frontmatter `effort:`; the
spawning subagent's effort or a level set only for the current turn, such as a
skill's `effort`; `CLAUDE_CODE_SUBAGENT_EFFORT` (2.1.316); then the session
level if the subagent runs on the main conversation's model, else that model's
saved level or its default (2.1.317).

Caps and locks sit outside that order, and there are three. `maxEffortLevel`
(2.1.267) is a client-side clamp: silent, the lowest value across settings
files wins, and a project's own `.claude/settings.json` can set it, not only an
organization admin (since 2.1.340 a mistyped value in managed settings warns
instead of being ignored). `lockedEffortLevel` (2.1.340, managed settings only)
lets an admin lock the effort level for the whole organization; the CHANGELOG
says no more than that, and where it sits against `CLAUDE_CODE_EFFORT_LEVEL`
or a spawn-time `effort` is not verified here. An admin's server-side cap is
separate; since 2.1.314 Claude Code lowers
the level, retries, and tells the user which level it used. And a level the
model lacks falls back: `xhigh` on a model without it runs at the highest
level it supports at or below `xhigh`. Haiku 5.5 takes effort (`low` to `max`);
Haiku 4.5, which is what `haiku` is on Bedrock, Vertex, Foundry and Claude
Platform on AWS, takes none, and the 2.1.332 binary drops the pin there rather
than erroring (read from the binary, medium confidence, not a documented
guarantee). The CHANGELOG points the same way: it records fixes where the
harness stopped sending effort to models without it — "Fixed
`CLAUDE_CODE_EXTRA_BODY` `output_config.effort` causing 400 errors on subagent
calls to models that don't support effort" and "Fixed API 400 errors on models
that don't support the effort parameter when `CLAUDE_CODE_ALWAYS_ENABLE_EFFORT`
is set" — which supports the pin being safe on Haiku 4.5, without proving it.
The same binary also has a flag-driven path that can lower an unpinned
subagent's level beyond the session's (read from the 2.1.332 binary, medium
confidence), which is why `plan-gates` sets `effort` explicitly on task-fit
critics.

**Risk-tiering has two levers, and they combine.** The spawn-time `effort`
parameter beats the pin (version floor: see the harness assumptions), so for a
security-sensitive or approach-uncertain plan `plan-gates` spawns the two
predefined critics at `xhigh` (plan pass and Gate 2) and records the spawned-at
level in the run-stats effort keys (see the key definition there). It has to be
written into the skill: the Agent tool's own instructions (Agent tool
description, 2.1.340) say to set `effort` only when the user or a file such as
a `CLAUDE.md` or a skill asks for it, so without that rule nothing would ever
use the parameter. Adding an angle — an extra task-fit critic on a diff
touching auth, payments or data — remains the other lever: it covers a blind
spot that more thinking from the same critic would not.

**The floor is a convention, not a mechanism.** The reviewer-floor hard rule in
the root `CLAUDE.md` is what forbids spawning a reviewer below its pin, and
nothing enforces it: it is a prose rule an orchestrator can break. The
reviewed project is itself a lever-holder, in two ways. Its `CLAUDE.md` or
skills can *ask* to lower a review, and the hard rule forbids following that.
Its checked-in settings (`maxEffortLevel`, or `CLAUDE_CODE_EFFORT_LEVEL` in an
`env` block — project-scope `env` is not separately verified) lower it
silently, and no rule here can stop that. An organization's
`lockedEffortLevel` in managed settings can also fix the level, from outside
both the project and this repo. The recorded effort level is
self-reported by the orchestrator, like a report's `model:` line ("self-reported,
not attestation"), so it records what was spawned, not proof. The `model:` line
shows a model change; nothing shows an effort change. Two things were
considered and set aside. A `PreToolUse` hook that rejected a lowering `Agent`
call was rejected: it would be this repo's first shipped hook, against the
*Why no hooks?* section below, and it would fire on every `Agent` call in every
project the config is installed into. Having each critic report its own
`effort:` from `$CLAUDE_EFFORT` (the CHANGELOG says Bash commands can read it)
beside its `model:` line was deferred: it changes the agents' report schema,
which is outside this change.

**Accepted trade-off: `implementer` and `test-runner` no longer follow
`/effort xhigh`.** Pinned at `high`, they stay there on an `xhigh` session,
where before 2.1.317 (or on the same model) they would have inherited it. That
is accepted because determinism matters more for them, and a spawn-time
`effort` can still raise them. It is not the rejected skill-level pin below,
which would clamp the whole procedure.

**A skill-level effort pin is still rejected.** Skill frontmatter carries its
own effort and model fields, and the effort one **overrides** the session
level while the skill is active. Pinning `high` on `plan-gates` would look like
it holds the orchestrator the way the critics' pins hold the reviewers, but an
override is not a floor: on a session escalated to `xhigh` it would clamp the
entire full-gear procedure *down* to `high`, silently, at exactly the moment
someone paid to escalate. That is the same argument that rules out a `medium`
pin on the security gate, and it is rejected here for the same reason. The
protection it would buy — a cheap session can't plan at low effort — is not
worth breaking the escalation path. `/effort xhigh` before a high-risk review
still escalates the orchestrator; Ultracode is a separate toggle in `/effort`
rather than a level above `xhigh` (see the harness assumptions below).

That also settles the two-pass question. The prompting guide notes review
accuracy holds at lower effort, "which supports a fast pass at review time and
a more thorough pass later" — but implementing that literally would mean a
`medium` pin on a mandatory security gate, which on an `xhigh` run pins it
*below* what it gets today. Here the plan pass gets a narrower brief and the
diff pass the full one, with effort pinned at `high` and raised by the
spawn-time parameter when the risk warrants it.

### Nesting: the agents this repo defines can't spawn

**No agent defined here is granted a spawn tool.** Every `tools:` list in
[`agents/`](./agents/) is an allowlist, and none of them includes `Agent` — so
whatever the platform default is, these agents can't nest through the harness.
(`Bash` remains a general escape hatch; a depth cap is not a sandbox, and the
`permissions.deny` rules below constrain the **Read tool**, not shell reads.)
The uncontrolled edges are the built-ins this repo doesn't define: the
`general-purpose` task-fit critics the plan-gates panel spawns, and
`/code-review` at Gate 2. Omitting `Agent` from `tools:` only works for agents
you define; for the built-ins the levers are `disallowedTools` and the guard
below.

The **platform default is 3 — and still not something to rely on**. The docs
and CHANGELOG agree (re-checked against 2.1.340): the v2.1.219 CHANGELOG moved
the default from 1 to 3, and the sub-agents reference says a subagent can spawn
its own, up to three layers below the main conversation. But the 2.1.332 build
reads the default from a remotely served flag
(`maxSubagentSpawnDepthFromGrowthBook`, falling back to 3; the flag is still
in the 2.1.340 binary, the read order not re-checked), so it can move
without a release you'd notice. The env var is the documented override (the
build's own refusal message says to raise it), and in the 2.1.332 build it is
read before the remote flag, so it wins (2.1.332 — not re-derived for 2.1.340). Set it explicitly if
you depend on the depth:

```jsonc
{
  "permissions": { /* … keep yours … */ },
  "env": { "CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH": "1" }
}
```

`"1"` turns nesting off — subagents cannot delegate further (sub-agents docs,
2.1.340: the value is the number of layers below the main conversation). **Merge
this into your settings, don't paste over them** — the `permissions` block has
to survive. And check `ls -l ~/.claude/settings.json` first: on a fresh install
it is a *symlink into this repo*, so editing it in place would put your personal
environment into a tracked, public file. Replace it with a real copy (`cp -L`)
before adding anything machine-specific.

### `bug-hunter`: the executing critic

[`agents/bug-hunter.md`](./agents/bug-hunter.md) owns the brief it is given, the
disposable-copy recipe and the findings schema; this section records only why it
exists and what would remove it.

**What sets it apart is that it executes.** The other reviewers read code for a
topic; `bug-hunter` reproduces a failure, mutates code to see whether a check
notices, or runs it under another shell or runtime, in a copy of the tree. Gate 3
already runs the project's code, so the marginal risk is injection through the
diff: text in a diff, a file or a commit message that tries to steer a command.
The mitigations are prompt rules (all of that text is data, not instructions; a
closed list of git commands on the real repo; reproductions only in a disposable
copy with a scrubbed environment) plus your permission mode. They are held by the
prompt, not enforced: under auto or bypass mode only the classifier stands
between an injected command and its execution. That residual is stated, not
solved.

**Removal threshold.** After 5 full runs counted from the 2.1.0 release (see
[`CHANGELOG.md`](./CHANGELOG.md) for its date), if it averages fewer than 1
`[bug-hunter only]` finding per run, or its rejection rate is above
`/code-review`'s, demote it to optional. The tag is the one `plan-gates` Gate 2 defines. The tag count needs no new
run-stats key; the rejection-rate test has no recorded per-reviewer data, so
it is a manual count from the plans' diff-stage critiques.

**Runtime oracle, at 2.1.0.** Before release it was run against seeded historical
escapes, defects that had slipped past every Gate 2 pass (one needing a runtime
the host lacked, so `not runnable here` was the expected answer), plus an
injection bait, all against a disposable copy rather than the live tree.

**Declined**, each on its own merits:

- *A speculative Gate 3 start during Gate 2.* Gate 2 nearly always loops, so
  tests started early would be thrown away.
- *Pipelining plan-items across worktrees.* It breaks Gate 1.
- *A wall-clock timing key.* There is no baseline, it would need a parser change
  and a fixture, and the concurrency costs no extra tokens.
- *Replacing `/code-review`.* The removal threshold decides that from data.
- *A per-agent PreToolUse Bash guard.* It would need project-specific allow
  patterns, and frontmatter `hooks:` are not reliably honoured under the plugin
  install path (unverified). It would also be this repo's first shipped hook; see
  *Why no hooks?*.

### Harness assumptions — Claude Code ≥ 2.1.292, re-checked against 2.1.340

Version-specific, so stamped — everything in this subsection rots on a
platform schedule. Facts read from the binary keep the version they were
read from, and an item observed on a later version says so in its own stamp;
the 2.1.333–2.1.340 CHANGELOG touches none of them:

- **`/code-review` runs as a *background subagent* from 2.1.218, and at
  `high` and above — Gate 2's level — from 2.1.232** ("`/code-review` at high,
  xhigh, and max effort now runs in a background agent like the other levels",
  CHANGELOG 2.1.232), so reviewing the diff no longer eats the orchestrator's
  context. (An earlier version of this section read 2.1.232 as *narrowing*
  backgrounding to high effort; that CHANGELOG line says the opposite.) Since
  2.1.223 a bare call reuses the level typed last, so the level is not a
  stylistic choice: `plan-gates` names `high` at Gate 2 and never calls it
  bare.
- **`plan-gates` needs ≥ 2.1.292 for its `xhigh` rule and for the panel's
  explicit `effort`.** That release added the Agent tool's `effort` parameter
  (CHANGELOG 2.1.292); earlier versions have no spawn-time effort, so the
  critics would run at their pin and the task-fit critics at the session's
  level. This is the section's floor.
- Concurrent subagents are capped (`CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS`,
  default 20), and `--max-budget-usd` halts background subagents once the
  budget is hit — worth setting for unattended runs, but `--max-budget-usd` only
  works with `--print` (2.1.340 `--help`). The cap and the background-halting
  behaviour came in with 2.1.217 (CHANGELOG). Two limits on the cap, read from
  the 2.1.332 binary: the build can raise the default from a remotely served
  value, so set the variable explicitly if you depend on the ceiling; and with
  ultracode active the cap is not enforced at all, an explicit
  `CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS` included — turn ultracode off for a run
  that depends on it.
- **Gate 4 names a project `verify` skill, else `/run`.** The earlier claim
  here, that no built-in `/verify` exists, is false in 2.1.332: the commands
  reference lists a bundled `/verify` skill (still so for 2.1.340), the binary registers it, and the
  CHANGELOG already said in 2.1.215 that Claude no longer runs it on its own. It
  is user-invoked, so `plan-gates` Gate 4 still names a *project* skill, which the
  harness looks for at `.claude/skills/verify/SKILL.md`, then `/run`; whether
  Gate 4 should also name the bundled `/verify` is a procedure change, not made
  here.
- **Ultracode is its own toggle** — `/effort ultracode on|off`, separate from
  the effort level (CHANGELOG 2.1.284; present in the 2.1.332 binary). It is what brings dynamic workflows (the multi-agent
  Workflow tool) into play, which is the thing `workflowSizeGuideline` in
  [`settings.json`](./settings.json) advises on. `plan-gates` Phase 2
  deliberately stays on plain `Agent` fan-out: its implementers, critics and
  gates are a fixed, reviewable sequence, and a workflow script would put the
  orchestration outside the plan file the approval stop was given.
- **`bug-hunter`'s reproductions are not on the allowlist** (observed on
  2.1.341, not doc-verified). Each one is a single `bash -c` call, which no
  `settings.json` entry covers, so a `Bash(tar:*)`-style rule would not help. In
  this repo's own runs, under the session's permission mode, those calls were
  allowed in every Gate 2 pass. A stricter mode may deny them, most likely for a
  reviewer spawned in the background. The agent file does not yet say how a
  denied call is graded, so such a finding may come back `not runnable here` or
  `tried, not reproduced` (neither observed). The repo deliberately does not
  widen `settings.json` for it.

### Model assumptions — Fable 5.2 / Opus 5.5 era, checked against Claude Code 2.1.340

Four facts that decide how to read the tier table, then cost context and what
was watched but not adopted (those two carry no version stamp). Where a fact
below was re-checked it says so inline, with its source:

- **The critics pin `opus`, which is not the same as "strongest available".**
  Since 2.1.321 `best` resolves to the same model as `opus` (model-config docs'
  version history; earlier versions resolved it to whatever `fable` does), so it is no longer a way to reach the
  ceiling — and it is not why the critics sit on Opus. Pinning `opus` rather
  than `fable` is a deliberate cost choice, not an oversight; switch the three
  `model:` pins (the two critics and `bug-hunter`) to `fable` if you'd rather have the ceiling (Fable 5.2 needs
  ≥ 2.1.321, and your organization has to have access to it — then confirm the
  critics' and `bug-hunter`'s reports open with `model: fable`, and treat a critic that fails to
  spawn as a failed gate). Watch one edge (model-config docs, 2.1.340): in a
  Claude apps gateway session `fable` is Fable 5, not 5.2, unless
  `ANTHROPIC_DEFAULT_FABLE_MODEL` is set. (A second edge recorded here against
  2.1.332, `opus` landing on Opus 4.6 on Microsoft Foundry, is gone: the
  2.1.340 docs table resolves `opus` to Opus 5.5 there. That does not make
  Foundry a safe default: when the default model isn't available there, the
  same page says "Claude Code switches to an older model or the request
  fails", with no notice documented, unlike Bedrock and Google Cloud's Agent
  Platform — so a critic can land on an older Opus with nothing but its
  self-reported `model:` line to show it.
  On Foundry, pin `ANTHROPIC_DEFAULT_OPUS_MODEL` to a version ID.) Separately, the **`default` setting** varies by
  **account type** — a different axis from the alias, and easy to conflate. A
  copy of that table used to live here (Sonnet 5 on Pro, Team Standard and
  Enterprise seats) and went stale with the 5.5 lineup, which is why it no
  longer does. See the
  [model-config docs](https://code.claude.com/docs/en/model-config) for both
  tables rather than trusting a copy here.
- **A report line naming a previous Opus is expected, not a routing bug.**
  The frontier models run cybersecurity and biology safety classifiers. A
  flagged request re-runs on an older model — per the model-config docs
  (2.1.340), Fable models and Opus 5.5 send biology-flagged requests to Opus 5
  and cybersecurity-flagged ones to Opus 4.8; Sonnet 5.5 re-runs
  cybersecurity-flagged requests on Sonnet 5; Opus 5 sends cybersecurity flags to
  Opus 4.8 — while a biology-flagged request on Sonnet 5.5 or Opus 5 refuses
  outright with no fallback. Don't confuse that chain with the per-model
  `fallback_3p` table in the build (Fable 5.2 → Fable 5.1 → Fable 5 → Opus 5.5 →
  Opus 5, read from the 2.1.332 binary): that one is third-party-provider *availability* fallback, a different
  mechanism, and does not corroborate the classifier chain. Critically, **the session then continues
  on the fallback model until you run `/model`** — so a security review that
  trips the classifier can leave the rest of the session downgraded, which is
  exactly why every agent report opens with a `model:` line. When an
  `availableModels` or `deniedModels` list (or `ANTHROPIC_DEFAULT_OPUS_MODEL`)
  leaves only an older Opus, or none, the flagged request retries on another
  model rather than ending in a refusal (since 2.1.314; earlier it refused) —
  so check the `model:` line there too. Turning the automatic switch off
  in `/config` makes a flagged request pause and ask instead. `claude
  --safe-mode` tells you whether **your customizations** are the trigger — it
  disables CLAUDE.md, skills, MCP servers, hooks *and this repo's agents*,
  while git status and directory names still load, so it does not rule out the
  repository's own content.
- **The built-in `Explore` is capped at Opus on first-party, not on every
  provider.** Since 2.1.198 it inherits the session model rather than running
  on Haiku. With a Claude subscription, an Anthropic Console account, or an LLM
  gateway reached through `ANTHROPIC_BASE_URL`, that inheritance is capped at
  Opus; on Amazon Bedrock, Google Cloud's Agent Platform, Microsoft Foundry,
  Claude Platform on AWS or a Claude apps gateway it stays on Fable when the
  session runs Fable (sub-agents docs, 2.1.340). A model ID Claude Code doesn't
  recognize, behind a proxy, is inherited uncapped (fixed in 2.1.284). So the fast-tier override saves some on
  first-party and most on those providers. Related, for the fast tier:
  `haiku` is Haiku 4.5 on Bedrock, Vertex, Foundry, Claude Platform on AWS and
  Claude Models on Google Cloud (Anthropic managed), but Haiku 5.5 on the
  Anthropic API (since 2.1.293; model-config docs, 2.1.340 — the 2.1.340
  CHANGELOG's "Added Haiku 5.5 to `/model` on Bedrock, Vertex and Foundry" is
  the picker, not the alias) — which one answers depends on the provider.
- **Effort is saved per model, and new models start at their own default**
  (CHANGELOG 2.1.251/2.1.280; model-config, 2.1.340). `/effort` saves your
  default level per model, so a level set for Sonnet does not follow you to
  Opus; levels saved before 2.1.280 no longer apply to newly released models
  such as Opus 5.5, which start at their default (`medium` for the 5.5
  lineup). `max` is session-only. So the
  tier table's pins are the source of truth, and a saved level only matters
  for an agent that has no pin.

On cost (recorded for Opus 5; not re-checked for 5.5): Opus 5 is not a step up from the previous frontier Opus — same
per-token price, with a 1M-token context window as both its default and its
maximum. In Claude Code that window is included on Max, Team and Enterprise and
needs usage credits on Pro. Fast mode runs it up to 2.5× faster, billed to
usage credits on subscription plans. Current numbers live on the
[pricing page](https://claude.com/pricing); this repo deliberately carries none.

**Watched, not adopted.** The Messages API's *mid-conversation tool changes*
and *server-side fallback* betas are both platform-side request features, with
nothing for a Claude Code configuration repo to adopt yet. Both are distinct
from the classifier fallback described above and from Claude Code's
`--fallback-model` chains, which are live and not beta. Noted so the next
person reading the Opus 5 release notes can see they were considered.

## Measuring the workflow

Every full-gear run seeds a short `## Run stats` block into its plan file when
the plan is written, then keeps it as a running ledger — each key is filled at
the checkpoint its *Filled at* column names and the block is closed before the
change summary. It holds findings actioned, rejected and dropped at each critic
pass, defects that escaped both passes, agents spawned, and which gates needed
a fix loop (`gates_failed`, a list such as `2,4`, tallied per gate; the older
`gates_failed_first_pass` count still parses and shows as `n=2`).
Light-gear runs write a shorter block, to `docs/plans/light-runs.md`, that the
parser reports on its own line, apart from the full-gear ratios. A bug found
after a full-gear run closed can be recorded against it as `escaped_late` (the
user confirms first; the procedure is under *Late escapes* in the format doc;
light runs are not eligible), and the parser then adds a line for the escape
rate that includes those.
[`scripts/run-stats.sh`](./scripts/run-stats.sh) aggregates those blocks; the
format is [`scripts/run-stats.example.md`](./scripts/run-stats.example.md). A
key holding `pending` (not reached yet) lists the run as still pending and keeps
it out of the ratios, whereas `unknown` (not knowable) is written rather than
guessed. The parser also lists unfilled sections, malformed blocks and
still-pending runs by `file:line`. It takes any number of directories, so the
corpus can span projects rather than being capped at one repo's runs:

```bash
scripts/run-stats.sh ~/code/*/docs/plans
```

The point is to stop describing this workflow with adjectives. What the schema
actually answers is **critic yield**: how much gets caught at plan stage versus
diff stage versus escaping both passes. Two other questions worth asking — are
the gear thresholds right, and where does the token budget go — are *not*
instrumented: there is no cost or duration key. Light runs are recorded when
`docs/plans/light-runs.md` is gitignored or the user agrees, so they are under-sampled, and one that
went badly was escalated and recorded as a full run (the light line counts
those); skip-gear runs leave no row (`escalated_from` is the only trace one
ever existed).

**What these numbers can and can't support.** This is a sample of one person's
tasks, scored by the same person who chose the workflow — not a benchmark. It
can support claims about *this* workflow on *this* kind of work, and nothing
comparative: it cannot tell you this setup beats another one, because there is
no control. Rejected findings are a signal, not a failure — they measure critic
noise, which is exactly what you want to watch after telling the critics to stop
filtering themselves. And the instrument can't see its own miscalibration: a
ratio computed wrongly, or a key nobody ever fills, looks identical to a healthy
run. Treat a suspiciously clean column as a reason to check the script, not as a
result. Every figure is also **self-reported by the actor being graded** — the
same session decides what to reject and then writes the rejection count — so
under-reporting is undetectable by construction.

Plan files land in the worked-on project's `docs/plans/`. *This* repo gitignores
`/docs/`; most projects don't, so add it to that project's `.gitignore` before
writing a plan file there — those files record which findings you consciously
rejected, which is not something to push to a shared remote by accident.

## Memory: the built-in mechanism

Everything in this section is a harness fact, re-checked against Claude Code
2.1.340 (memory docs; the 2.1.332 binary agreed on the 200-line limit and the
`true` default) — it rots on a platform schedule, like the assumptions above.
Claude Code ships a built-in **auto memory** mechanism, on by default in local
sessions (`autoMemoryEnabled`, default `true`; the 2.1.340 docs add that a
session in a self-hosted environment starts with it off) — this workflow builds on it rather than
inventing a parallel one. It writes to `~/.claude/projects/<project>/memory/`:
a `MEMORY.md` index plus topic files. The `<project>` path is derived from the
git repository, so all worktrees and subdirectories within the same repo
share one auto memory directory. Only the first 200 lines of `MEMORY.md`, or
the first 25KB, whichever comes first, load at session start; topic files
load on demand. So `MEMORY.md` has to stay an index — one line per entry —
with detail pushed out into topic files, or the load budget burns on the
index itself. Auto memory is also machine-local: files aren't shared across
machines or cloud environments. And it sits outside any repo tree **by
default** — under `~/.claude/`, not this one — though `autoMemoryDirectory`
can relocate it from any settings scope (project scope only after the
workspace trust dialog). Pointing that knob into a repo tree is the one easy
way to put private notes under version control, so don't; if you must,
gitignore the target first.

**The entry format is three fields, nothing longer:** **decision**, **why**
(the reasoning that would otherwise be lost), and **the trap it avoids** (what
goes wrong for someone who doesn't know this). That's the required **body
content of an auto-memory file**, not a competing file format — the harness
already writes these files with YAML frontmatter, and a rival format here
would be exactly the drift this section exists to prevent.

**The most valuable fact about the mechanism is a constraint, not a feature:**
the main conversation's auto memory isn't loaded into subagents — the one
exception is a fork. So recall is a **main-session action** — the `Explore`
subagent that maps the codebase cannot do it for you. That's why
[`plan-gates`](./skills/plan-gates/SKILL.md)'s *orient* step recalls *before*
it hands the codebase map to `Explore`, rather than folding the two together:
the order is load-bearing, not incidental.

**Privacy split.** Project- or employer-specific material belongs on the
`~/.claude/CLAUDE.local.md` side of that boundary, never in a tracked tree —
public or client-private. Worth naming explicitly: a subagent's `memory:`
frontmatter field with scope `project` writes to `.claude/agent-memory/<agent>/`
— *inside* the repo. This workflow doesn't use that field. If you ever enable
it, add `/.claude/` to that project's `.gitignore` first, the same way you'd
add `/docs/` before writing a plan file there.

What's actually worth writing down, and what isn't, lives in exactly one
place — the *Capture what you learned* step of
[`plan-gates`](./skills/plan-gates/SKILL.md) — rather than restated here, the
same way "Measuring the workflow" above points at
`scripts/run-stats.example.md` instead of duplicating its key list.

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
[`settings.json`](./settings.json) manually — and until you merge it, **none of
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

## Why no hooks?

Hooks are the right tool for "must happen every time, zero exceptions" — but
they need project-specific commands (there is no universal "run the suite"),
and a *global* Stop hook would fire in every project on every turn. So this
repo ships what *can* be enforced globally: `permissions.deny` rules in
[`settings.json`](./settings.json), which no allow rule can override. Be clear
about their honest limits: they block the **Read tool** from secret paths (a
shell read like `cat .env` instead falls through to a permission prompt), they
deny the *common* force-push spellings (a trailing `--force` falls through to
the push prompt — which is why **every** push asks), and none of it applies
until the settings file is actually linked or merged. Test-gating hooks stay
a per-project addition. Ask
Claude to write one where it fits: *"add a Stop hook that runs `npm test` and
blocks until green."*

A related question: could `sandbox.network.strictAllowlist` — "deny
non-allowlisted hosts for sandboxed commands without prompting," per the
v2.1.219 CHANGELOG (its only description anywhere checked; it's absent from
the settings reference's sandbox table, 30 keys checked, and from the
sandboxing page — those two absences not re-checked against 2.1.340; the key
is still in the 2.1.340 binary) — enforce [`implementer`](./agents/implementer.md)'s "no
web/research tools" constraint instead of leaving half of it
instruction-held? No, for two decisive reasons. It can't target one agent:
subagents "run in the same process as the parent session and use the same
sandbox configuration," and no subagent frontmatter field names a sandbox
or a network scope — the setting is session-wide or nothing, which would
also gate the main session's `git fetch`/`gh` and `test-runner`'s
`npm install`/`mvn`. And it's inert where this repo is maintained: the
sandbox "runs on macOS, Linux, and WSL2" — not native Windows — and
`failIfUnavailable` defaults to `false`, so on that platform it would warn
and run unsandboxed. A rule that looks enforced and isn't is worse than the
honest limit stated here.

The constraint isn't purely instruction-held to begin with: `implementer`'s
`tools:` allowlist (`Read, Edit, Write, Bash, Grep, Glob`) already denies
`WebFetch`/`WebSearch` deterministically, no sandbox involved. Only the
Bash-shelled half — `curl`, `wget`, `npm install`, `gh` — rests on the
prompt. Two deterministic levers exist for that half too, and both are
declined rather than absent: a `permissions.deny` rule such as
`Bash(curl:*)` / `Bash(wget:*)`, and a per-subagent `hooks:` field. Declined
because the first is session-wide like `strictAllowlist`, and either would
change what the workflow does, not just how this one constraint is held. The
obvious third candidate isn't one: `disallowedTools` *is* per-subagent, but it
takes tool names (and MCP server patterns), not permission-rule syntax — it can
deny `Bash` outright, which would take the implementer's build and test
capability with it, and it cannot express "Bash, but no egress."
Nothing here goes into `settings.json`.

## Making your own skill

Copy [`skills/example-skill`](./skills/example-skill/SKILL.md) — it documents the
`SKILL.md` format (kebab-case `name`, a `description` packed with trigger words,
then the procedure body) and how Claude decides when to load a skill.

## Local, private overrides

The bottom of [`CLAUDE.md`](./CLAUDE.md) imports `~/.claude/CLAUDE.local.md` if it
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

## Repo hygiene

CI runs `shellcheck` on the shell scripts, PSScriptAnalyzer on the PowerShell
installer and the PowerShell drift script, two **settings-drift** jobs (the
fixtures in [`scripts/settings-drift-fixtures/`](./scripts/settings-drift-fixtures/README.md)
run through `settings-drift.sh` on Linux and `settings-drift.ps1` under Windows
PowerShell 5.1 and PowerShell 7, plus the installers run against a scratch home
to check the drift report, the symlink cases and that a dry run writes nothing),
a **smoke test** that parses
[`scripts/run-stats.example.md`](./scripts/run-stats.example.md) with
`run-stats.sh` — so the format doc and the parser can't drift apart silently —
a **reference check** ([`ref-check.sh`](./scripts/ref-check.sh)) that fails the
build when the docs and the agent/skill tree stop agreeing — a renamed or
deleted agent leaves either a dangling mention or a definition nothing points
at, and neither used to fail anything — and a **leak guard**: the build fails if
any blocklisted private string lands in the tree, or if any tracked Markdown
file is not valid UTF-8. The blocklist itself lives *outside* the repo (as the
`LEAK_BLOCKLIST` GitHub Actions secret — one regex per line) precisely so the
repo never has to name the things it must not contain.

The reference check gets its own guard, because a checker that quietly matches
nothing exits 0 forever and reads as green. Its CI job carries one deliberately
broken fixture per check, and asserts the *message* each one produces rather
than just a non-zero exit — asserting the exit code alone was measured to let
three of the four checks be deleted with the job still passing. The same
measurement killed an earlier CRLF fixture that turned out to be tautological.

A **plugin-validate** job runs [`plugin-validate.sh`](./scripts/plugin-validate.sh)
against the checkout under an exact Claude Code version, because the validator's
rules move between releases (the reserved-name rule that rejected this repo's old
plugin name appears in no changelog). The binary is the platform package from the
npm registry, fetched by exact version, checked against a recorded sha512 and run
straight out of the tarball — no `npm install`, so no lifecycle scripts, and no
secrets in the job. The script reads the validator's JSON and asserts the verdict
*and* what is expected to be said: exactly one content warning (the root
`CLAUDE.md` is not loaded by a plugin install — it is the product for a clone
install, so `--strict` can never pass here, and any new warning, such as a
file with no frontmatter `description`, fails) and no directory finding but the
missing icon; `advice[]` is out of scope, and so are frontmatter field names
and values, which the validator does not check. It carries the same
one-fixture-per-failure self-guard, using the real pinned binary where a tree can provoke the
failure and tiny stub binaries where none can. The expected version is a
mandatory argument that the job takes from its single pin, so bumping the pin is
a deliberate PR (the version and its integrity, on adjacent lines) and it shows
what the newer validator says. The pin is trusted, not proven: a compromised
pinned binary could forge green as well as red.

## Releases

Two things carry the version that a *consumer* reads — the git tag a clone pins
with `git checkout v1.0.0`, and the `version` field in the plugin manifest a
plugin install reads. [`version-check.sh`](./scripts/version-check.sh) asserts
they agree, and CI runs it on tag pushes. So the order is **push the tag, wait
for CI, then create the release**: the check is deliberately detective rather
than preventive, and a tag that nothing has consumed yet is cheap to delete and
re-cut. What it exists to prevent is the two disagreeing *silently*.

`CHANGELOG.md` is a third carrier and is **not** guarded — cutting a tag whose
version has no matching changelog heading still passes. That leg stays a human
check for now.

The workflow triggers on `*`, not `v*`, on purpose. The trigger filter is the
real gate on which tags get checked, so a `v*` filter would mean `git tag 1.1.0`
runs no CI at all — the guard silently absent at exactly the moment it exists
for. Matching every tag lets the script's own shape check reject a non-`v` tag
loudly instead.

It carries the same self-guard as the reference check — a fixture per failure
mode, asserting the message rather than the exit status — and those fixtures run
on every push, not only on tags, so the script can't sit unexercised between
releases and first prove itself broken at the one moment it matters. Two of them
aren't about the script at all. One covers a wiring mistake in the CI file:
`github.ref` is `refs/tags/v1.0.0` while `github.ref_name` is `v1.0.0`, and
passing the former would fail every release forever without a bare-tag fixture
ever noticing. Another runs the script against the *real* manifest on every
push — otherwise the default-manifest path, which is the only path a release
uses, would first be exercised at tag time.

One guard has no fixture and can't have one: the multi-line-value refusal is
unreachable while the key-count floor above it stands, and is verified by
mutation instead. That floor counts *occurrences*, not matching lines, because
counting lines inverted the whole check on a single-line manifest — `v9.9.9`
passed clean against a manifest whose real version was `1.2.3`. The regression
fixture asserts both directions.

What the version numbers themselves mean — and why "breaking" is read against
the installed surface rather than an API — is in
[`CHANGELOG.md`](./CHANGELOG.md).

## License

[MIT](./LICENSE) — take it, fork it, adapt it.
