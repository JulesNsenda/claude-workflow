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
`[bug-hunter only]` finding per run, or its `[bug-hunter only, rejected]`
findings outnumber its `[bug-hunter only]` ones, demote it to optional. Both
tags are the ones `plan-gates` Gate 2 defines: one per distinct finding, and
a bug-hunter-only finding of medium or higher can't be dropped, so the noise
count is complete. Count them as fixed strings, per occurrence, over the
plans' diff-stage critiques, e.g. `grep -oF '[bug-hunter only]' <plans> | wc -l`
(a plain `grep` reads the brackets as a character class); no run-stats key is
needed. The second test counts from 2.3.0, when the rejected tag was added.

*Why an absolute bar.* It used to compare with `/code-review`'s rejection
rate, which nothing records per reviewer. "More of its own findings rejected
than actioned" measures the one thing the threshold needs: whether
`bug-hunter` costs more triage than it pays back.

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
- *Replacing `/code-review`.* Not decided by the removal threshold, which
  measures `bug-hunter`'s own yield and noise. Comparing the two needs
  per-reviewer data nothing records yet.
- *A per-agent PreToolUse Bash guard.* It would need project-specific allow
  patterns, and frontmatter `hooks:` are not reliably honoured under the plugin
  install path (unverified). It would also be a second shipped hook, and unlike
  the one that ships it would not be a per-project opt-in; see
  [*Why only one hook?*](./design-notes.md#why-only-one-hook).
