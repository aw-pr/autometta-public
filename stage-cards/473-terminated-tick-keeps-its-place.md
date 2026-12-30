# Stage card 473: Card 450's test covers a tick ended with SIGTERM

## Metadata

- **Authored:** 2026-12-27
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/473-terminated-tick-keeps-its-place
- **Source:** Weekly review, 27 December 2026.
- **Proposal:** P-20261227-e6a5
- **Approval:** The operator, 27 December 2026, asked which weekly-review decisions they approve: "All as recommended (Recommended)". The scope recorded for P-20261227-e6a5: "policy yes: add a SIGTERM case to card 450's frozen test". For the second amendment, the operator on 27 December 2026, in the parent chat and relayed by the orchestrator: "yes you can change any frozen tests as you see fir in this run."
- **Capabilities:** testing
- **Path claims:** scripts/fire-ends-without-a-slow-repo-contract-smoke.sh, stage-cards/450-fire-ends-without-a-slow-repo.md, scripts/terminated-tick-keeps-its-place-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Frontier tier on the worker because the operator asked for the stronger models while quota is plentiful (P-20261222-7aa8). Medium effort: given text and one note. Opus 5.6 judges from the other family. No Check needs the process table, a socket or the network; the test signals only process groups it started, which the Codex workspace sandbox allowed for card 450.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 27 December 2026, at d4088f0d; one finding folded in

## Surfacing concern

A fleet fire can leave a subscriber working. A record then holds its place and protects its Git repository until its whole process group is gone. On 25 December 2026 card 450's first attempt lost that record too early: ending the leading process with SIGTERM ran its exit trap, which removed the record while a shell it had started was still changing the repo. A fixer round repaired it at a cost of 3.0M tokens and changed no test. Card 450's frozen test kills only with SIGKILL, which runs no trap, so the defect could return with the test green.

The landed code is right, so the new case passes on the base's `scripts/tick.sh`. What is red on the base is that card 450's test has no such case. This card's `bites` puts the old defect back in a copy and shows that the new case then fails.

The same test also has a case that fails on a busy host. `the-fire-ends-without-it` lets the fire wait three seconds for its subscribers and expects only `slow` to be left. In one of twelve runs of the case alone on `8aa16f45`, at load averages of 27 to 36, `a` and `b` had not finished in three seconds either. The fire named all three as still working, `a` and `b` then flushed the wake-ups themselves as they should, and the case counted three flushes instead of one. The product is right and the wait is too short.

## Objective

Card 450's frozen test fails if ending a subscriber's leading process with SIGTERM gives up its place while its group still works, and its first case no longer depends on two idle subscribers finishing in three seconds.

## Inputs (read these in your own context)

- `scripts/terminated-tick-keeps-its-place-contract-smoke.sh`, this card's frozen contract. Read it first.
- `scripts/fire-ends-without-a-slow-repo-contract-smoke.sh`: `count_active`, `hold_mv`, `case_a_killed_tick_is_not_joined`, `case_places_hold_across_fires` and the `risks` list.
- `scripts/tick.sh`: `subscriber_finished`, `earlier_subscriber_jobs`. Read only.
- `stage-cards/450-fire-ends-without-a-slow-repo.md`

## Deliverables

This card authorises two amendments to card 450's frozen block, made together, and nothing else in that block moves. The digest is exact, so copy the text exactly.

| Owning card | Smoke | Case | Digest before | Digest after |
| --- | --- | --- | --- | --- |
| `stage-cards/450-fire-ends-without-a-slow-repo.md` | `scripts/fire-ends-without-a-slow-repo-contract-smoke.sh` | `a-terminated-tick-keeps-its-place` (new) | `sha256:95743c2a32a94d50aeae49be24a295139d55c4d051a2e35c1a7398723da6a652` | `sha256:1819dad5bc218acf14566dde832b4f6e9ab62d3a129455f7ce297816f63dd72e` |
| `stage-cards/450-fire-ends-without-a-slow-repo.md` | `scripts/fire-ends-without-a-slow-repo-contract-smoke.sh` | `the-fire-ends-without-it` (three lines) | `sha256:95743c2a32a94d50aeae49be24a295139d55c4d051a2e35c1a7398723da6a652` | `sha256:1819dad5bc218acf14566dde832b4f6e9ab62d3a129455f7ce297816f63dd72e` |

The digest after covers both rows.

`a-terminated-tick-keeps-its-place`. Old expectation: none for SIGTERM. New: with two places, a later fire begins one subscriber at a time beside a terminated tick whose work goes on, does not join that tick's repo or take its lock, and begins the repo again once the work is gone.

`the-fire-ends-without-it`. Old expectation: the fire waits three seconds, `slow` holds for up to 30 seconds, and only `slow` is left working. New: the fire waits 20 seconds, `slow` holds for up to 60, and only `slow` is left working. Every assertion stays as it is, the count of exactly one flush at the end of the fire and a second after `slow` included. The case still proves that a fire ends without a slow subscriber, says so once, and flushes once then and once when `slow` finishes. That the wait follows its setting stays covered by `the-wait-follows-the-setting`. The other 15 cases stay as they are.

1. `scripts/fire-ends-without-a-slow-repo-contract-smoke.sh`: insert this text, with one blank line after it, directly before the line `# Kill the fire itself while slow is at work. It had no time to say whom it left,`:

```bash
# SIGTERM, unlike SIGKILL, lets the leading process run its exit trap. The place
# must still be held while a shell it started is working, and free afterwards.
case_a_terminated_tick_keeps_its_place() {
  local pid most
  new_fleet terminated slow r1 r2 r3
  count_active 30
  hold_mv '*/repos/slow/state/state.yaml'
  touch "$FLEET/release"
  fire PATH="$held_path" AUTOMETTA_FIRE_PARALLEL=2 || die "the fire exited $?"
  [[ -d "$FLEET/held" ]] && event_seen 'end slow' && ! event_seen 'mv done' || die "setup: slow is not held inside its tick"
  pid="$(holder slow)"
  kill -TERM "$pid" 2>/dev/null || die "the lock names no live process ('$pid')"
  until_true 15 dead "$pid" || die "setup: the process named in the lock did not end on SIGTERM"
  kill -0 -- "-$pid" 2>/dev/null || die "setup: the work of the terminated tick ended with it"
  : >"$FLEET/counts"
  fire AUTOMETTA_FIRE_PARALLEL=2 || die "the second fire exited $?"
  [[ "$(event_count 'start slow')" == 1 && "$(holder slow)" == "$pid" ]] || die "a second tick joined a repo where a terminated tick's work was still running"
  ! event_seen 'mv done' || die "setup: the held work ended too early"
  [[ "$(ticks r1)$(ticks r2)$(ticks r3)" == 222 ]] || die "the second fire did not tick every other subscriber"
  most="$(sort -n "$FLEET/counts" | tail -n 1)"
  [[ "$most" == 1 ]] || die "with two places, $most subscribers were begun beside a terminated tick whose work was still running"
  touch "$FLEET/mv-release"
  until_true 30 event_seen 'mv done' || die "setup: the held work did not end"
  until_true 10 ticked_again slow 2 || die "once the work was gone, no fire reclaimed the place and the lock"
  (( $(line_of 1 'mv done') < $(line_of 2 'start slow') )) || die "slow was begun again before the terminated tick's work was gone"
}
```

   In the `risks` list, put `a-terminated-tick-keeps-its-place` between `places-hold-across-fires` and `a-killed-fire-leaves-its-subscriber`.
2. The same file, in `case_the_fire_ends_without_it`: replace the two lines after `new_fleet ends slow a b` with these three:

```bash
  # a and b must finish in time on a busy host too: one left working flushes again.
  printf '%s\n' '[ "$name" != slow ] || hold 60' >"$FLEET/hook"
  fire AUTOMETTA_FIRE_LINGER_SECONDS=20 || die "the fire exited $?"
```

3. `stage-cards/450-fire-ends-without-a-slow-repo.md`: the `Assertions digest` line takes the digest after. At the end append a blank line, `## Amendment, <day> <month> <year>` with the date of the change, a blank line and a note, which ends the card. The note names card 473, both cases, SIGTERM, why SIGKILL could not show the defect, why the wait went from 3 to 20 seconds, the three quotes on this card's Approval line, and both digests.

## Constraints

- No other line of either file changes, and no product script does.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/terminated-tick-keeps-its-place-contract-smoke.sh owners
- red: bash scripts/terminated-tick-keeps-its-place-contract-smoke.sh bites
- red: bash scripts/fire-ends-without-a-slow-repo-contract-smoke.sh a-terminated-tick-keeps-its-place
- green: bash scripts/fire-ends-without-a-slow-repo-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change.

1. **The case is there and passes (P-20261227-e6a5).** Checks 3 and 4: the new case passes on the landed `scripts/tick.sh`, and so do the 16 others.
2. **It bites.** Check 2, `bites`: with the old defect back, the new case fails for its own reason.
3. **Only that moved, and it is recorded.** Check 1, `owners`: the block has the digest after; card 450 declares it, ends with the dated note and is otherwise unchanged. The verifier compares the diff of the smoke with Deliverables 1 and 2, and reads the note for the reason SIGKILL could not show the defect, the reason for the longer wait and for a heading that carries the real date of the change.
4. **Scope.** Judged by the verifier with `git diff --name-only HEAD` and `git status --short --untracked-files=all` in the run worktree, new files included: only the files in Path claims changed, the harness's own `state` link aside, and `scripts/check-contract-test-gate.sh print` on this card's frozen test prints the digest below.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/terminated-tick-keeps-its-place-contract-smoke.sh`
- **Assertions digest:** `sha256:fe2e6138fab67a70a6f5bf4137ac3db4e5c64ebfefd7052ab45b011f3d4d8ce9`
- **Oracle proof:** Red on `8aa16f45`: `owners` exits 1 with `is not amended as card 473 lists`, and `bites` and Check 3 with card 450's `no such case: a-terminated-tick-keeps-its-place`. That is the whole red: the product code is right on the base. With the amendment in a scratch copy, `owners` and `bites` pass, and the new case passes ten times out of ten against the landed `scripts/tick.sh`, at load averages between 130 and 300. In `bites` the old defect, a record removed by the exit trap, gives `with two places, 2 subscribers were begun beside a terminated tick whose work was still running`. For the second amendment, the case alone on `8aa16f45` failed one run in twelve, with `flushes: 3` counted; amended, it passed twelve runs in twelve at load averages of 19 to 64. The whole amended test passed once, 17 cases, at a load average of 14. The logs are author scratch, not committed: `t473.log`, `ten473.log`, `rate450.log`, `twelve450.log`, `full473b.log`.
- **Residual risk:** `bites` looks for the first two lines of `subscriber_finished` and fails as `setup` if a later card rewrites them. `owners` pins the digest after, so a later authorised amendment of card 450's block turns it red. SIGHUP takes the same path and has no case, because the approval names SIGTERM. Two idle subscribers that need more than 20 seconds would still fail `the-fire-ends-without-it`, and other cases keep the three-second wait.
- **Neighbours left out:** The other smokes strict lint names share only a file with this change, card 450's own card, and no product file changes here.
- **Preparation receipt:** Harness card. Seats, claims, digest pins, base red, stand-in and mutant done. Usage recorded by the parent.

## Out of scope

- Any change to `scripts/tick.sh`, and a case for SIGHUP or SIGINT.

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker/verifier pair, for given text and one note. Landed cards of that shape, 463-command-line-read-survives-load and 465-budget-smoke-names-its-seats, took 1.0M and 2.0M. First attempt and up to nine diagnosed repairs within existing caps.

## Dispatch envelope

Worker and verifier: run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is the copy of this card inside the run worktree, and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. The whole of card 450's test takes about five minutes, longer on a busy host. Colours in Checks describe the base; the candidate must exit 0 on all of them. A Check that times out on a busy host is run again alone, and both runs are recorded. Record revision, command, exit status and last line for each. Do not edit this card's frozen block, and leave the change uncommitted.

## Family-specific notes

None. Both seats work on throwaway fleets in temporary homes.
