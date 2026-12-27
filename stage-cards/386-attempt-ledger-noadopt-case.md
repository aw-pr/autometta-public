# Stage card 386: The attempt ledger's test covers a repo without memory/

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/386-attempt-ledger-noadopt-case
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261130-c2c3
- **Capabilities:** orchestration
- **Path claims:** scripts/attempt-ledger-contract-smoke.sh, stage-cards/207-attempt-ledger.md, scripts/attempt-ledger-noadopt-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 applies one closed amendment to a test. Opus 5.6 checks from the other family that nothing else moved. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at `6c3f0c4b`; findings folded in at `772cdb9d`: the amendment note is given word for word and `owners` checks all of it; scope is judged against the dispatch base and `HEAD`; card 207's prose is qualified by adoption.
- **Cold read:** pending, parent

## Surfacing concern

A subscriber opts in to the fact ledger by having a `memory/` directory. Card 207's first attempt dropped that gate at landing, so a landing would have created `memory/facts.jsonl` in a repo that never adopted it. The gate was restored in `2be9a0ce`, but every fixture in card 207's frozen test creates `memory/`, so the test still passes without the gate.

The code is right at `d640c2e4`: in a repo without `memory/`, a landing that commits the worker's diff, a landing of an already committed candidate and a FAIL each write no fact. Only the test has the gap.

## Objective

Card 207's frozen test fails if a landing writes a fact into a repo without `memory/`.

## Inputs (read these in your own context)

- `scripts/attempt-ledger-noadopt-contract-smoke.sh` (frozen). Read it first.
- `scripts/attempt-ledger-contract-smoke.sh` and `stage-cards/207-attempt-ledger.md`, its owning card.
- `stage-cards/206-stacked-start.md`: its Amendment sections, for the form of the note.

## Deliverables

1. `scripts/attempt-ledger-contract-smoke.sh`: the amendment below, byte for byte, and nothing else.
   - Insert the text under "Added text" directly before the line `requeue_fixture() {`, followed by one blank line.
   - In the `cases=(...)` line, put `noadopt-diff noadopt-committed` between `land-committed` and `requeue`.
2. `stage-cards/207-attempt-ledger.md`: put the new digest on the `Assertions digest` line. Append `## Amendment, <day> <month> <year>` with the date of the change, a blank line, and the text under "Amendment note" word for word, at the end of the card.

| Card 207's frozen block | Digest |
| --- | --- |
| Before | `sha256:eb6b2de014f3d9d39e0324ede4c1efa3f9063d7a5b9e8875d9e4c8138e9ea52c` |
| After | `sha256:03fc9a40d444e026062045657f78ca48f0f49d3e1e30b6de2cbd3c86c8fb25f8` |

The fifteen existing cases are carried forward unchanged. The amendment only adds.

### Added text

```bash
# A subscriber without memory/ has not adopted the fact ledger. Its landing
# still records tokens, but no fact line in the commit, the checkout or the spool.
noadopt_landing() { # case name [candidate already committed]
  new_repo "$1"; spend_rows; local wt
  git -C "$repo" rm -rq memory; git -C "$repo" commit -q --amend --no-edit
  [[ ! -e "$repo/memory" ]] || fail "($1) the fixture still has memory/"
  if [[ -n "${2:-}" ]]; then
    wt="$( source "$root/scripts/tick.sh"; ensure_run_worktree "$repo" "$stage" dev 2>/dev/null )"
    printf 'candidate\n' >"$wt/candidate.txt"
    git -C "$wt" add candidate.txt; git -C "$wt" commit -qm candidate
    printf '{"overall":"PASS","stage_id":"%s"}\n' "$stage" >"$repo/state/verifiers/$stage.json"
    ( source "$root/scripts/tick.sh"
      settle_verifier_verdict "$repo" "$yaml" "$stage" "state/verifiers/$stage.json" "" pass ) >>"$scratch/settle.log" 2>&1 || true
  else
    settle "{\"overall\":\"PASS\",\"stage_id\":\"$stage\",\"headline\":\"ledger fixture\"}" pass
  fi
  [[ "$(field status)" == completed && "$(field commit)" == "$(git -C "$repo" rev-parse dev)" ]] || fail "($1) the stage did not land"
  lines | jq -se --arg c "$(field commit)" 'map(select(.event == "landed")) | length == 1 and .[0].commit == $c and .[0].total_tokens == 4200000' >/dev/null 2>&1 \
    || fail "($1) the attempt ledger does not hold one landed line with the total"
  [[ -z "$(git -C "$repo" ls-tree -r --name-only dev -- memory)" ]] || fail "($1) the landing commit created memory/ in a repo that has not adopted it"
  [[ ! -e "$repo/memory" ]] || fail "($1) the landing created memory/ in the checkout"
  [[ ! -s "$repo/state/facts-pending.jsonl" ]] || fail "($1) the landing left a fact in state/facts-pending.jsonl"
}

case_noadopt_diff() {
  noadopt_landing noadopt-diff
  git -C "$repo" log -1 --format=%B dev | grep -q '^Autometta-Tokens: 4200000+' || fail "(noadopt-diff) the landing commit lost the token trailer"
}

case_noadopt_committed() { noadopt_landing noadopt-committed committed; }
```

### Amendment note

```text
Card 386 (P-20261130-c2c3) adds two cases to the frozen block. The operator approved it on 22 December 2026 ("Approve non-policy, report after"). A subscriber adopts the fact ledger by having a `memory/` directory, and every fixture in this card's test had one, so the test passed with the opt-in gate removed.

- `noadopt-diff`: a landing that commits the worker's diff in a repo without `memory/` still writes its token trailer and its `landed` line, and creates no `memory/` in the commit or the checkout.
- `noadopt-committed`: a landing of an already committed candidate in such a repo leaves no fact in `state/facts-pending.jsonl`.

Where this card describes the `measured` facts of a landing, in `memory/facts.jsonl` or in the spool, that applies only to a repo that has adopted the ledger. The fifteen earlier cases are unchanged. Digest before: `sha256:eb6b2de014f3d9d39e0324ede4c1efa3f9063d7a5b9e8875d9e4c8138e9ea52c`. Digest after: `sha256:03fc9a40d444e026062045657f78ca48f0f49d3e1e30b6de2cbd3c86c8fb25f8`.
```

## Constraints

- No change to `scripts/tick.sh` or `scripts/lib/attempt_ledger.py`.
- Leave the criteria and history of card 207 as they are. Its prose on measured facts and spooling reads as unconditional, and the note says when it applies.

## Checks

- red: bash scripts/attempt-ledger-noadopt-contract-smoke.sh
- green: bash scripts/attempt-ledger-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run both Checks from the checkout root and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The gap is covered (P-20261130-c2c3).** `lands`: card 207's test has passing cases `noadopt-diff` and `noadopt-committed`. Check 2 passes all 17 cases.
2. **The new cases bite.** `bites`: in a copy whose opt-in gate is always open, `noadopt-diff` fails on the created `memory/` and `noadopt-committed` fails on the spooled fact.
3. **The amendment is recorded.** `owners` finds the new digest on the block and on card 207, and the note as given, under a dated heading. The verifier runs `bash scripts/check-contract-test-gate.sh --verify-card stage-cards/207-attempt-ledger.md` and it exits 0.
4. **Scope.** The verifier compares the working tree, new files included, with two revisions. The recorded dispatch base (`dispatch_base_tip` in the stage record) shows everything the stage changed, including work a fix round committed during the attempt. The run worktree's `HEAD` shows what is still uncommitted. Only claimed paths changed, and the diff of card 207's test against the dispatch base holds Deliverable 1 alone. If a rebase moved `HEAD` past that base, files from the landed head are not this stage's.

The listed cases are the whole of these criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/attempt-ledger-noadopt-contract-smoke.sh`
- **Assertions digest:** `sha256:69034c0b6608a32426068e56d99b2214ad3d57588f30fcb8fe6bd6276a0bf3f3`
- **Oracle proof:** At `d640c2e4` Check 1 exits 1. First failure, `lands: card 207's test has no passing case noadopt-diff (exit 2): unknown case noadopt-diff`. `bites` fails for the same missing case and `owners` on the old digest. All three cases pass with the amendment applied to a disposable copy, on the host and in the Codex sandbox, where card 207's amended test also passes all 17 cases. Thirteen altered copies each turned their named case red. The two gates in `scripts/tick.sh` were also removed one at a time: each turned only its own new case red. Author scratch, not committed: `mut386.py`, `mut386.log`, `failspool.sh`.
- **Residual risk:** The new cases pass on today's `scripts/tick.sh`, because the defect they guard against is already fixed. A FAIL without `memory/` was probed by hand and has no frozen case. `owners` pins card 207's digest and amendment note as they stand after this card, so a later amendment of card 207 must amend this test too.
- **Preparation receipt:** Harness card. Seats checked, both landing paths and the FAIL spool probed, base red, amended test green and mutants recorded. Usage recorded by the parent.

## Out of scope

The fact ledger's own rules, and any other gap in card 207's test.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 20 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker/verifier pair, for one supplied insertion and one card note. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks both digests and the diff independently. Missing evidence, or a change to either test beyond Deliverable 1, fails acceptance.

## Family-specific notes

Bash, Git, jq, yq and Python 3. Subscribers and homes are disposable. No network or live credentials.
