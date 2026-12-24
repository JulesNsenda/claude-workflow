# The workflow, as a diagram

The six-bullet summary is in the [README](../README.md#the-workflow-in-one-screen); this is the same flow drawn out.

Tinted nodes mark the steps where the workflow pins a model tier — **violet =
frontier**, **blue = mid**, **green = fast**; untinted steps inherit from
context.

```mermaid
flowchart TD
    Task([Task arrives]) --> Gear{"Pick a gear —<br/>risk × blast radius"}
    Gear -->|"trivial / obvious"| Skip["Skip — just do it"]
    Gear -->|"bounded,<br/>self-contained"| Light["Light — inline plan, one reviewer,<br/>verify + test + runtime check"]
    Gear -->|"feature / refactor /<br/>unrecoverable miss"| Orient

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
        Fix["Fix loop — max 2 per item<br/>re-plan, re-implement"]:::frontier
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
[`CLAUDE.md`](../CLAUDE.md) holds the always-on rules (tier table, gears, hard
rules), the [`plan-gates`](../skills/plan-gates/SKILL.md) skill holds the exact
phases and gates, and the critics live in [`agents/`](../agents/). This summary
is deliberately loose so it drifts as little as possible.

## The computed review verdict (opt-in)

By default the session reads each reviewer's report and decides whether the
review is in. A project that
[opts in](./install.md#review-verdict) has that decision computed for the three
named reviewers, `security-critic`, `architecture-critic` and `bug-hunter`: the
harness captures each one's report, and the model and effort it ran at, and
[`review-verdict.sh`](../skills/plan-gates/review-verdict.sh) judges them. The
session asks for the verdict; it does not write what is judged.

- **A round of review is a pass**, opened before the reviewers are spawned and
  closed after all of them have returned: `plan` for the panel, `diff` at Gate
  2, `recheck` for whoever is run again.
- **`PASS` or `BLOCKED`, nothing else.** Every required reviewer needs a report
  in the pass with complete outcome lines at the effort floor; the script's
  header has the rules. The model is printed, not judged.
- **`PASS` is not "no findings".** It says the reports are there and complete.
  The session still triages what they say.
- **Carry-over and waivers.** A `not reviewed` or a lost report follows the plan
  into later passes, and only your own message waives it (the script's header
  has the rules).
- **The ledger.** The run-stats key `verdicts` is copied from the script, not
  tallied by the session; its row in the
  [format doc](../scripts/run-stats.example.md) says what the values mean.

The `plan-gates` skill says when a run counts as opted in (the plugin route
included) and when it stops to ask you.

The [`plan-gates`](../skills/plan-gates/SKILL.md) skill says what to do on each
outcome. The verdict covers those three reports only: not task-fit critics, the
built-in reviews, triage, conformance or tests. It catches drift, not intent: a
session that never runs it, or edits its records, is not stopped
([gate audit](./gate-audit.md)).
