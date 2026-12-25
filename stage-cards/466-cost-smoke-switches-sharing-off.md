# Stage card 466: The tick cost smoke switches sharing off where the tick still shares

## Metadata

- **Authored:** 2026-12-25
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/466-cost-smoke-switches-sharing-off
- **Source:** Backlog after the 24 December cutover. The operator chose this scope on 24 December 2026, "Owed work + 1ac0".
- **Approval:** the operator, answering the carding chat's question at 2026-12-25T08:57Z, "Yes, amend (Recommended)". The question: "Card 466 repairs the tick-cost smoke by amending the 'sharing-lost' case in card 357's frozen test and pinning both arms to one repo at a time. May it make that amendment?"
- **Capabilities:** testing
- **Path claims:** scripts/tick-cost-smoke.sh, scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh, stage-cards/357-smoke-timing-is-a-same-run-ratio.md, scripts/cost-smoke-switches-sharing-off-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium effort for given text in two smokes and one note. Opus 5.6 independently compares the diff with this card. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** 25 December 2026, read-only at `b24f46ab`, no Checks run. Folded in: the claim that Check 11 protects a slow repo is dropped, since `controls` does not run that case; card 357's amendment now supersedes what card 357 says of the removed share file; the Oracle proof gives the paths of its receipts. Its two questions, approval and the case of the slow repo, are answered by the Approval line and by that dropped claim.

## Surfacing concern

`scripts/tick-cost-smoke.sh` compares the tick with itself with build-check sharing off (card 357). It switches sharing off with a `mktemp` that refuses the share file. Card 391 (`4f4dd951`) removed that file: `main` in `scripts/tick.sh` now runs the check once before the first subscriber and every visit inherits the result. The shim matches nothing, both arms share, and the smoke fails with `pre-change tick did not compute one build check per repo (got 1, expected 6)`. It passes at `0ef71ac2`, the parent of card 391, and fails from `4f4dd951` to `f0ee1f6e`. Card 357's test fails three of its four cases for the same reason.

Card 391 also made a fire visit up to four repos at once, and that changes what the ratio can show. Sharing saves one build check for each further visit. Visited one at a time, the five saved checks are wall time. Visited four at once they overlap, and the saving shrinks to about one check's length. Measured on a stand-in on 25 December 2026 on a 12-core host at load averages of 15 to 18:

| Width | Shared tick over unshared tick | Result at 0.80 |
| --- | --- | --- |
| 1 | 0.31, 0.35, 0.33 | 3 of 3 pass |
| 4, the default | 0.58, 0.66, 0.87 | 2 of 3 pass |

So at the default width the premise of card 357, that a shared tick costs at most 0.80 of an unshared one, does not reliably hold. This card does not force it: both arms visit one repo at a time, which is how the fire ran when card 357 set the limit, and the smoke then claims only what sharing saves per visit. It says nothing about the wall time of a parallel fire.

One case of card 357's test, `sharing-lost`, plants its fault through the removed share file, so it cannot run in any repair of the smoke. The operator approved amending it.

## Objective

`scripts/tick-cost-smoke.sh` again compares a shared tick with an unshared one, one subscriber at a time, with card 105's assertions unchanged, and card 357 records the one case of its test that moves.

## Inputs (read these in your own context)

- `scripts/cost-smoke-switches-sharing-off-contract-smoke.sh` (frozen). Read it first.
- `scripts/tick-cost-smoke.sh` and `scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh`, the whole of each.
- `scripts/tick.sh`: `refresh_heartbeat_build_check`, `run_heartbeat`, `fire_parallel_width` and `main`'s subscriber loop, read only.
- `stage-cards/357-smoke-timing-is-a-same-run-ratio.md`

## Deliverables

The fenced text below is indented by three spaces to sit in the list; the files do not carry those three spaces.

1. `scripts/tick-cost-smoke.sh`, outside card 105's frozen block only. In `timed_tick`, remove `tick_path` and its `if`, and run the tick with `AUTOMETTA_FIRE_PARALLEL=1` in both arms, with a comment that says why. Replace the `no-share` directory and its `mktemp` with:

   ```sh
   # Sharing off: the tick gets no build check to share, and every visit computes its own.
   mv "$legacy_root/scripts/heartbeat.sh" "$legacy_root/scripts/heartbeat-shared.sh"
   cat > "$legacy_root/scripts/heartbeat.sh" <<'SH'
   #!/usr/bin/env bash
   real="$(dirname "$0")/heartbeat-shared.sh"
   [[ "${1:-}" != --build-check-json ]] || exit 1
   check="$(env -u AUTOMETTA_BUILD_CHECK_JSON "$real" --build-check-json)"
   AUTOMETTA_BUILD_CHECK_JSON="$check" exec "$real" "$@"
   SH
   chmod +x "$legacy_root/scripts/heartbeat.sh"
   ```

2. `scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh`: this card authorises one amendment to card 357's frozen block, the `sharing-lost` section, from its comment to the line before `# One build check, but every`. The digest is exact, so copy the text exactly. The section becomes this, followed by one blank line:

   ```sh
   # The tick gets no build check to share, so every subscriber computes its own.
   # The reference already does that, so only the tick that shares is planted on.
   if want sharing-lost; then
     anchor tick-cost-smoke.sh '"$candidate_controller" candidate'
     plant <<'SH'
   #!/usr/bin/env bash
   if [[ "$AUTOMETTA_TICK_COST_BUILD_CHECK_COUNT" == */candidate.count ]]; then
     [[ "${1:-}" != --build-check-json ]] || exit 1
     unset AUTOMETTA_BUILD_CHECK_JSON
   fi
   SH
     time_it
     [[ "$rc" != 0 ]] || fail "sharing-lost: passes with sharing removed: $last"
     [[ "$last" == 'FAIL: candidate tick did not share the build check across the fleet (got 6, expected 1)' ]] \
       || fail "sharing-lost: failed for another reason: $last"
   fi
   ```

   | Owning card | Smoke | Case | Digest before | Digest after |
   | --- | --- | --- | --- | --- |
   | `stage-cards/357-smoke-timing-is-a-same-run-ratio.md` | `scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh` | `sharing-lost` | `sha256:20f0891b7be4825f26f8a053fb05a06ff4ed698dc599969f62e3a2ca088ec4f2` | `sha256:b8a2c15f2012f422783a12e8c8eb7790bd199f6827d107dfd3c7de88bea87451` |

   Old expectation: a tick that cannot make its share file computes six checks and the smoke fails on that count. New expectation: a tick whose visits get no shared check computes six and the smoke fails on that count, with the same message. The case still proves that the smoke cannot pass once sharing is gone. `frozen-block`, `grown-tick` and `sharing-saves-nothing` do not move.
3. `stage-cards/357-smoke-timing-is-a-same-run-ratio.md`: the `Assertions digest` line takes the digest after. At the end append a blank line, `## Amendment, <day> <month> <year>` with the date of the change, a blank line and a note. The note names card 466, the words on this card's Approval line in full, the smoke, `sharing-lost`, card 391 as the change that turned it red, that the arms now visit one subscriber at a time and why, and both digests. It says in words that it supersedes what card 357 says of the share file made by `mktemp` with the template `autometta-build-check.`, in its Inputs, its Deliverable 1, its criterion 1, its criterion 4 and its Residual risk. It ends the card.

## Constraints

- Card 105's frozen block does not change by a byte, and its digest stays `sha256:957f60be8ea37be5b1f7ad96b588a01cd3dbee1a9d857efb84d52eba3454de23`.
- The limit stays 0.80 of the reference and the build-check stub stays at five seconds.
- No product script changes: `scripts/tick.sh` and `scripts/heartbeat.sh` are as they were.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/cost-smoke-switches-sharing-off-contract-smoke.sh width
- red: bash scripts/cost-smoke-switches-sharing-off-contract-smoke.sh visits
- red: bash scripts/cost-smoke-switches-sharing-off-contract-smoke.sh owners
- red: bash scripts/tick-cost-smoke.sh
- red: bash scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh grown-tick
- red: bash scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh sharing-lost
- red: bash scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh sharing-saves-nothing
- green: bash scripts/smoke-timing-is-a-same-run-ratio-contract-smoke.sh frozen-block
- green: bash scripts/tick-profile-smoke.sh
- green: bash scripts/installed-build-warning-smoke.sh
- green: bash scripts/fleet-fire-parallel-contract-smoke.sh controls

## Acceptance criteria

The worker and the verifier run all eleven Checks from the checkout root, one at a time. Each exits 0 after the change. The default limit of 600 seconds for one Check is enough.

1. **One subscriber at a time.** Check 1, `width`: both arms run at width 1 while the caller holds 6.
2. **The reference shares nothing and carries what the tick carries.** Check 2, `visits`: the reference computes six checks and hands one to each of six heartbeats; the tick computes one and hands it to six.
3. **The smoke passes and still bites.** Check 4, and Checks 5 to 8: card 357's four cases.
4. **Only that section moved, and it is recorded.** Check 3, `owners`: the block is unchanged outside `sharing-lost`, card 357 declares the new digest, ends with a dated note that quotes the approval, and is otherwise unchanged. The verifier reads the diff of both smokes against Deliverables 1 and 2 and the note against Deliverable 3, and runs `bash scripts/check-contract-test-gate.sh --verify-card stage-cards/357-smoke-timing-is-a-same-run-ratio.md --base <dispatch-base-sha>`, which exits 0.
5. **Scope.** The verifier reads the working tree against the recorded dispatch base: `git diff <dispatch-base-sha>` for the content of every change, and `git status --short` for new files, which it opens and reads. Only the two smokes and card 357 changed, apart from the harness's own records. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/cost-smoke-switches-sharing-off-contract-smoke.sh`
- **Assertions digest:** `sha256:c2a97cd7c8ae5f4c233b0a6fe2c18fb7b4bd80275269261e8b934126f12ba85a`
- **Oracle proof:** At `f0ee1f6e` `width`, `visits` and `owners` exit 1: both arms run at the caller's width of 6, the reference computes one check where six are wanted, and the amendment is absent. All eleven Checks exit 0 on a scratch stand-in whose card 357 carries the note this card asks for, and the contract gate accepts that candidate under cards 105, 357 and 466. An earlier form of the stand-in also exited 0 on all eleven in the Codex workspace sandbox; only the strings `owners` looks for in the note have changed since. Fourteen altered stand-ins each turned their named case red: no width in either arm; width for the reference alone; a reference check that inherits the handed value; a reference that computes inside the heartbeat; the shared tick switched off too; another case of card 357's block edited; the digest line not updated; no Amendment heading; card 357 edited elsewhere; the Approval line still pending; and a note without the words, without the word that it supersedes, without card 391 or without the width. Receipts are in `autometta-batch-lanes-447/scratch-smokes/`: `standin466.patch`, `base466.log`, `standin466-checks.log`, `ct466-standin.log`, `mut466.py`, `mut466.log` and `timing466.log`.
- **Residual risk:** The smoke no longer says anything about a fire at the default width, and no Check of this card times one. `owners` pins the new digest, so a later authorised amendment of card 357's block turns it red, and it fails while the Approval line quotes nothing. A burst of load on the shared tick alone can still fail the ratio; run it again alone and record both runs.
- **Preparation receipt:** Harness card. The diagnosis was checked against the code and its logs, the repair timed at width 1 and at the default, base red and stand-in green recorded, mutants run, and callers of the two smokes searched for. Usage recorded by the parent.

## Out of scope

- A cost limit for parallel fires, and any change to the width, the tick or the heartbeat.
- A note on card 391. Its Residual risk calls the cost smoke red on its base for exceeding a 6 second limit. Card 357 had removed that limit at card 391's base, so the reason was wrong when written, but the line is dated evidence that nothing reads. Card 357's amendment records what card 391 changed.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, the figure card 357 gave for the same two smokes; comparable: card 418 measured 2.4M. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE stage-cards/466-cost-smoke-switches-sharing-off.md` and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. The colours describe the base; the candidate must exit 0 on all of them. Record revision, command, exit and the printed result line for each. Missing evidence, a frozen block changed beyond Deliverable 2 or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, jq, yq and Python 3. Everything runs offline in temporary directories and no agent starts. No Check needs the process table or live credentials. The Checks take about ten minutes together on a loaded host.
