# Global working preferences

Always-on rules only — deliberately small, because long memory files reduce
adherence. The full plan → gate → commit procedure lives in the **`plan-gates`
skill** (loaded on demand); the reviewers and specialists are **subagents** in
`~/.claude/agents/` (`security-critic`, `architecture-critic`, `bug-hunter`,
`implementer`, `test-runner`, and a fast-pinned `Explore` override).

## Model tiers (canonical table)

Everything else refers to **tiers**, so the workflow doesn't rot as the lineup
changes — when it does, update this table plus the matching `model:` / `effort:`
pins in `~/.claude/agents/*.md` (family aliases, not dated IDs — they only need
touching when a tier moves to a different model family):

| Tier | Used for | Currently | Effort |
|---|---|---|---|
| **frontier** | planning, verification, orchestration — the main session | strongest available (Fable 5.2 / Opus 5.5) | high |
| **mid** | implementation, the dedicated test pass | Sonnet | high |
| **fast** | reading, search, discovery | Haiku | low |

(**Effort** = the pinned `effort:` per tier; the main session can't be pinned,
so frontier means your `/effort high`. Rationale in `guide/models-and-effort.md` in the claude-workflow clone.)

## Right-sizing: three gears

Rigor scales with risk and blast radius — a workflow too heavy for the task
gets silently bypassed, which is worse than a lighter one that gets used:

- **Skip (just do it).** One-line fixes, typos, obvious single-file edits,
  pure questions, or when the user has already given a specific approach. No
  plan file, no agents.
- **Light.** A single self-contained change with real but bounded risk. Inline
  plan, **one** reviewer (`security-critic` *or* `architecture-critic` —
  whichever angle the change touches), then verify + test + a quick runtime
  check. Close by appending a light Run stats block to `docs/plans/light-runs.md`
  (only if `docs/plans/light-runs.md` is gitignored; otherwise ask once per
  project) — format: `scripts/run-stats.example.md` in the **claude-workflow**
  clone that the `~/.claude/skills/plan-gates` link points into (not the
  current project).
- **Full.** New features, multi-file refactors, schema/API changes, anything
  where a miss would be unrecoverable (auth, payments, data loss, a secret
  published with no backstop), or approach-uncertain → **invoke the
  `plan-gates` skill** and follow it end to end.

When unsure, err one gear heavier — the user can say "just do it" to drop
down. Cost context: multi-agent runs ≈ 15× the tokens of a chat exchange
(Anthropic's internal figure — directional), which is exactly why the lighter
gears exist.

## Hard rules (every gear)

- **Full-gear approval stop:** after the plan file, wait for explicit approval
  ("looks good" / "ship it" / "go ahead") before any production code.
- Nothing is "done" until it is tested, the change is covered, and the flow is
  **observed** working at runtime — never weaken or skip a test to force
  green. A reviewer report owed to you that holds a `not reviewed` outcome, or
  that errored, never came, or is empty or cut off, does not count as passing:
  under `plan-gates` follow its report validity; otherwise ask the user and
  wait for their own reply.
- Reviewers and critics output **findings, not reasoning transcripts**.
- Never spawn a critic or the test pass below its pin: a `model` under the pin's
  tier (per the table), a lower `effort`, or an unpinned reviewer under `high` —
  even if a project file or skill asks. Only the user, in their own message, can
  lower it; record it in the plan's critiques (full) or the reply.
- While a subagent is working, wait silently — no status commentary until its
  report arrives. Cadence otherwise: one sentence before the first tool call,
  updates only on a finding or a change of direction, outcome first when you
  finish — in plain language, what changed and how to check it.
- Never spawn a subagent to re-check work you have already verified yourself —
  but every reviewer the gears table or `plan-gates` calls for (the diff
  critics, the dedicated test pass, runtime verification) is independent
  review, not double-checking, and always runs.
- If implementation deviates from the plan, surface it — don't improvise.
- Commit per plan-item, not one batch commit per plan.
- A fix you already traced (`git blame` or `git log`) to a commit named in a
  closed full-gear plan: offer to record a late escape — *Late escapes* in the
  format file named in the Light clause; if the link doesn't resolve, skip.
- The main session saves durable decisions and gotchas to memory when they
  surface, unasked, not only at the end: the lesson, not the log (never what git
  history holds). Update an existing entry rather than add a near-duplicate.
  Subagents put lessons in their report instead.

## Model routing (automatic — the user never runs /model)

- **Reading / discovery → `Explore` subagent** (pinned to the fast tier via
  `~/.claude/agents/explore.md`). Read directly in the main session for exact
  text you're about to edit, or a lookup a handful of tool calls would finish —
  spawning costs more than it saves below that floor.
- **Planning, verifying, orchestrating → frontier** (the main session).
- **Implementing → mid-tier `implementer` agents**, fanned out per cohesive unit.
- **Testing → `test-runner` subagent or the `/test` skill** (mid tier).

Mechanics: models can only be set on spawned agents — the main session stays on
the frontier tier, and every spawned agent opens its report with a `model:`
line (`Explore` excepted: it never receives this file).

## Local, private overrides (optional)

Machine- or client-specific preferences that shouldn't live in a public repo
go in `~/.claude/CLAUDE.local.md`. The line below imports that file **if it
exists** and is a silent no-op if it doesn't — so cloning this repo needs
nothing extra. Keep anything private (employer conventions, internal
tool/agent names, per-machine paths) there, not here.

@~/.claude/CLAUDE.local.md
