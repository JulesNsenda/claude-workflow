# Memory: the built-in mechanism

How this workflow uses Claude Code's built-in memory.

Everything in this section is a harness fact, re-checked against Claude Code
2.1.340 (memory docs; the 2.1.332 binary agreed on the 200-line limit and the
`true` default) — it rots on a platform schedule, like the [harness assumptions](./harness.md).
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
[`plan-gates`](../skills/plan-gates/SKILL.md)'s *orient* step recalls *before*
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
[`plan-gates`](../skills/plan-gates/SKILL.md) — rather than restated here, the
same way [Measuring the workflow](./run-stats.md) points at
`scripts/run-stats.example.md` instead of duplicating its key list.
