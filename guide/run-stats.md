# Measuring the workflow

How each run records its own numbers, and how to read them.

Every full-gear run seeds a short `## Run stats` block into its plan file when
the plan is written, then keeps it as a running ledger — each key is filled at
the checkpoint its *Filled at* column names and the block is closed before the
change summary. It holds findings actioned, rejected and dropped at each critic
pass, defects that escaped both passes, agents spawned, which gates needed
a fix loop (`gates_failed`, a list such as `2,4`, tallied per gate; the older
`gates_failed_first_pass` count still parses and shows as `n=2`), and the
computed review verdicts (`verdicts`, copied from the script that computes them
where a project [opted in](./install.md#review-verdict), and shown in the
`VERDICTS` column; what its values mean is on that key's row in the
[format doc](../scripts/run-stats.example.md)).
Light-gear runs write a shorter block, to `docs/plans/light-runs.md`, that the
parser reports on its own line, apart from the full-gear ratios. A bug found
after a full-gear run closed can be recorded against it as `escaped_late` (the
user confirms first; the procedure is under *Late escapes* in the format doc;
light runs are not eligible), and the parser then adds a line for the escape
rate that includes those.
[`scripts/run-stats.sh`](../scripts/run-stats.sh) aggregates those blocks; the
format is [`scripts/run-stats.example.md`](../scripts/run-stats.example.md). A
key holding `pending` (not reached yet) lists the run as still pending and keeps
it out of the ratios, `escaped_late` and `verdicts` excepted (there it is only a
wrong value, which the parser lists), whereas `unknown` (not knowable) is
written rather than guessed. The parser also lists unfilled sections, malformed
blocks and still-pending runs by `file:line`. It takes any number of
directories, so the corpus can span projects rather than being capped at one
repo's runs:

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
