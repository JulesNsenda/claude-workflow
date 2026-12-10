# The executing critic

Design notes for [`bug-hunter`](../agents/bug-hunter.md); the agent file owns its contract.

## `bug-hunter`: the executing critic

[`agents/bug-hunter.md`](../agents/bug-hunter.md) owns the brief it is given, the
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
[`CHANGELOG.md`](../CHANGELOG.md) for its date), if it averages fewer than 1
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
  [*Why no hooks?*](./design-notes.md#why-no-hooks).
