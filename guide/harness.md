# Harness assumptions

What this workflow assumes about Claude Code itself, version-stamped because it rots on a platform schedule.

## Hooks: what the plan gate relies on

The [plan gate](./install.md#plan-gate) depends on these:

- Measured on Claude Code 2.1.356, 2026-12-22/23. A hook that exits 2 blocks the
  call and the model sees its stderr; exit 1 lets the call through. `onFailure`
  sits on the handler, and without it a hook that times out allows the call. With
  no `shell` key a hook runs under `/bin/sh -c`. `CLAUDE_PROJECT_DIR` is the real
  path of the start directory, and stays on the main checkout after a mid-session
  `EnterWorktree`. `NotebookEdit` sends `notebook_path`; there is no `MultiEdit`
  tool. Project settings load from the launch directory and its git top, never
  from the directories in between, and a session started in a linked worktree
  also gets the main checkout's `.claude/settings.local.json`. A hook's
  `systemMessage` reaches the user, not the model.
- Measured on Claude Code 2.1.356, 2026-12-23: in a permission mode that lets
  `Bash` write without asking, a small fix went through `sed` first in 5 of 6
  runs, which the gate never sees.
- Not measured: which project settings a session started inside a submodule
  loads; and anything on Windows, where without Git Bash a hook that exits with
  anything but 0 or 2 is expected to block (the plan review's finding).

## Hooks: what the review verdict relies on

The [review verdict](./install.md#review-verdict)'s capture depends on these,
measured on 2026-12-23 with real `claude -p` runs, on 2.1.356, unless a line
says otherwise:

- A `SubagentStop` hook's input carries `session_id`, `agent_id`, `agent_type`
  (the registered name), `model` (the resolved ID), `effort.level` (what the
  agent ran at: its pin, or the call's `effort`) and `last_assistant_message`
  (the full report). It fires for background agents too. For a foreground
  `Agent` call it fires before `PostToolUse`, and `agent_id` is the call's
  `tool_response.agentId`.
- `SubagentStart` carries `agent_id` and `agent_type` and fires before the agent
  runs. A continued agent fired it again (2.1.357).
- A `SubagentStop` hook that exits 2 blocks the stop and the subagent keeps
  running (13 stops in one run); exit 1 does not.
- `/code-review`'s agent reaches `SubagentStop` as `general-purpose`, at the
  `low` effort it was launched with, with the report `(none)`.
- `SessionStart` fires at startup (`source: startup`) and on `-r <id>`
  (`source: resume`, the same `session_id`). `--fork-session` gets a new id,
  which its `SessionStart` input, the hook environment, a later `SubagentStart`
  and the `Bash` tool all carry.
- A hook's environment holds `CLAUDE_CODE_SESSION_ID`, equal to the input's
  `session_id` and to the variable in the `Bash` tool's environment. That is the
  join between what is captured and what `open` reads.
- The ids seen in a 2.1.357 cloud session: a session id is a UUID, an agent id
  `a` and 16 hex digits. The script takes 1 to 64 letters, digits, `_` and `-`; an id format
  outside that would read as "not opted in" everywhere.
- Hooks load from the launch directory and its git top, and reload when
  `.claude/settings.local.json` changes mid-session (2.1.357; other settings
  files unmeasured).
- Not measured: `/clear` and `/compact` (interactive only), so whether `/clear`
  gives a new session id; whether stopping an agent with `TaskStop` fires
  `SubagentStop`; any of the three events on Windows; and a report handed back
  through a tool call, as some hosted sessions do, which may leave
  `last_assistant_message` without the `end —` line. That last one reads as
  `BLOCKED`, not as a pass.

## Nesting: the agents this repo defines can't spawn

**No agent defined here is granted a spawn tool.** Every `tools:` list in
[`agents/`](../agents/) is an allowlist, and none of them includes `Agent` — so
whatever the platform default is, these agents can't nest through the harness.
(`Bash` remains a general escape hatch; a depth cap is not a sandbox, and the
`permissions.deny` rules ([design notes](./design-notes.md#why-so-few-hooks)) constrain the **Read tool**, not shell reads.)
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

## Harness assumptions — Claude Code ≥ 2.1.292, re-checked against 2.1.340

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
  [`settings.json`](../settings.json) advises on. `plan-gates` Phase 2
  deliberately stays on plain `Agent` fan-out: its implementers, critics and
  gates are a fixed, reviewable sequence, and a workflow script would put the
  orchestration outside the plan file the approval stop was given.
- **`bug-hunter`'s reproductions are not on the allowlist** (observed on
  2.1.341, not doc-verified). Each one is a single `bash -c` call, which no
  `settings.json` entry covers, so a `Bash(tar:*)`-style rule would not help. In
  this repo's own runs, under the session's permission mode, those calls were
  allowed in every Gate 2 pass. A stricter mode may deny them, most likely for a
  reviewer spawned in the background. The agent file grades a denied call
  `not runnable here`, quoting the denial, and forbids retrying it in another
  form (no denial observed yet). The repo deliberately does not widen
  `settings.json` for it.
