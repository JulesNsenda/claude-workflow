# Models and effort

Why each tier runs where it does, what the effort pins mean, and which model assumptions they rest on.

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
parameter beats the pin (version floor: see the harness assumptions), so on a
plan that is full gear because a miss would be unrecoverable, or whose approach
is uncertain, `plan-gates` spawns the two predefined critics at `xhigh` (plan
pass and each plan-item's first Gate 2 pass; fix-loop re-checks run at the
pin) and records the spawned-at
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
call was rejected: to work unasked it would have to be wired in the shipped
`settings.json`, where it would fire on every `Agent` call in every project the
config is installed into. The one hook this repo ships is a per-project opt-in
([*Why only one hook?*](./design-notes.md#why-only-one-hook)). Having each critic report its own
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
rather than a level above `xhigh` (see the [harness assumptions](./harness.md)).

That also settles the two-pass question. The prompting guide notes review
accuracy holds at lower effort, "which supports a fast pass at review time and
a more thorough pass later" — but implementing that literally would mean a
`medium` pin on a mandatory security gate, which on an `xhigh` run pins it
*below* what it gets today. Here the plan pass gets a narrower brief and the
diff pass the full one, with effort pinned at `high` and raised by the
spawn-time parameter when the risk warrants it.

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
