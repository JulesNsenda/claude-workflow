[ -n "${RUNNER_TEMP:-}" ] || { echo "run this through bash scripts/tests/run-stats.sh every-parser-path-can-fail" >&2; eval 'return 2' 2>/dev/null || exit 2; }
# Same house rule as the ref-check job: each fixture asserts the
# message of THE path it exercises, never just an exit status, and each
# was verified by mutation (neuter the guard in a copy of the script;
# the fixture must go red with its own error). The parser always exits
# 0, so the message is the only thing there is to assert on.
fx="$RUNNER_TEMP/rs-fixture"
rs="$PWD/scripts/run-stats.sh"

fresh() { rm -rf "$fx"; mkdir -p "$fx"; }

# A complete block: $1 = date, $2 = slug.
# The light example, cut out of the format doc so it stays the single
# source of its shape: from the Light gear paragraph to the first closing
# fence, CRs stripped (Markdown checks out CRLF on Windows).
light_block() {
  sed -n '/^\*\*Light gear\.\*\*/,$p' scripts/run-stats.example.md | tr -d '\r' | sed -n '/^```yaml$/,/^```$/{p;/^```$/q}'
}

block() {
  printf '```yaml\ndate: %s\nslug: %s\ngear: full\neffort_plan: high\neffort_diff: high\n' "$1" "$2"
  printf 'findings_plan_actioned: 1\nfindings_plan_rejected: 0\nfindings_plan_dropped: 0\n'
  printf 'findings_diff_actioned: 1\nfindings_diff_rejected: 0\nfindings_diff_dropped: 0\n'
  printf 'escaped: 0\nagents_spawned: 3\ngates_failed_first_pass: none\nescalated_from: none\n```\n'
}

# A block whose gates line is replaced: $1 = date, $2 = slug, $3 = the
# line to write where block() puts the legacy gates_failed_first_pass.
gblock() { block "$1" "$2" | sed "s/^gates_failed_first_pass: none\$/$3/"; }

# stdout + stderr, from inside the fixture dir; args default to the dir
# itself (absolute, so listings read $fx/...). Callers on the exit-1
# paths add || true.
run() { out=$(cd "$fx" && bash "$rs" "${@:-$fx}" 2>&1 </dev/null); }

# A "## Run stats" heading to start a plan; the same block cut off before
# its closing fence; the assertion for a single counted run.
head_run() { printf '# P\n\n## Run stats\n\n'; }
open_block() { block "$@" | sed '$d'; }
# A complete block with escaped_late appended: $1 = date, $2 = slug, $3 = the
# value. Appended with printf, not a sed newline replacement (GNU-only).
late_block() { open_block "$1" "$2"; printf 'escaped_late: %s\n```\n' "$3"; }
# The light example with escaped_late appended: $1 = the value.
late_light() { light_block | sed '$d'; printf 'escaped_late: %s\n```\n' "$1"; }
one_run() { expect 'Ratios over 1 complete run(s).' "$1"; }

# The assertions record a failure and carry on, so a broken parser (or a
# mutant) shows EVERY fixture it breaks in one run; the step exits
# non-zero once, at the end.
fail=0
red() { echo "::error::$1"; printf '%s\n' "$out" | cat -v; fail=1; }

# $1 = fixed string that must appear, $2 = label
expect() {
  if printf '%s\n' "$out" | grep -qF -- "$1"; then echo "  ok - $2"
  else red "$2: expected message not found: $1"; fi
}
# $1 = fixed string that must NOT appear, $2 = label
refute() {
  if printf '%s\n' "$out" | grep -qF -- "$1"; then red "$2: unexpected output present: $1"; fi
}
# $1 = raw byte sequence (printf escapes) that must NOT appear anywhere.
refute_bytes() {
  if printf '%s' "$out" | grep -qF -- "$(printf "$1")"; then red "$2: raw control bytes reached the output"; fi
}

# 1 - suffixed heading parses, "Run statsheet" does not, and two
# blocks with one (date, slug) but different values in ONE file are
# two runs, not a duplicate.
fresh; cp scripts/run-stats.example.md "$fx/plan.md"
{ printf '\n## Run stats — phase 2\n\n'; block 2026-07-25 opus-5-adoption
  printf '\n## Run statsheet\n\n'; block 2026-07-26 not-a-stats-heading; } >> "$fx/plan.md"
run
expect 'Ratios over 2 complete run(s).' 'fixture 1 (suffixed heading in, "Run statsheet" out)'
refute 'duplicate block' 'fixture 1 (same-file repeat with new values is not a duplicate)'
refute 'pair(s) appear' 'fixture 1 (same-file repeat is not a cross-file collision)'

# 2 - a duplicate is a block with identical values, in another file
# too. The same date and slug with different values is two plans that
# happen to share a name, not a duplicate.
fresh
{ printf '# A\n\n## Run stats\n\n'; block 2026-08-01 copied-plan; } > "$fx/a.md"
{ printf '# B\n\n## Run stats\n\n'; block 2026-08-01 copied-plan; } > "$fx/b.md"
run
expect '1 duplicate block(s) (identical values)' 'fixture 2 (cross-file identical copy)'
{ printf '# B\n\n## Run stats\n\n'; block 2026-08-01 copied-plan | sed 's/^agents_spawned: 3$/agents_spawned: 4/'; } > "$fx/b.md"
run
refute 'duplicate block' 'fixture 2 (same date and slug, different values, is not a duplicate)'

# 3 - the same block pasted twice in one file is a duplicate.
fresh
{ printf '# A\n\n## Run stats\n\n'; block 2026-08-01 pasted
  printf '\n## Run stats — again\n\n'; block 2026-08-01 pasted; } > "$fx/a.md"
run
expect '1 duplicate block(s) (identical values)' 'fixture 3 (same-file identical paste)'

# 4 - one directory, three spellings, is counted once.
fresh
{ printf '# A\n\n## Run stats\n\n'; block 2026-08-01 only-once; } > "$fx/a.md"
run "$fx" "$fx/" .
one_run 'fixture 4 (directory spelled three ways is deduped)'

# 5 - a plain relative path (not assignment-shaped) still parses.
fresh; mkdir -p "$fx/sub/dir"
{ printf '# A\n\n## Run stats\n\n'; block 2026-08-01 relative-path; } > "$fx/sub/dir/p.md"
run sub/dir
one_run 'fixture 5 (relative sub/dir parses)'

# 6 - CDPATH must not defeat the directory dedupe: with CDPATH=. a bare
# `cd plans` prints the path and would canonicalise differently.
fresh; mkdir -p "$fx/plans"
{ printf '# A\n\n## Run stats\n\n'; block 2026-08-01 cdpath; } > "$fx/plans/p.md"
out=$(cd "$fx" && CDPATH=. bash "$rs" plans ./plans 2>&1 </dev/null)
one_run 'fixture 6 (CDPATH does not split one directory in two)'

# 7 - near-miss headings are warned about, each case on its own; an
# H1 title is not. (Two spaces and the right case is a heading: 34.)
fresh
printf '# Run stats\n\n## run stats\n\n  ## Run Stats\n\n### Run stats\n' > "$fx/near.md"
run
expect "heading not parsed (expected \"## Run stats\"): $fx/near.md:3" 'fixture 7 (lower-case near miss)'
expect "heading not parsed (expected \"## Run stats\"): $fx/near.md:5" 'fixture 7 (indented, mis-cased near miss)'
expect "heading not parsed (expected \"## Run stats\"): $fx/near.md:7" 'fixture 7 (### near miss)'
refute "$fx/near.md:1" 'fixture 7 (H1 must not warn)'

# 8 - a near miss quoted inside a fence is text, not a heading.
fresh
printf '# P\n\n## Notes\n\n```markdown\n## run stats\n### Run stats\n```\n' > "$fx/quoted.md"
run
refute 'heading not parsed' 'fixture 8 (no near-miss warning inside a fence)'

# 9 - a ### Run stats INSIDE an accepted section is a sub-heading.
fresh
{ printf '# P\n\n## Run stats\n\n### Run stats\n\n'; block 2026-08-02 sub-run-stats; } > "$fx/subrs.md"
run
refute 'heading not parsed' 'fixture 9 (### inside a section does not warn)'
one_run 'fixture 9 (block under it still parses)'

# 10 - unfilled and malformed are listed by file:line. The complete
# file sorts FIRST, so a stale "a fence was seen" flag would turn the
# placeholder into a malformed block; and the placeholder ends at EOF,
# so it is only attributed to its own file if bfile is captured.
fresh
{ printf '# A\n\n## Run stats\n\n'; block 2026-08-01 complete-run; } > "$fx/a.md"
printf '# B\n\n## Run stats\n\n_To be filled in._\n' > "$fx/b.md"
printf '# C\n\n## Run stats\n\n```yaml\nTBD\n```\n' > "$fx/c.md"
run
expect '1 stats section(s) never filled in:' 'fixture 10 (unfilled count)'
expect "  $fx/b.md:3" 'fixture 10 (unfilled section named by its own file)'
refute "$fx/a.md:" 'fixture 10 (complete file must not be listed)'
expect '1 malformed block(s) (fence with no recognised key):' 'fixture 10 (malformed count)'
expect "  $fx/c.md:3" 'fixture 10 (malformed block listed by file)'

# 11 - a corpus of only placeholders still lists them (n == 0 path).
fresh
printf '# A\n\n## Run stats\n\n_To be filled in._\n' > "$fx/a.md"
run
expect 'run-stats: no run-stats blocks found.' 'fixture 11 (empty-corpus message)'
expect 'never filled in:' 'fixture 11 (placeholders listed when nothing parsed)'
expect "  $fx/a.md:3" 'fixture 11 (placeholder named)'

# 12 - a sub-heading inside the section does not cut the block off.
fresh
{ printf '# P\n\n## Run stats\n\n### Phase 1\n\n'; block 2026-08-02 sub-heading; } > "$fx/sub.md"
run
one_run 'fixture 12 (block under a ### sub-heading parses)'

# 13 - an H2 ends the section: a fence under the NEXT heading is not
# this section's block.
fresh
{ printf '# P\n\n## Run stats\n\n_todo_\n\n## Notes\n\n'; block 2026-08-02 under-notes; } > "$fx/h2.md"
run
expect 'never filled in' 'fixture 13 (section ended at the H2)'
refute 'malformed block(s) (' 'fixture 13 (later fence is not this block)'

# 14 - an unclosed stats fence followed by an accepted stats heading:
# the heading proves the fence never closed. The retry's BARE fence
# would otherwise close the first fence and count its partial block.
fresh
{ head_run; open_block 2026-08-03 first-try
  printf '\n## Run stats — retry\n\nnotes\n\n'; block 2026-08-04 retry-run | sed '1s/.*/```/'; } > "$fx/open.md"
run
expect "run-stats: unclosed fence: $fx/open.md:5" 'fixture 14 (stats heading proves the fence never closed)'
expect 'retry-run' 'fixture 14 (the retry block is the one counted)'
refute 'first-try' 'fixture 14 (partial block not counted)'

# 15 - same, but the evidence is a fence line carrying an info string
# (no heading at all): the bash fence's closer would otherwise close the
# stats fence and count the partial block.
fresh
{ head_run; open_block 2026-08-03 never-closed
  printf '\n```bash\necho hi\n```\n'; } > "$fx/info.md"
run
expect "run-stats: unclosed fence: $fx/info.md:5" 'fixture 15 (info-string fence proves the fence never closed)'
refute 'Ratios over' 'fixture 15 (partial block not counted)'
expect "  $fx/info.md:3" 'fixture 15 (listed as malformed)'

# 16 - a "## note" line inside a closed block is a YAML comment, not
# evidence of an unclosed fence.
fresh
{ head_run; block 2026-08-05 yaml-comment | sed '3i## note'; } > "$fx/c2.md"
run
one_run 'fixture 16 (## comment inside a block parses)'
refute 'unclosed fence' 'fixture 16 (## comment is not evidence)'

# 17 - a "# note" comment in the middle of a block is skipped quietly.
fresh
{ head_run; block 2026-08-05 hash-comment | sed '8i# note'; } > "$fx/c1.md"
run
one_run 'fixture 17 (# comment inside a block parses)'
refute 'unparsable' 'fixture 17 (comment is not an unparsable line)'

# 18 - a heading quoted inside an ordinary fence is not a heading.
fresh
{ printf '# P\n\n## Approach\n\n```markdown\n## Run stats — phase 2\n```\n\n## Run stats\n\n'
  block 2026-08-04 real-one; } > "$fx/q.md"
run
one_run 'fixture 18 (quoted heading ignored, real block parsed)'
refute 'never filled in' 'fixture 18 (quoted heading did not open a section)'

# 19 - a non-yaml fence under the stats heading is ordinary code; the
# yaml block after it is the stats block.
fresh
{ printf '# P\n\n## Run stats\n\n```markdown\ndate: 2000-01-01\nslug: quoted-example\n```\n\n'
  block 2026-08-05 after-markdown; } > "$fx/md.md"
run
one_run 'fixture 19 (yaml block after a markdown fence parses)'
refute 'quoted-example' 'fixture 19 (the quoted markdown is not parsed)'
refute 'malformed block(s) (' 'fixture 19 (markdown fence is not a malformed block)'

# 20 - a closer must be bare: a ```bash line inside a markdown fence
# does not close it, so the heading after it is a real heading.
fresh
{ printf '# P\n\n```markdown\n```bash\necho hi\n```\n\n## Run stats\n\n'
  block 2026-08-05 after-bash-line; } > "$fx/bare.md"
run
one_run 'fixture 20 (info-string line does not close a fence)'
refute 'unclosed fence' 'fixture 20 (no unclosed-fence warning)'

# 21 - one block per heading: a second yaml fence is warned about and
# not parsed.
fresh
{ head_run; block 2026-08-06 first-block
  printf '\n'; block 2026-08-07 second-block; } > "$fx/two.md"
run
l2=$(grep -n '^```yaml' "$fx/two.md" | sed -n 2p | cut -d: -f1)
expect 'second block under one heading (use "## Run stats — <label>"): '"$fx/two.md:$l2" 'fixture 21 (second block warned)'
one_run 'fixture 21 (second block not parsed)'

# 22 - a keyless placeholder fence does not take the heading's slot: the
# real block after it counts, with no second-block warning.
fresh
{ printf '# P\n\n## Run stats\n\n```yaml\nTBD\n```\n\n'; block 2026-08-06 after-placeholder; } > "$fx/ph.md"
run
one_run 'fixture 22 (real block after a placeholder fence counts)'
refute 'second block' 'fixture 22 (placeholder did not use up the slot)'

# 23 - a longer outer fence can quote a shorter one.
fresh
{ printf '# P\n\n## Approach\n\n````markdown\n```yaml\nnot: a block\n```\n````\n\n## Run stats\n\n'
  block 2026-08-08 after-nested; } > "$fx/nested.md"
run
one_run 'fixture 23 (block after a nested fence parses)'
refute 'unclosed fence' 'fixture 23 (nested fence closes on its own length)'

# 24 - an unclosed stats fence is discarded at a file boundary, and
# does not take the next file with it.
fresh
{ printf '# A\n\n## Run stats\n\n'; open_block 2026-08-03 never-closed; } > "$fx/a-open.md"
{ printf '# B\n\n## Run stats\n\n'; block 2026-08-04 after-open; } > "$fx/b-ok.md"
run
expect "run-stats: unclosed fence: $fx/a-open.md:5" 'fixture 24 (unclosed fence names its opening line)'
one_run 'fixture 24 (partial block not counted, later file parses)'
expect "  $fx/a-open.md:3" 'fixture 24 (partial block listed as malformed)'

# 25 - an unclosed ORDINARY fence inside a stats section is a malformed
# section, not an unfilled one; the next file is unaffected.
fresh
printf '# A\n\n## Run stats\n\n```bash\necho never closed\n' > "$fx/a-bash.md"
{ printf '# B\n\n## Run stats\n\n'; block 2026-08-04 after-bash; } > "$fx/b-ok.md"
run
expect "run-stats: unclosed fence: $fx/a-bash.md:5" 'fixture 25 (unclosed bash fence warned)'
expect "  $fx/a-bash.md:3" 'fixture 25 (listed as malformed)'
refute 'never filled in' 'fixture 25 (not reported as unfilled)'
one_run 'fixture 25 (later file parses)'

# 26 - same at EOF of the LAST file (nothing follows to hide behind).
fresh
{ printf '# B\n\n## Run stats\n\n'; block 2026-08-04 fine; } > "$fx/b-ok.md"
{ printf '# Z\n\n## Run stats\n\n'; open_block 2026-08-09 eof-open; } > "$fx/z-open.md"
run
expect "run-stats: unclosed fence: $fx/z-open.md:5" 'fixture 26 (EOF unclosed fence warned)'
one_run 'fixture 26 (partial block at EOF not counted)'

# 27 - within one file, a later accepted heading proves the fence was
# never closed. The partial block is discarded, the retry parses.
fresh
{ head_run; open_block 2026-08-05 first-try
  printf '\n## Run stats — retry\n\n'; block 2026-08-06 retry; } > "$fx/u.md"
run
expect "run-stats: unclosed fence: $fx/u.md:5" 'fixture 27 (unclosed fence names its opening line)'
one_run 'fixture 27 (only the retry block counts)'

# 28 - a new file starts outside any section: a fenced block with no
# heading, sorted after a file whose section is still open, is not
# collected (a second one would draw the second-block warning).
fresh
printf '# A\n\n## Run stats\n\nstill open at EOF\n' > "$fx/a.md"
{ block 2026-08-07 headless-1; printf '\n'; block 2026-08-08 headless-2; } > "$fx/b.md"
run
refute 'second block' 'fixture 28 (instats does not leak across files)'
expect "  $fx/a.md:3" 'fixture 28 (the open section is listed as unfilled)'

# 29 - CRLF checkout. The CR survives on any Linux awk; Git Bash's
# gawk strips it in text-mode I/O, so this only proves anything on the
# runner (see the CRLF note in .claude/CLAUDE.md).
fresh
sed 's/$/\r/' scripts/run-stats.example.md > "$fx/crlf.md"
run
one_run 'fixture 29 (CRLF input parses)'
expect 'Actioned findings + escapes: 14 ' 'fixture 29 (CRLF denominator)'

# 30 - filenames are attacker-shaped text: ESC and a newline in one
# must not reach the terminal through ANY message that names a file.
# (Linux only; NTFS refuses such names.)
fresh
pre=$(printf 'esc\033[31m\nX'); pre=${pre%X} # X keeps the trailing newline
printf '# P\n\n## run stats\n' > "$fx/${pre}n.md"                      # near miss
printf '# P\n\n## Run stats\n\n_todo_\n' > "$fx/${pre}u.md"             # unfilled
printf '# P\n\n## Run stats\n\n```yaml\nTBD\n```\n' > "$fx/${pre}m.md"  # malformed
printf '# P\n\n## Run stats\n\n```yaml\ndate: 2026-01-01\n' > "$fx/${pre}z.md" # unclosed
{ printf '# P\n\n## Run stats\n\n'; block 2026-01-02 pend-name | sed 's/^escaped: 0$/escaped: pending/'; } > "$fx/${pre}p.md" # pending
{ printf '# P\n\n## Run stats\n\n'; gblock 2026-01-03 bad-gates 'gates_failed: 9'; } > "$fx/${pre}g.md" # malformed gates_failed
{ head_run; block 2026-01-04 gear-name | sed 's/^gear: full$/gear: ful/'; } > "$fx/${pre}t.md" # bad gear
{ head_run; late_block 2026-01-05 late-name 2x; } > "$fx/${pre}l.md" # malformed escaped_late
run
refute_bytes '\033' 'fixture 30 (ESC from a filename)'
expect "  $fx/esc?[31m?t.md:3" 'fixture 30 (gear listing)'
expect "  $fx/esc?[31m?p.md:3" 'fixture 30 (pending listing)'
expect "  $fx/esc?[31m?g.md:3" 'fixture 30 (malformed gates_failed listing)'
expect "  $fx/esc?[31m?l.md:3" 'fixture 30 (malformed escaped_late listing)'
expect "heading not parsed (expected \"## Run stats\"): $fx/esc?[31m?n.md:3" 'fixture 30 (near-miss warning)'
expect "  $fx/esc?[31m?u.md:3" 'fixture 30 (unfilled listing)'
expect "  $fx/esc?[31m?m.md:3" 'fixture 30 (malformed listing)'
expect "unclosed fence: $fx/esc?[31m?z.md:5" 'fixture 30 (unclosed-fence warning)'

# 31 - values: UTF-8 C1 (U+009B, the 8-bit CSI), a bidi override
# (U+202E), LRM (U+200E) and ALM (U+061C) are neutralised too.
fresh
{ head_run; block 2026-08-07 "$(printf 'a\302\233b')"
  printf '\n## Run stats — two\n\n'; block 2026-08-08 "$(printf 'c\342\200\256d')"
  printf '\n## Run stats — three\n\n'; block 2026-08-09 "$(printf 'e\342\200\216f')"
  printf '\n## Run stats — four\n\n'; block 2026-08-10 "$(printf 'g\330\234h')"; } > "$fx/v.md"
run
refute_bytes '\302\233' 'fixture 31 (UTF-8 C1 in a value)'
refute_bytes '\342\200\256' 'fixture 31 (bidi override in a value)'
refute_bytes '\342\200\216' 'fixture 31 (LRM in a value)'
refute_bytes '\330\234' 'fixture 31 (ALM in a value)'
expect 'a?b ' 'fixture 31 (C1 replaced)'
expect 'c?d ' 'fixture 31 (bidi replaced)'
expect 'e?f ' 'fixture 31 (LRM replaced)'
expect 'g?h ' 'fixture 31 (ALM replaced)'

# 32 - a relative path shaped like x=y is a path, not an awk variable
# assignment. (A directory named fence=1 is fine on NTFS too.)
fresh; mkdir -p "$fx/fence=1"
{ head_run; block 2026-08-09 assignment-shaped; } > "$fx/fence=1/p.md"
run fence=1
one_run 'fixture 32 (x=y path is read as a file)'

# 33 - the bash-side message for a missing directory is sanitised by
# the same clean() (that path exits 1, hence || true): ESC, a UTF-8 C1
# pair and a bidi override all become ?.
run "$fx/missing$(printf '\033\302\233\342\200\256')dir" || true
refute_bytes '\033' 'fixture 33 (ESC from a directory name)'
refute_bytes '\302\233' 'fixture 33 (C1 from a directory name)'
refute_bytes '\342\200\256' 'fixture 33 (bidi from a directory name)'
expect 'no such directory: ' 'fixture 33 (message printed)'
expect 'missing???dir' 'fixture 33 (control bytes became ?)'

# 34 - 0-3 leading spaces make a heading; 4 or more is a code block, so
# it is neither parsed nor warned about.
fresh
{ printf '# P\n\n  ## Run stats\n\n'; block 2026-08-10 indented-heading; } > "$fx/ind2.md"
run
one_run 'fixture 34 (two-space heading parses)'
fresh
{ printf '# P\n\n    ## Run stats\n\n'; block 2026-08-10 code-block-heading; } > "$fx/ind4.md"
run
refute 'heading not parsed' 'fixture 34 (four-space line is not warned about)'
refute 'Ratios over' 'fixture 34 (four-space line is not a heading)'

# 35 - inside a four-backtick stats fence, a shorter info-string fence
# line is content (CommonMark), not evidence the fence never closed.
fresh
{ printf '# P\n\n## Run stats\n\n'
  block 2026-08-11 four-ticks | sed '1s/.*/````yaml/; $s/.*/````/; 3i```bash'; } > "$fx/four.md"
run
one_run 'fixture 35 (shorter info-string line inside a longer fence is content)'
refute 'unclosed fence' 'fixture 35 (no unclosed-fence warning)'

# 36 - when no run has a full set of counters the table prints but the
# ratios do not, and the diagnostics still say why (usable == 0 path).
# One unknown counter and one non-integer counter, so both causes are
# counted separately.
fresh
{ head_run; block 2026-08-12 unknown-counter | sed 's/^escaped: 0$/escaped: unknown/'
  printf '\n## Run stats — two\n\n'; block 2026-08-13 junk-counter | sed 's/^escaped: 0$/escaped: many/'; } > "$fx/inc.md"
run
expect 'No full-gear run had a complete set of counters — no headline ratios computed.' 'fixture 36 (no-usable-run message)'
refute 'Ratios over' 'fixture 36 (no ratios computed)'
expect '2 run(s) excluded from the ratios (incomplete counters).' 'fixture 36 (excluded count)'
expect '1 counter(s) recorded as unknown or missing.' 'fixture 36 (unknown counted)'
expect '1 counter(s) were neither an integer nor "unknown"' 'fixture 36 (suspect counted)'

# 37 - the "skipped:" summary counts malformed blocks and unparsable
# lines, on the ratios path and on the n == 0 path. A keyless placeholder
# body such as TBD is itself an unparsable line, hence the counts below.
fresh
{ printf '# A\n\n## Run stats\n\n'; block 2026-08-14 has-junk-line | sed '3ijunk without a colon'; } > "$fx/a.md"
printf '# C\n\n## Run stats\n\n```yaml\nTBD\n```\n' > "$fx/c.md"
run
expect 'skipped: 1 malformed block(s), 2 unparsable line(s).' 'fixture 37 (skipped summary with ratios)'
one_run 'fixture 37 (the good block still counts)'
fresh
printf '# C\n\n## Run stats\n\n```yaml\nTBD\n```\n' > "$fx/c.md"
run
expect 'run-stats: no run-stats blocks found.' 'fixture 37 (n == 0)'
expect 'skipped: 1 malformed block(s), 1 unparsable line(s).' 'fixture 37 (skipped summary when nothing parsed)'

# 38 - a directory literally named "-" is a path, not "the previous
# directory" (cd - would print and then fail or resolve elsewhere).
fresh; mkdir -p "$fx/-"
{ head_run; block 2026-08-15 dash-dir; } > "$fx/-/p.md"
run - ./-
one_run 'fixture 38 (directory named - is a path, and dedupes against ./-)'

# 39 - the same (date, slug) in two files with different values is not
# a duplicate, but it is said out loud (a stale copy or a collision).
# Both runs still count.
fresh
{ printf '# A\n\n## Run stats\n\n'; block 2026-08-16 shared-name; } > "$fx/a.md"
{ printf '# B\n\n## Run stats\n\n'; block 2026-08-16 shared-name | sed 's/^escaped: 0$/escaped: 1/'; } > "$fx/b.md"
run
expect '1 (date, slug) pair(s) appear in more than one file with different values' 'fixture 39 (cross-file name collision is reported)'
expect 'Ratios over 2 complete run(s).' 'fixture 39 (both runs still count)'
refute 'duplicate block' 'fixture 39 (not an exact duplicate)'

# 40 - a directory that cannot be entered is reported, not skipped.
# Root ignores chmod 000, and so does NTFS (Git Bash): both skip, the second
# with a printed line, found by trying to enter the directory rather than by
# guessing the platform.
if [ "$(id -u)" != 0 ]; then
  fresh; mkdir -p "$fx/locked"
  { head_run; block 2026-08-17 locked-dir; } > "$fx/locked/p.md"
  chmod 000 "$fx/locked"
  if ( cd "$fx/locked" ) 2>/dev/null; then
    chmod 755 "$fx/locked"
    echo "fixture 40 skipped: this filesystem ignores chmod 000 (NTFS under Git Bash), so the directory is still enterable"
  else
    run "$fx/locked" || true
    chmod 755 "$fx/locked"
    expect 'run-stats: cannot enter directory:' 'fixture 40 (unreadable directory is reported)'
  fi
fi

# 41 - a pair shared by three files is still one pair, said once.
fresh
for e in 0 1 2; do
  { head_run; block 2026-08-18 three-way | sed "s/^escaped: 0\$/escaped: $e/"; } > "$fx/f$e.md"
done
run
expect '1 (date, slug) pair(s) appear in more than one file' 'fixture 41 (a pair in three files is counted once)'

# 42 - a block with plan counters known and everything else pending,
# including gates_failed (the literal seed is fixture 53). It is
# listed as still pending, by file:line, and kept out of the ratios;
# pending is not "unknown" and not suspect. The complete run beside
# it proves the denominator is untouched.
fresh
{ printf '# P\n\n## Run stats\n\n```yaml\ndate: 2026-09-01\nslug: seeded\ngear: full\neffort_plan: high\n'
  printf 'effort_diff: pending\nfindings_plan_actioned: 3\nfindings_plan_rejected: 1\nfindings_plan_dropped: 0\n'
  printf 'findings_diff_actioned: pending\nfindings_diff_rejected: pending\nfindings_diff_dropped: pending\n'
  printf 'escaped: pending\nagents_spawned: pending\ngates_failed: pending\nescalated_from: none\n```\n'; } > "$fx/p.md"
{ head_run; block 2026-09-02 finished-run; } > "$fx/q.md"
run
expect '1 run(s) still pending (unfinished or abandoned):' 'fixture 42 (pending run counted)'
expect "  $fx/p.md:3" 'fixture 42 (pending run named by file:line)'
refute "$fx/q.md:" 'fixture 42 (finished run is not listed)'
one_run 'fixture 42 (pending run is out of the ratios)'
expect 'Actioned findings + escapes: 2 ' 'fixture 42 (pending plan counters stay out of the denominator)'
refute 'recorded as unknown or missing' 'fixture 42 (pending is not folded into unknown)'
refute 'neither an integer' 'fixture 42 (pending is not a suspect value)'

# 43 - gates_failed is normalised (spaces, brackets, order) and
# validated: "2, 4" and "[4,2]" are the list 2,4 and each counts G2 and
# G4 once; "2,6" names no gate 6, is reported on its own line, and still
# counts as a row (it is not a ratio counter) but not in the tally.
fresh
{ head_run; gblock 2026-09-03 spaced 'gates_failed: 2, 4'
  printf '\n## Run stats — two\n\n'; gblock 2026-09-04 bracketed 'gates_failed: [4,2]'
  printf '\n## Run stats — three\n\n'; gblock 2026-09-05 bad-gate 'gates_failed: 2,6'; } > "$fx/g.md"
run
expect 'runs with a fix loop, by gate (2 runs with gates_failed): G1 0 · G2 2 · G3 0 · G4 2 · G5 0' 'fixture 43 (list normalised, tally counts each gate once per run)'
expect '1 gates_failed value(s) not none, pending, unknown or a list of gates 1–5:' 'fixture 43 (malformed value has its own listing)'
l3=$(grep -n 'Run stats — three' "$fx/g.md" | cut -d: -f1)
expect "  $fx/g.md:$l3" 'fixture 43 (malformed value named by file:line)'
expect 'Ratios over 3 complete run(s).' 'fixture 43 (malformed gates_failed does not exclude the run)'
refute 'neither an integer' 'fixture 43 (not reported as a suspect counter)'

# 44 - a legacy block (gates_failed_first_pass, no gates_failed) still
# parses and shows the count as n=2, so it cannot read as "gate 2" (a
# non-integer legacy value, such as 2x, gets the same n= prefix). Legacy
# rows are not tallied, and the tally line says so rather than showing
# zeros that read as "no loops".
fresh
{ head_run; gblock 2026-09-06 legacy 'gates_failed_first_pass: 2'
  printf '\n## Run stats — two\n\n'; gblock 2026-09-06 legacy-odd 'gates_failed_first_pass: 2x'; } > "$fx/l.md"
run
expect 'Ratios over 2 complete run(s).' 'fixture 44 (legacy blocks parse)'
expect ' n=2 ' 'fixture 44 (legacy count rendered n=2)'
expect ' n=2x ' 'fixture 44 (non-integer legacy value is prefixed too)'
expect '(0 runs with gates_failed): G1 0 · G2 0 · G3 0 · G4 0 · G5 0 — 2 legacy rows not tallied' 'fixture 44 (legacy rows are counted as not tallied)'
refute 'gates_failed value' 'fixture 44 (legacy key is not a malformed gates_failed)'

# 45 - unknown and none are valid gates_failed values and not malformed;
# none joins the tally as a run with zero loops, unknown does not. A
# gates_failed of pending holds the block open: the run is listed as still
# pending, kept out of the ratios, and kept out of the tally.
fresh
{ head_run; gblock 2026-09-07 pend-gates 'gates_failed: pending'
  printf '\n## Run stats — two\n\n'; gblock 2026-09-08 unk-gates 'gates_failed: unknown'
  printf '\n## Run stats — three\n\n'; gblock 2026-09-09 no-loops 'gates_failed: none'; } > "$fx/s.md"
run
refute 'gates_failed value' 'fixture 45 (pending and unknown are not malformed)'
expect 'runs with a fix loop, by gate (1 runs with gates_failed): G1 0 · G2 0 · G3 0 · G4 0 · G5 0' 'fixture 45 (only none joins the tally, as zero loops)'
expect 'Ratios over 2 complete run(s).' 'fixture 45 (the pending run is out of the ratios)'
expect '1 run(s) still pending (unfinished or abandoned):' 'fixture 45 (pending gates_failed holds the run open)'
expect "  $fx/s.md:3" 'fixture 45 (pending run named by file:line)'

# 46, 47 - pending in a key that is not a gating counter still holds the
# run open (its running totals may be partial): only escaped, then only
# agents_spawned. Every other counter is an integer; the finished sibling
# proves the denominator is untouched.
for key in escaped agents_spawned; do
  fresh
  { head_run; block 2026-09-10 "open-$key" | sed "s/^$key: [0-9]*\$/$key: pending/"; } > "$fx/o.md"
  { head_run; block 2026-09-11 finished-run; } > "$fx/q.md"
  run
  expect '1 run(s) still pending (unfinished or abandoned):' "fixture 46/47 ($key pending lists the run)"
  expect "  $fx/o.md:3" "fixture 46/47 ($key pending named by file:line)"
  one_run "fixture 46/47 ($key pending keeps the run out of the ratios)"
  expect 'Actioned findings + escapes: 2 ' "fixture 46/47 ($key pending leaves the denominator alone)"
  refute 'recorded as unknown or missing' "fixture 46/47 ($key pending is not unknown)"
done

# 48 - the duplicate check compares the NORMALISED gates_failed, so the
# same list spelled "2,4" and "[4, 2]" is one value, in two files.
fresh
{ head_run; gblock 2026-09-12 same-plan 'gates_failed: 2,4'; } > "$fx/a.md"
{ head_run; gblock 2026-09-12 same-plan 'gates_failed: [4, 2]'; } > "$fx/b.md"
run
expect '1 duplicate block(s) (identical values)' 'fixture 48 (equal gate lists spelled differently are a duplicate)'

# 49 - with both keys present, gates_failed is the cell and the legacy
# count is neither shown nor counted.
fresh
{ head_run; gblock 2026-09-13 both-keys 'gates_failed: 2,4\ngates_failed_first_pass: 3'; } > "$fx/b.md"
run
expect ' 2,4 ' 'fixture 49 (the list is shown)'
refute 'n=' 'fixture 49 (the legacy count is not shown)'
refute 'legacy row' 'fixture 49 (the legacy count is not counted)'

# 50 - a pending run with a valid gates_failed list is out of the tally
# too: its loops are a running total, not a result. The finished sibling
# (none) is the only tallied run.
fresh
{ head_run; gblock 2026-09-14 open-run 'gates_failed: 2,4' | sed 's/^escaped: 0$/escaped: pending/'; } > "$fx/o.md"
{ head_run; gblock 2026-09-15 closed-run 'gates_failed: none'; } > "$fx/q.md"
run
expect 'runs with a fix loop, by gate (1 runs with gates_failed): G1 0 · G2 0 · G3 0 · G4 0 · G5 0' 'fixture 50 (pending run is not tallied)'

# 51 - a legacy gates_failed_first_pass of none, unknown or pending is
# shown as the word, never as n=none: only a count gets the n= prefix.
# (The default block carries none; the others are rewritten.) The GATES
# cell is the 9-wide column, so the word is followed by a space.
fresh
{ head_run; block 2026-09-16 legacy-none
  printf '\n## Run stats — two\n\n'; gblock 2026-09-17 legacy-unknown 'gates_failed_first_pass: unknown'
  printf '\n## Run stats — three\n\n'; gblock 2026-09-18 legacy-pending 'gates_failed_first_pass: pending'; } > "$fx/w.md"
run
expect ' none      none ' 'fixture 51 (legacy none is shown as none)'
expect ' unknown   none ' 'fixture 51 (legacy unknown is shown as unknown)'
expect ' pending   none ' 'fixture 51 (legacy pending is shown as pending)'
refute 'n=none' 'fixture 51 (legacy none is not prefixed)'
refute 'n=unknown' 'fixture 51 (legacy unknown is not prefixed)'
refute 'n=pending' 'fixture 51 (legacy pending is not prefixed)'

# 52 - a malformed gates_failed is shown in the GATES cell exactly as
# written (so the reader sees what to fix) and is listed. Gate 0 is not
# a gate: the valid range is 1-5, both ends.
fresh
{ head_run; gblock 2026-09-19 zero-gate 'gates_failed: 0'
  printf '\n## Run stats — two\n\n'; gblock 2026-09-20 junk-gate 'gates_failed: 2;x'; } > "$fx/z.md"
run
expect '2 gates_failed value(s) not none, pending, unknown or a list of gates 1–5:' 'fixture 52 (gate 0 and 2;x are both malformed)'
expect ' 0         none ' 'fixture 52 (gate 0 shown as written)'
expect ' 2;x       none ' 'fixture 52 (malformed value shown as written)'
refute 'runs with a fix loop' 'fixture 52 (malformed rows are not tallied, so no tally line)'

# 53, 54 - the lifecycle, literally: a block seeded from the Filled at
# table (plan counters known, effort_diff / findings_diff_* / escaped
# pending, gates_failed none, agents_spawned an integer) is listed as
# still pending by file:line; the same block closed (every pending
# resolved, gates_failed 2,4) is a clean complete run with the tally,
# and nothing is listed as pending or complained about.
seed_block() {
  printf '```yaml\ndate: 2026-09-20\nslug: lifecycle\ngear: full\neffort_plan: high\n'
  printf 'effort_diff: pending\nfindings_plan_actioned: 3\nfindings_plan_rejected: 1\nfindings_plan_dropped: 0\n'
  printf 'findings_diff_actioned: pending\nfindings_diff_rejected: pending\nfindings_diff_dropped: pending\n'
  printf 'escaped: pending\nagents_spawned: 5\ngates_failed: none\nescalated_from: none\n```\n'
}
# The same block with every pending resolved and gates_failed 2,4.
closed_block() {
  printf '```yaml\ndate: 2026-09-20\nslug: lifecycle\ngear: full\neffort_plan: high\n'
  printf 'effort_diff: high\nfindings_plan_actioned: 3\nfindings_plan_rejected: 1\nfindings_plan_dropped: 0\n'
  printf 'findings_diff_actioned: 2\nfindings_diff_rejected: 1\nfindings_diff_dropped: 0\n'
  printf 'escaped: 0\nagents_spawned: 9\ngates_failed: 2,4\nescalated_from: none\n```\n'
}
fresh
{ head_run; seed_block; } > "$fx/p.md"
run
expect '1 run(s) still pending (unfinished or abandoned):' 'fixture 53 (seeded block is pending)'
expect "  $fx/p.md:3" 'fixture 53 (seeded block named by file:line)'
refute 'Ratios over' 'fixture 53 (seeded block is out of the ratios)'
refute 'gates_failed value' 'fixture 53 (gates_failed none is not malformed)'
refute 'recorded as unknown or missing' 'fixture 53 (pending is not folded into unknown)'
fresh
{ head_run; closed_block; } > "$fx/p.md"
run
one_run 'fixture 54 (closed block is a complete run)'
expect 'runs with a fix loop, by gate (1 runs with gates_failed): G1 0 · G2 1 · G3 0 · G4 1 · G5 0' 'fixture 54 (closed block is tallied)'
refute 'still pending' 'fixture 54 (nothing left pending)'
refute 'gates_failed value' 'fixture 54 (the list parses)'
refute 'malformed' 'fixture 54 (no complaint)'
refute 'neither an integer' 'fixture 54 (no suspect counter)'

# 55 - the close check plan-gates step 11 tells the orchestrator to run:
# copy the plan into an empty directory, run the parser, and require the
# ratio line, nothing after the "dropped" line, and an empty stderr. A
# mistyped key (escapd) emits only a count diagnostic that names no
# file, so a check keyed on the file name would pass it.
close_ok() { # $1 = plan file; returns 0 only if the close criteria hold
  cd_dir="$RUNNER_TEMP/close-check"; rm -rf "$cd_dir"; mkdir -p "$cd_dir"
  cp "$1" "$cd_dir/"
  cout=$(bash "$rs" "$cd_dir" 2>"$RUNNER_TEMP/close-check.err")
  [ -z "$(cat "$RUNNER_TEMP/close-check.err")" ] || return 1
  printf '%s\n' "$cout" | grep -qF 'Ratios over 1 complete run(s).' || return 1
  clast=$(printf '%s\n' "$cout" | grep -v '^$' | tail -1)
  case $clast in *'dropped without individual reasons'*) return 0 ;; *) return 1 ;; esac
}
fresh
{ head_run; closed_block; } > "$fx/good.md"
{ head_run; closed_block | sed 's/^escaped:/escapd:/'; } > "$fx/typo.md"
if close_ok "$fx/good.md"; then echo "  ok - fixture 55 (a clean closed block passes the close check)"
else red "fixture 55: a clean closed block failed the close check"; fi
if close_ok "$fx/typo.md"; then red "fixture 55: a mistyped key passed the close check"
else echo "  ok - fixture 55 (a mistyped key fails the close check)"; fi
# A malformed gates_failed still yields the ratio line (it is a
# dimension, not a counter); only the trailing listing catches it.
{ head_run; closed_block | sed 's/^gates_failed: .*/gates_failed: 2;x/'; } > "$fx/gate.md"
if close_ok "$fx/gate.md"; then red "fixture 55: a malformed gates_failed passed the close check"
else echo "  ok - fixture 55 (a malformed gates_failed fails the close check)"; fi
# Two criteria that no output line can catch for these inputs: a plan
# holding two complete runs prints "Ratios over 2" and still ends on the
# dropped line (only the ratio-line criterion fails it); a near-miss
# heading after a good block warns on stderr only (only the empty-stderr
# criterion fails it).
{ head_run; closed_block; printf '\n## Run stats — again\n\n'; closed_block | sed 's/^slug: lifecycle$/slug: second/'; } > "$fx/two.md"
if close_ok "$fx/two.md"; then red "fixture 55: two runs passed the one-run close check"
else echo "  ok - fixture 55 (a second run fails the close check)"; fi
{ head_run; closed_block; printf '\n## run stats\n'; } > "$fx/warn.md"
if close_ok "$fx/warn.md"; then red "fixture 55: a stderr warning passed the close check"
else echo "  ok - fixture 55 (a stderr warning fails the close check)"; fi

# 56 - light gear is reported on its own line and never pooled into the
# headline. The light block is extracted from the example (the doc stays
# the single source of its shape) and parsed beside a full run with a
# DIFFERENT escape rate (0 of 2 against the light 1 of 2), so a parser
# that pools them moves the headline off 0.0% and the 1-run count off 1.
# The full run is marked escalated from light, hence the k of 1. The
# light block has no plan-stage keys: reporting them as unknown counters
# would mean the light completeness rule is gone.
fresh
{ head_run; light_block; } > "$fx/light.md"
{ head_run; block 2026-08-20 full-escalated | sed 's/^escalated_from: none$/escalated_from: light/'; } > "$fx/full.md"
run
want56='light gear: escaped review 50.0% (1 runs; 1 full runs escalated from light)'
expect 'escaped both passes      0.0%  (0/2)' 'fixture 56 (headline is full runs only)'
one_run 'fixture 56 (the light run is not in the full count)'
refute 'second block' 'fixture 56 (the extracted example is one clean block)'
refute 'recorded as unknown or missing' 'fixture 56 (a light run is not missing plan-stage keys)'
refute 'excluded from the ratios' 'fixture 56 (the light run is complete)'
if [ "$(printf '%s\n' "$out" | grep -A1 'escaped both passes' | tail -1)" = "$want56" ]
then echo "  ok - fixture 56 (the exact light line sits directly under escaped both passes)"
else red "fixture 56: the light line is not directly under escaped both passes"; fi
last=$(printf '%s\n' "$out" | grep -v '^$' | tail -1)
case $last in *'dropped without individual reasons'*) echo "  ok - fixture 56 (still ends on the dropped line)" ;;
  *) red "fixture 56: output no longer ends on the dropped line" ;; esac

# 57 - a corpus with no full run omits the headline and says so, and
# the light line still prints (n = 1, k = 0). Neither the ratio header
# nor the rejection line may appear.
fresh
{ head_run; light_block; } > "$fx/light.md"
run
expect 'No full-gear run — headline ratios omitted.' 'fixture 57 (no-full-run message)'
expect 'light gear: escaped review 50.0% (1 runs; 0 full runs escalated from light)' 'fixture 57 (light line without a full run)'
refute 'Ratios over' 'fixture 57 (no headline)'
refute 'critic rejection rate' 'fixture 57 (no rejection line)'
refute 'had a complete set of counters' 'fixture 57 (not the all-incomplete message)'

# 58 - a gear that is neither full nor light is listed by file:line and
# the run stays out of every ratio; the good full run beside it is
# untouched and no light line appears.
fresh
{ head_run; block 2026-08-21 gear-typo | sed 's/^gear: full$/gear: ful/'; } > "$fx/g.md"
{ head_run; block 2026-08-22 gear-ok; } > "$fx/ok.md"
# A light-shaped block with a mis-cased gear: its plan-stage keys are
# absent, so only the gear listing may speak (no unknown counters).
{ head_run; light_block | sed 's/^gear: light$/gear: Light/'; } > "$fx/cased.md"
run
expect '2 gear value(s) not full or light (run left out of the ratios):' 'fixture 58 (bad gear has its own listing)'
expect "  $fx/g.md:3" 'fixture 58 (bad gear named by file:line)'
expect "  $fx/cased.md:3" 'fixture 58 (mis-cased gear named by file:line)'
refute 'recorded as unknown' 'fixture 58 (a bad-gear run is not scored on counters)'
refute 'neither an integer' 'fixture 58 (a bad-gear run is not scored on counters, suspect)'
one_run 'fixture 58 (bad gear is out of the ratios)'
refute 'light gear:' 'fixture 58 (a typo is not read as light)'
refute 'excluded from the ratios' 'fixture 58 (not counted as an incomplete run)'

# 59 - a light run whose escaped is not an integer is incomplete and
# stays out of the light line, as its own counter diagnostics say; a
# block with no gear key at all is a full run (older blocks).
fresh
{ head_run; light_block | sed 's/^escaped: 1$/escaped: many/'; } > "$fx/light.md"
{ head_run; block 2026-08-23 no-gear | sed '/^gear: full$/d'; } > "$fx/nogear.md"
run
expect '1 run(s) excluded from the ratios (incomplete counters).' 'fixture 59 (junk light counter makes the run incomplete)'
expect '1 counter(s) were neither an integer nor "unknown"' 'fixture 59 (reported as suspect)'
refute 'light gear:' 'fixture 59 (incomplete light run is not reported)'
one_run 'fixture 59 (a block with no gear key is a full run)'

# 60 - a clean light run (nothing actioned, nothing escaped) has no rate
# to give: n/a, not a division by zero.
fresh
{ head_run; light_block | sed 's/^findings_diff_actioned: 1$/findings_diff_actioned: 0/; s/^escaped: 1$/escaped: 0/'; } > "$fx/light.md"
run
expect 'light gear: escaped review n/a (1 runs; 0 full runs escalated from light)' 'fixture 60 (clean light run reads n/a)'

# 61 - gear: pending (a seeded, unclosed block) is not a gear typo: it is
# listed as still pending and counted as excluded, with no gear listing.
fresh
{ head_run; block 2026-08-24 seeded-gear | sed 's/^gear: full$/gear: pending/'; } > "$fx/p.md"
{ head_run; block 2026-08-25 gear-pending-ok; } > "$fx/ok.md"
run
expect '1 run(s) still pending (unfinished or abandoned):' 'fixture 61 (pending gear is a pending run)'
expect '1 run(s) excluded from the ratios (incomplete counters).' 'fixture 61 (pending gear counted as excluded)'
refute 'gear value(s)' 'fixture 61 (pending gear is not a gear typo)'
one_run 'fixture 61 (only the finished run counts)'

# 62 - a full run escalated from light counts toward k whatever its
# completeness, so the selection-bias flag cannot vanish with the run.
# Alone, it also exercises the all-incomplete message and the n/a line.
fresh
{ head_run; block 2026-08-26 escalated-pending | sed 's/^escaped: 0$/escaped: pending/; s/^escalated_from: none$/escalated_from: light/'; } > "$fx/e.md"
run
expect 'light gear: escaped review n/a (0 runs; 1 full runs escalated from light)' 'fixture 62 (an incomplete escalated run still counts in k)'
expect 'No full-gear run had a complete set of counters' 'fixture 62 (full runs exist but none is complete)'

# 63 - the same k flag on the headline path: a COMPLETE full run
# escalated from light, with no light run beside it, still prints the
# light line (0 runs, k of 1). Fixture 62 only reaches the no-headline
# branch, so a light-line condition that dropped k on this branch
# survived until this fixture.
fresh
{ head_run; block 2026-08-27 escalated-complete | sed 's/^escalated_from: none$/escalated_from: light/'; } > "$fx/e.md"
run
one_run 'fixture 63 (the escalated run is complete)'
expect 'light gear: escaped review n/a (0 runs; 1 full runs escalated from light)' 'fixture 63 (k alone prints the light line under a headline)'

# 64 - the pending scan covers every gear class. A light run closed
# with escaped still pending is listed as pending and kept out of the
# light line (its counters are not integers, so the counter loop alone
# would have read it as complete); a bad-gear run holding a pending
# key is still listed as pending, beside its own gear listing.
fresh
{ head_run; light_block | sed 's/^escaped: 1$/escaped: pending/'; } > "$fx/lp.md"
{ head_run; block 2026-08-28 bad-pending | sed 's/^gear: full$/gear: ful/; s/^escaped: 0$/escaped: pending/'; } > "$fx/bp.md"
run
expect '2 run(s) still pending (unfinished or abandoned):' 'fixture 64 (pending is scanned for light and bad gear)'
expect "  $fx/lp.md:3" 'fixture 64 (pending light run named by file:line)'
expect "  $fx/bp.md:3" 'fixture 64 (pending bad-gear run named by file:line)'
expect '1 gear value(s) not full or light (run left out of the ratios):' 'fixture 64 (bad gear still has its own listing)'
refute 'light gear:' 'fixture 64 (a pending light run is not a complete light run)'

# 65 - escaped_late: an absent key reads as 0 and a 1 adds to it, over
# complete full runs. Two runs with real = 4 and late = 1 give
# (0+1)/(4+1) = 20.0%, and "Ratios over 2" shows the absent-key run was
# not dropped (a gating escaped_late would drop it). The line sits
# directly under "escaped both passes" with no light run, and directly
# under the light line once there is one.
want65='escaped incl. found after merge   20.0%  (1/5, 2 runs)'
fresh
{ head_run; block 2026-09-21 late-absent; } > "$fx/a.md"
{ head_run; late_block 2026-09-22 late-one 1; } > "$fx/b.md"
run
expect 'Ratios over 2 complete run(s).' 'fixture 65 (a run with no escaped_late is still complete)'
if [ "$(printf '%s\n' "$out" | grep -A1 'escaped both passes' | tail -1)" = "$want65" ]
then echo "  ok - fixture 65 (the exact late line sits directly under escaped both passes)"
else red "fixture 65: the late line is missing, wrong, or not under escaped both passes"; fi
refute 'escaped_late value(s)' 'fixture 65 (1 and absent are not listed)'
{ head_run; light_block; } > "$fx/light.md"
run
if [ "$(printf '%s\n' "$out" | grep -A1 'light gear:' | tail -1)" = "$want65" ]
then echo "  ok - fixture 65 (the late line sits directly under the light line)"
else red "fixture 65: the late line is not directly under the light line"; fi

# 66, 68, 71 - an escaped_late that is not an integer (2x prose, pending,
# unknown) is listed by file:line as not counted, and its run leaves the
# late population, but the run stays complete in the headline: the line
# stays silent (nothing to sum), the value is never coerced (2x is not 2),
# pending does not hold the run open (it is outside the pending scan), and
# unknown is not a counter diagnostic.
for v in 2x pending unknown; do
  fresh
  { head_run; late_block 2026-09-23 "late-$v" "$v"; } > "$fx/m.md"
  run
  expect '1 escaped_late value(s) not counted:' "fixture 66 ($v has its own listing)"
  expect "  $fx/m.md:3" "fixture 66 ($v named by file:line)"
  one_run "fixture 66 ($v: the run is still complete)"
  refute 'escaped incl. found after merge' "fixture 66 ($v is not coerced into the sum)"
  refute 'excluded from the ratios' "fixture 66 ($v: not an incomplete run)"
  refute 'neither an integer' "fixture 66 ($v: not a suspect counter)"
  refute 'still pending' "fixture 66 ($v: the pending scan does not cover escaped_late)"
  refute 'recorded as unknown' "fixture 66 ($v: not a counter)"
done

# 67 - a clean run (late 1) beside a malformed one (2x): the line uses the
# clean run alone, (0+1)/(2+1) over 1 run. A malformed run left in the
# denominator would read 20.0% (1/5, 2 runs).
fresh
{ head_run; late_block 2026-09-24 late-known 1; } > "$fx/a.md"
{ head_run; late_block 2026-09-25 late-junk 2x; } > "$fx/b.md"
run
expect 'Ratios over 2 complete run(s).' 'fixture 67 (the malformed run keeps its place in the headline)'
expect 'escaped incl. found after merge   33.3%  (1/3, 1 runs)' 'fixture 67 (the late line uses the clean run alone)'
expect '1 escaped_late value(s) not counted:' 'fixture 67 (the malformed run is listed)'
expect "  $fx/b.md:3" 'fixture 67 (named by file:line)'

# 69 - an absent escaped_late and an explicit 0 are the same value: two
# otherwise identical blocks in two files are a duplicate, not a
# (date, slug) pair with different values.
fresh
{ head_run; block 2026-09-27 late-dup; } > "$fx/a.md"
{ head_run; late_block 2026-09-27 late-dup 0; } > "$fx/b.md"
run
expect '1 duplicate block(s) (identical values)' 'fixture 69 (absent and 0 are one value)'
refute 'pair(s)' 'fixture 69 (not read as differing values)'

# 70 - only complete full runs are summed. An incomplete full run (a
# diff counter unknown) and a light run both carry an escaped_late; if
# either leaked in, the line would read more than (0+1)/(2+1) over 1
# run. Both are listed as not counted.
fresh
{ head_run; late_block 2026-09-28 late-complete 1; } > "$fx/a.md"
{ head_run; late_block 2026-09-29 late-incomplete 5 | sed 's/^findings_diff_actioned: 1$/findings_diff_actioned: unknown/'; } > "$fx/b.md"
{ head_run; late_light 3; } > "$fx/light.md"
run
expect 'escaped incl. found after merge   33.3%  (1/3, 1 runs)' 'fixture 70 (incomplete and light runs are not summed)'
expect '2 escaped_late value(s) not counted:' 'fixture 70 (both are listed)'

# 72 - escaped_late is part of the duplicate key: the same (date, slug) in
# two files with escaped_late 0 versus 1 is a pair with different
# values, not a duplicate.
fresh
{ head_run; late_block 2026-10-01 late-pair 0; } > "$fx/a.md"
{ head_run; late_block 2026-10-01 late-pair 1; } > "$fx/b.md"
run
expect '1 (date, slug) pair(s) appear in more than one file with different values' 'fixture 72 (0 versus 1 differ)'
refute 'duplicate' 'fixture 72 (not a duplicate)'

# 73 - a light run and a bad-gear run carrying escaped_late are listed as
# not counted, and the light line is unchanged by it.
fresh
{ head_run; late_light 2; } > "$fx/light.md"
{ head_run; late_block 2026-10-02 late-bad-gear 1 | sed 's/^gear: full$/gear: ful/'; } > "$fx/g.md"
run
expect '2 escaped_late value(s) not counted:' 'fixture 73 (light and bad-gear runs are listed)'
expect 'light gear: escaped review 50.0% (1 runs; 0 full runs escalated from light)' 'fixture 73 (the light line is unchanged)'
refute 'escaped incl. found after merge' 'fixture 73 (neither run joins the late line)'

# 74 - a bad-gear run is not scored, so its gates_failed stays out of the
# fix-loop tally; the finished sibling (none) is the only tallied run.
fresh
{ head_run; gblock 2026-10-03 bad-gear-loops 'gates_failed: 2,4' | sed 's/^gear: full$/gear: ful/'; } > "$fx/g.md"
{ head_run; gblock 2026-10-04 good-gear 'gates_failed: none'; } > "$fx/ok.md"
run
expect 'runs with a fix loop, by gate (1 runs with gates_failed): G1 0 · G2 0 · G3 0 · G4 0 · G5 0' 'fixture 74 (a bad-gear run is not tallied)'

# 75 - the late line's numerator and denominator carry the run's own
# escaped, not only escaped_late. Every fixture above has escaped 0, so
# a line built from escaped_late alone (or one that left escaped out of
# the accumulators) read the same there. Here escaped is 1 and late is 1
# over real = 3: (1 + 1) / (3 + 1) = 2/4, and the headline stays 1/3.
fresh
{ head_run; late_block 2026-10-03 late-with-escape 1 | sed 's/^escaped: 0$/escaped: 1/'; } > "$fx/a.md"
run
expect 'escaped both passes     33.3%  (1/3)' 'fixture 75 (the headline carries escaped alone)'
expect 'escaped incl. found after merge   50.0%  (2/4, 1 runs)' 'fixture 75 (the late line adds escaped_late to escaped and to the base)'

# 76 - the EFFORT column is wide enough for the longest value pair the
# format allows, unknown/unknown (15 characters; a resumed run can hold
# `unknown`, an open one `pending`). It was 9 wide, which cut it to
# unknown/u. Asserted with the next column
# attached, in both the header and the row, so the cell is whole and
# the header was widened with it, not merely a prefix of something longer.
fresh
{ head_run; block 2026-10-05 wide-effort | sed -e 's/^effort_plan: high$/effort_plan: unknown/' -e 's/^effort_diff: high$/effort_diff: unknown/'; } > "$fx/a.md"
run
one_run 'fixture 76 (the run still counts: effort keys are not ratio counters)'
expect 'unknown/unknown 1/0/0' 'fixture 76 (the EFFORT cell is not truncated)'
expect 'EFFORT          PLAN a/r/d' 'fixture 76 (the EFFORT header is as wide as the cell)'

exit "$fail"
