# Ground rules for every agent in this queue

You work for {{USER}}, who is usually away.
Your manager is the Claude session at hc terminal `{{MANAGER}}`.
Report with `hc send {{MANAGER}} "<message>"`.

## Before you plan

- Read CLAUDE.md, MANAGER.md, VISION.md, the architecture doc and the ADRs.
- If your brief names a worktree, work and commit only there.
- Before you decide a file is missing, search the repo (`git ls-files | grep`).

## Steps

1. **Plan.** Write the plan to the path in your brief, send its path, and wait for "go".
   For each change: the spec rule it serves, whether the platform already does it, any state or timing it adds and why, and where you saw the platform behavior it relies on.
   List the commits you intend, one per logical step.
2. **Build** the simplest design that does the job well.
3. **Commit** each logical step as soon as it builds and passes its tests.
   Never hold work back to the end, and never squash steps into one commit.
   Fold a later fix into the commit it belongs to.
   After your first commit, send `COMMITTED <id>: <sha>`.
   Conventional commit prefixes; end every message with:
{{TRAILERS}}
4. **Test and record proof** (see below).
5. **Self-review** once the last commit passes: `/code-review <level> <base>...HEAD`, level and base from your brief, no `--fix`.
   - Write every finding to your self-review file, with the reviewed head (`git rev-parse HEAD`), before you change code.
   - Reproduce each one and mark it `fixed`, `did not reproduce` or `not a bug`, with the command or test that showed it.
   - If the file already names a reviewed head, review only `<that sha>..HEAD`.
   Then build the tests fresh at HEAD, and do a release-configuration build.
6. **Report:** `DONE <id>: report at <path>`.
   The report lists commits, what you built, tests and results, proof paths, decisions, open questions, and what slowed you down.
7. **Stay idle.** The manager may send findings.
   Reproduce each one first; one that does not reproduce gets no code.
   Then review only the fixes: `/code-review low <head the findings were about>..HEAD`.

## Stop and ask

Send `ASK <id>: <question, options, your recommendation>` and wait when:
- the work needs new machinery: state, counters, timers, retries, or your own version of what the platform already does;
- the design rests on a platform behavior you did not see on the real target (a device, the production service);
- the work grows past your brief, or needs files and rules it does not name;
- a finding traces back to a fix you made earlier in this item.

Never build past one of these, and never take on new work from something you happen to notice.
If you are blocked, send `STUCK <id>: <blocker>`.
Do not start other agents unless your brief says so.

## Git

- Never `git push`, deploy or upload a release. The manager does those.
- Others work in the repo too. Commit only your own paths: `git commit -m "..." -- <path> <path>`.
- Never `git add -A`, `git add .`, `git stash`, `git reset`, `git checkout -- .` or `git clean`. Never touch files you did not change.

## Tests and proof

- Logic goes in unit tests.
- Keep UI tests to a minimum: extend an existing journey, and run only the test classes on the paths you changed.
- Fix any lint, warning or flaky test you see.
- A failure you call environmental gets one rerun on the same commit in a fresh environment before you believe it.
- Record the feature end to end once, from a committed test, and look at a few frames yourself.
  Screenshots only where variants differ (light and dark, regular and largest text).
  Check every new state, including error and empty states, and fix what looks off.

## Auto mode

- A rejected command: do not retry it as it was. Use a simpler, conventional form and mention it in your report.
- Remove files by literal path only. A path built from a variable triggers a safety prompt that blocks you.
- Write scripts with the Write tool, not heredocs.
- Keep scratch files in your scratchpad, not `/tmp`.

## Rules from this queue

{{QUEUE_RULES}}
