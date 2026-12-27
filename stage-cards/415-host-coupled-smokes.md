# Stage card 415: Four regression smokes stop reading the caller's quota and credential references

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/415-host-coupled-smokes
- **Source:** Weekly backlog, 23 December 2026. Approved on 22 December 2026 in the operator's words, "Approve non-policy, report after (Recommended)".
- **Proposal:** P-20261211-cccc
- **Capabilities:** orchestration
- **Path claims:** scripts/effort-flags-smoke.sh, scripts/state-writable-smoke.sh, scripts/local-route-smoke.sh, scripts/verifier-route-matrix-smoke.sh, scripts/host-coupled-smokes-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 2
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium for a few fixture lines in four smokes. Opus 5.6 independently checks that no assertion was lost and no quota gate was switched off to get there.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `4fa6693f`. Findings folded in at the commit titled `card(415): fold in the cold read`.

## Surfacing concern

Four regression smokes start real spawn scripts, which read the caller's quota snapshot and credential references. `autometta card-test` gives a Check a fresh home with neither, so the smokes are red there and green from a plain seat, and a card cannot list them. The same smokes also go red on the operator's own seat whenever the Codex window is used up. At `7c1cc006`:

- `scripts/effort-flags-smoke.sh`, `scripts/state-writable-smoke.sh` and `scripts/local-route-smoke.sh` start a Codex worker that is refused with `Codex quota reading unavailable`. Card 292 gave the first two a private controller home and left their quota to its own test harness.
- `scripts/verifier-route-matrix-smoke.sh` needs a Claude subscription reference to be declared. Without the operator's own reference file no credential pair is resolved, so the route guard has nothing to refuse and the smoke reads `sdk (manifest)`.

## Objective

The four smokes give the same result whatever quota reading and credential references their caller has.

## Inputs (read these in your own context)

- `scripts/host-coupled-smokes-contract-smoke.sh` (frozen). Read it first.
- The four smokes in Path claims.
- `scripts/claude-chrome-smoke.sh`: the private quota snapshot that card 292 gave it. Follow it.
- `op-refs.sh`: how `AUTOMETTA_LOCAL_REFS` is chosen before the operator's own file.

## Deliverables

1. `scripts/effort-flags-smoke.sh`: before the first spawn, a private `AI_QUOTA_DIR` under the smoke's existing temporary tree with a current low-use snapshot for `claude` and `codex`, and `AUTOMETTA_CODEX_LIVE_READ=0` and `AUTOMETTA_CLAUDE_LIVE_READ=0`, all exported.
2. `scripts/state-writable-smoke.sh`: the same.
3. `scripts/local-route-smoke.sh`: the same.
4. `scripts/verifier-route-matrix-smoke.sh`: a fixture reference file under its existing temporary directory that declares a made-up Claude subscription reference, named by an exported `AUTOMETTA_LOCAL_REFS` before the first transport probe.

## Constraints

- Admission runs as normal. No smoke gains a quota, pace or reserve override. The `AUTOMETTA_IGNORE_RESERVE=1` already in `capture_dispatch` in `scripts/effort-flags-smoke.sh`, the helper for single dispatches, stays there and nowhere else.
- Snapshot times are relative to the run, never a fixed date.
- The four smokes only gain lines. Every existing assertion, stub and `AUTOMETTA-CONTRACT-NONE` line stays. The frozen block in `scripts/effort-flags-smoke.sh` belongs to card 101 and does not change; card 301's test pins its digest.
- Everything a smoke adds lies in the temporary tree its existing EXIT trap removes.
- No change to the spawn scripts, the quota reader, the route guard, `op-refs.sh` or `scripts/card-test.sh`.

## Checks

- red: bash scripts/host-coupled-smokes-contract-smoke.sh
- red: bash scripts/effort-flags-smoke.sh
- red: bash scripts/state-writable-smoke.sh
- red: bash scripts/local-route-smoke.sh
- red: bash scripts/verifier-route-matrix-smoke.sh
- green: bash scripts/smoke-isolation-contract-smoke.sh
- green: bash scripts/smokes-isolate-controller-home-contract-smoke.sh static
- green: bash scripts/owner-digest-preflight-contract-smoke.sh owner
- green: bash scripts/host-coupled-smokes-contract-smoke.sh override

## Acceptance criteria

The worker and the verifier run all nine Checks from the checkout root, one at a time. Each exits 0 after the change. Checks 2 to 5 are red in card-test's fresh home, which is the defect; on a seat with a current quota reading and the operator's references they may already be green.

1. **The caller's state does not decide the result (P-20261211-cccc).** Check 1. `fresh`: all four smokes exit 0 in the environment card-test gives, with an empty quota directory and no reference file. `exhausted`: the three quota smokes exit 0 while the caller's snapshots read 100% used. `refs`: the route matrix exits 0 while the caller's reference file holds the unfilled placeholder.
2. **Nothing was given up for it.** Check 1 also requires that each smoke prints the same PASS lines as at the base, that it calls `spawn-worker.sh`, and that no spawn sees the caller's quota directory, a live read or a new gate override. The unchanged PASS lines about the stub's arguments are what show that a worker got past admission. Checks 6 to 9 stay green. A PASS line can outlive a weakened assertion, so the verifier also runs `git diff --numstat <dispatch-base-sha>` over the four smokes, quotes it, requires 0 deleted lines in each, and reads the added lines for anything that redefines a helper or an expected value.
3. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only claimed paths changed. It reads the diff and confirms the Constraints. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/host-coupled-smokes-contract-smoke.sh`
- **Assertions digest:** `sha256:aa550a277ef1a443da67c9462a8bbfe0b9e70c366055651383db7a1cffd27414`
- **Oracle proof:** At `7c1cc006` Check 1 exits 1: `fresh: effort-flags-smoke.sh exits 1: FAIL: codex worker passes -c and model_reasoning_effort=high separately`. `exhausted` fails at the same smoke and `refs` at the route matrix's `a manifest sdk plus subscription resolves to cli (got sdk (manifest))`. `override` is a control and passes on the base. All four cases pass on a disposable stand-in, on the host in 72 seconds and in the Codex sandbox. Sixteen altered stand-ins each turned their named case red: in each quota smoke the caller's directory, a gate override and a live read; the caller's reference file, twice; a dropped assertion; a reserve override; the override at top level, moved to the panel helper and removed (`mut415.log`, `mut415b.log`). Checks 6 to 8 exit 0 on the base and on the stand-in (`reg415.log`). These logs and the stand-in are author scratch, not committed.
- **Residual risk:** The test holds a count and a hash of each smoke's PASS lines, so a later card that adds an assertion to one of the four must amend it. The line about `agent-whoami` is left out because that tool lives outside the repo. Other smokes that read the caller's state were not searched for: the proposal names these four.
- **Preparation receipt:** Harness card. Seats checked, consumers of the four smokes searched for, base red and stand-in green recorded, mutants run, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

Labelling a host-coupled Check in `scripts/card-test.sh`, the other option the proposal gave. Any other smoke.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker/verifier pair, for fixture lines in four smokes. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen block or a change outside Path claims fails acceptance.

## Family-specific notes

Everything runs offline against stub agents. Check 1 takes about a minute. No Check needs the process table or live credentials.

## PROPOSED-AMENDMENT (not applied; needs the operator)

Recorded 2026-12-23T17:31Z by the attending orchestration chat (yolo log 20261223T1424Z-autometta-batch, entry 25). Nothing in this card changes.

Attempt 1 passed all nine Checks and the named oracle, and the required contract check refused the tree on one line: `scripts/verifier-route-matrix-smoke.sh` carries `AUTOMETTA-CONTRACT-NONE`, while `stage-cards/99-the-verifier-reaches-the-subscription.md` names that smoke as its Test file with a prose Assertions digest. Under the opt-out grammar of card 267 a prose value contradicts the marker, and the gate applies that rule to every changed file. Deliverable 4 requires a change to that smoke and the Constraints keep the marker, so no tree that meets this card passes the gate. The fixer disputed the failure and the referee upheld the dispute and parked it (`state/uat/415-host-coupled-smokes/referee/1/ruling.json`).

Proposed, outside this card: correct the Assertions digest line of card 99 on `dev` to read `None (the smoke was never frozen; it carries the opt-out marker)`, with its prose kept on a line of its own, as in `state/uat/415-host-coupled-smokes/referee/1/proof/card-99-correction.diff`. Cards 97 and 32 have the same standing contradiction (`proof/standing-contradictions.tsv`) and could take the same correction. Then requeue this stage with a re-brief that applies the pinned attempt, `wip/415-host-coupled-smokes-attempt-1` at `2845a4b9c74097a781f4e18b38fcab1c0e857061`, as a patch.

Not proposed: dropping Deliverable 4, or changing the gate.

## Recovery log

- Attempt 1, dispatched 2026-12-23T17:02:39Z from `86623547cc3809f8d5c224c8041301530ddd5172`. The GPT-6.2 Sol worker returned `partial`: all nine Checks exited 0 and the named oracle passed at its recorded digest, and the required contract check refused the tree on one line, because `scripts/verifier-route-matrix-smoke.sh` carries `AUTOMETTA-CONTRACT-NONE` while `stage-cards/99-the-verifier-reaches-the-subscription.md` declared a prose Assertions digest for it. No verifier judged the candidate. The tick preserved the work on `wip/415-host-coupled-smokes-attempt-1` at `2845a4b9c74097a781f4e18b38fcab1c0e857061`. Its fix loop ran one fixer round, which disputed the failure, and the referee upheld the dispute and parked one question for the operator (`state/uat/415-host-coupled-smokes/referee/1/ruling.json`). The operator answered yes on 24 December, and commit `50a58a77` on `dev` corrects that line on cards 99, 97 and 32 to read `None`. The fault was the card set's, not the candidate's. Evidence of attempt 1 is under `state/uat/415-host-coupled-smokes/attempt-1/`. Next attempt is 2 of 10; one fixer round is already used.

Re-brief for attempt 2.

The PROPOSED-AMENDMENT section above is settled by commit `50a58a77` and asks nothing more of this attempt. Nothing else in this card has changed: the Objective, Deliverables, Constraints, Checks, Acceptance criteria and the frozen test are as attempt 1 had them.

Start from the preserved work. It is four files of added lines, and it still applies to this dispatch base without a conflict: `git diff 86623547cc3809f8d5c224c8041301530ddd5172 2845a4b9c74097a781f4e18b38fcab1c0e857061 -- scripts/effort-flags-smoke.sh scripts/state-writable-smoke.sh scripts/local-route-smoke.sh scripts/verifier-route-matrix-smoke.sh | git apply`. Keep this card, cards 99, 97 and 32 and the frozen test as the dispatch base has them. The base has moved by more than twenty landed stages since attempt 1, several of which changed other smokes, so read each of the four files after applying and confirm that the added lines still sit before the first spawn or transport probe and inside the tree the existing EXIT trap removes. Change the preserved lines only where the moved base requires it, and say in the envelope what changed and why.

Run all nine Checks again, one at a time, from the checkout root, and report each command, exit status and printed result line. Then run the required contract check and report its output. On a rehearsal of the unchanged preserved work on `50a58a77` it passed, and it still refused the same work on the uncorrected cards; both outputs are in `state/uat/415-host-coupled-smokes/attempt-1/` as `rehearsal-gate-corrected.log` and `rehearsal-gate-control.log`. A rehearsal is not a verdict.

The independent verifier judges every criterion afresh. No earlier verdict on the criteria exists to stand on.
