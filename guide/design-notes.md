# Design notes

Choices that look like omissions.

<!-- Keeps links to this section's old headings, #why-no-hooks and
     #why-only-one-hook, working. -->
<a id="why-no-hooks"></a>
<a id="why-only-one-hook"></a>

## Why so few hooks?

Hooks are the right tool for "must happen every time, zero exceptions" — but
most need project-specific commands (there is no universal "run the suite"),
and anything wired in the shipped [`settings.json`](../settings.json) fires in
every project on the machine: a *global* Stop hook would run on every turn. So
that file wires no hook. It ships what *can* be enforced globally:
`permissions.deny` rules, which no allow rule can override. Be clear about their
honest limits: they block the **Read tool** from secret paths (a
shell read like `cat .env` instead falls through to a permission prompt), they
deny the *common* force-push spellings (a trailing `--force` falls through to
the push prompt — which is why **every** push asks), and none of it applies
until the settings file is actually linked or merged. Test-gating hooks stay
a per-project addition. Ask
Claude to write one where it fits: *"add a Stop hook that runs `npm test` and
blocks until green."*

This repo does ship four hook entries, and a project has to opt into them: one
for the [plan gate](./install.md#plan-gate) and three for the
[review verdict](./install.md#review-verdict).

The plan gate earns a script because the approval stop needs
no project-specific command (it reads one line of a plan file), and because as
an instruction it holds only while the model keeps to it: the failure is a model
that drifts past the stop and starts editing. A `PreToolUse` deny is applied by
the harness to each file-tool call, whether or not the model remembers the rule. Wiring it in the shipped user settings, with a per-project switch inside the
script, was rejected: on Windows without Git Bash, PowerShell cannot run the
hook's command line and Claude Code is expected to block the call
([not run here](./harness.md#hooks-what-the-plan-gate-relies-on)), which would
stop every edit in every project.

It is a forcing function, not a proof: the model writes the marker the gate
reads, and writes that bypass the file tools never reach the hook. It is there to
catch drift, not an adversary, and the [gate audit](./gate-audit.md) grades the
approval stop **Partial** for that reason. Everything that gets past it is listed
in one place, [*What it does not gate*](./install.md#what-it-does-not-gate).

The verdict's three entries (`SessionStart`, `SubagentStart`, `SubagentStop`)
run one command, which only records: it always exits 0 and prints nothing. They
earn their place because the report a reviewer returned, and the effort it ran
at, are things the harness can attest and the session can only retell, and
recording them needs no project-specific command either. The verdict itself is
not a hook: the session runs the script, so running it is still an instruction.
They are not wired in the shipped user settings for the plan gate's reason (on
Windows without Git Bash, a `SubagentStop` hook that cannot run may keep every
subagent running; not measured), and because only the full procedure opens and
closes passes, so capture is of no use in a project that never runs it. This too
catches drift, not intent: the header of
[`review-verdict.sh`](../skills/plan-gates/review-verdict.sh) lists what it does
not defend.

A related question: could `sandbox.network.strictAllowlist` — "deny
non-allowlisted hosts for sandboxed commands without prompting," per the
v2.1.219 CHANGELOG (its only description anywhere checked; it's absent from
the settings reference's sandbox table, 30 keys checked, and from the
sandboxing page — those two absences not re-checked against 2.1.340; the key
is still in the 2.1.340 binary) — enforce [`implementer`](../agents/implementer.md)'s "no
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
