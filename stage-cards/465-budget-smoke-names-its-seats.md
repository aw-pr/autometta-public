# Stage card 465: Card 167's smoke names the seats its healthy repos dispatch

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/465-budget-smoke-names-its-seats
- **Source:** Backlog after the 24 December cutover. The operator chose this scope on 24 December 2026, "Owed work + 1ac0".
- **Approval:** the operator, in the carding chat at 2026-12-25T01:34Z, "yep go with the recomendatons theh lets call it a day"
- **Capabilities:** testing
- **Path claims:** scripts/budget-fail-closed-smoke.sh, stage-cards/167-budget-reads-fail-closed.md, scripts/budget-smoke-names-its-seats-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium effort for two given lines and one note. Opus 5.6 independently compares the diff with this card. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

`scripts/budget-fail-closed-smoke.sh` is card 167's frozen test and it is red. Card 236 (`b3aa7424`) added a dispatch preflight, `worker_admission_routes_ok` in `scripts/tick.sh`, that reads the Worker and Verifier lines of the stage card. The smoke's fixture card is one heading line, so the tick logs `dispatch deferred: 01-work worker route preflight could not identify the family from the card` and the smoke fails at `(h2) the healthy repo after the unreadable budgets was not dispatched`. The smoke passes at the parent of card 236 (`656a6bcc`) and fails from `b3aa7424` to `f0ee1f6e`.

While it is red the smoke proves nothing after that line: no later fleet case, budget function case, errexit probe or state render case has run since. Cards 390, 391 and 400 record it as red on their bases and leave it out of their Checks.

## Objective

Card 167's smoke passes again with every assertion it had, its healthy repos admitted by the real preflight under routes the smoke declares, and card 167 records the amendment.

## Inputs (read these in your own context)

- `scripts/budget-smoke-names-its-seats-contract-smoke.sh` (frozen). Read it first.
- `scripts/budget-fail-closed-smoke.sh`, `new_repo` and the lines before the frozen block.
- `scripts/tick.sh`, `worker_admission_routes_ok`, and `scripts/auth-route.sh`, its resolution order, both read only.
- `stage-cards/167-budget-reads-fail-closed.md`

## Deliverables

This card authorises one amendment to card 167's frozen block, one line of a fixture, and nothing else in that block moves. The digest is exact, so copy the text exactly.

| Owning card | Smoke | Part | Digest before | Digest after |
| --- | --- | --- | --- | --- |
| `stage-cards/167-budget-reads-fail-closed.md` | `scripts/budget-fail-closed-smoke.sh` | the fixture card written by `new_repo` | `sha256:e2806e4639dd2ba564242bcebf9cb1940be9fb3e45429c33d28af9d9859979dd` | `sha256:1834d9ceeb6eb5ca494f0752f8fe09c72d7718f1d89c7b9b3ebd07ade7727605` |

1. `scripts/budget-fail-closed-smoke.sh`, in `new_repo`: the line `printf '# stage 01-work\n' > stage-cards/01-work.md` becomes, keeping its four leading spaces:

   ```sh
   printf '# stage 01-work\n\n- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>\n' > stage-cards/01-work.md
   ```

   Old expectation: a healthy repo is dispatched from a card that names nobody. New expectation: it is dispatched from a card that names a Codex worker and a Claude verifier. Every case still proves what it did. `h2`: an unreadable budget refuses dispatch on both fires, is left as found and is named, each budget function refuses, and a healthy repo after them is dispatched. `l2`: a failing subscriber does not stop the next. `errexit`: a failing step stops that repo's fire. `l3`: a failed or empty render never replaces `state.yaml`. No assertion, condition or message changes.
2. The same smoke, outside the block: after `export AUTOMETTA_NOTIFY=0` add these two lines, so the preflight judges the routes the smoke declares and not the caller's. They cover every variable `scripts/auth-route.sh` takes a route from; a role-specific one wins over the family-wide one.

   ```sh
   export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription
   unset AUTOMETTA_CODEX_MODE_WORKER AUTOMETTA_CODEX_MODE_VERIFIER AUTOMETTA_CLAUDE_MODE_WORKER AUTOMETTA_CLAUDE_MODE_VERIFIER
   ```
3. `stage-cards/167-budget-reads-fail-closed.md`: the `Assertions digest` line takes the digest after. At the end append a blank line, `## Amendment, <day> <month> <year>` with the date of the change, a blank line and a note. The note names card 465, the words on this card's Approval line in full, the smoke, card 236 as the change that turned it red, why the line moved, what the cases still prove, and both digests. It ends the card.

## Constraints

- The preflight in `scripts/tick.sh` is not relaxed, bypassed or stubbed, and no product script changes. The smoke does not replace `auth.sh`: the card lines alone make it pass in a clean environment, and the real preflight then runs.
- No other line of the smoke or of card 167 changes.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/budget-smoke-names-its-seats-contract-smoke.sh passes
- red: bash scripts/budget-smoke-names-its-seats-contract-smoke.sh declared
- green: bash scripts/budget-smoke-names-its-seats-contract-smoke.sh gate
- red: bash scripts/budget-smoke-names-its-seats-contract-smoke.sh owners
- red: bash scripts/budget-fail-closed-smoke.sh

## Acceptance criteria

The worker and the verifier run all five Checks from the checkout root, one at a time. Each exits 0 after the change.

1. **The smoke passes.** Checks 1 and 5.
2. **The preflight is exercised, on declared routes.** Check 2, `declared`: the real `auth.sh` and resolver admit the Codex worker and the Claude verifier under `subscription` while the caller holds an invalid mode in all six route variables, and none of those values reaches the preflight.
3. **The gate still holds.** Check 3, `gate`: on a copy whose fixture card declares both seats, a preflight that refuses only the verifier is asked about it, and the smoke fails because the healthy repo is not dispatched. The verifier reads that `git diff <dispatch-base-sha> -- scripts/tick.sh` is empty.
4. **Only the line moved, and it is recorded.** Check 4, `owners`: putting the old line back gives the old digest, card 167 declares the new one, ends with a dated note that quotes the approval, and is otherwise unchanged. The verifier compares the whole diff of the smoke with Deliverables 1 and 2, reads the note against Deliverable 3, and runs `bash scripts/check-contract-test-gate.sh --verify-card stage-cards/167-budget-reads-fail-closed.md --base <dispatch-base-sha>`, which exits 0.
5. **Scope.** The verifier reads the working tree against the recorded dispatch base: `git diff <dispatch-base-sha>` for the content of every change, and `git status --short` for new files, which it opens and reads. Only the smoke and card 167 changed, apart from the harness's own records. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/budget-smoke-names-its-seats-contract-smoke.sh`
- **Assertions digest:** `sha256:3a910d385600628da448e952ddae2facc2dde6dbce97107c185454a9d339c618`
- **Oracle proof:** At `f0ee1f6e` `passes`, `declared` and Check 5 exit 1 at card 167's `(h2) the healthy repo after the unreadable budgets was not dispatched`, and `owners` at `is not amended as card 465 lists`. `gate` is a control and passes there. All four cases pass on a scratch stand-in whose copy of this card had placeholder words on the Approval line, and the contract gate accepts that candidate under card 167 and under this card. With Deliverable 1 alone the smoke already passes in a clean environment with the real `auth.sh`, so no stub for it is asked. Eighteen altered stand-ins each turned their named case red: no Worker line; no Verifier line; no declared routes; only Codex declared; only the family-wide modes exported; each of the four role-specific variables left in place; `auth.sh` stubbed in the harness; the preflight ignored by the tick; the preflight skipping the verifier alone; another assertion weakened; no note; the old digest line; edited history; no quoted approval; and a note that omits card 236. The logs are author scratch, not committed.
- **Residual risk:** `owners` pins the new digest, so a later authorised amendment of card 167's block turns it red. It fails while the Approval line quotes nothing. The preflight still sources the reference-name file of its home; in `subscription` mode it looks nothing up. `declared` proves the routes with an invalid mode and never selects `api`; a manifest cannot reach the fixture repo, which the smoke builds itself.
- **Preparation receipt:** Harness card. The diagnosis was checked against the code, the fixture tried with its first edit alone, base red and stand-in green recorded, mutants run, and the old digest searched for in the whole tree. Usage recorded by the parent.

## Out of scope

- A note on cards 390, 391 and 400. Each says this smoke was red on its own base, which was true there, so none needs one; card 167's amendment records the cause.
- The preflight itself, and card 236's own test.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker/verifier pair, below the 2.4M measured for card 418, which wrote a new reader. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE stage-cards/465-budget-smoke-names-its-seats.md` and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. The colours describe the base; the candidate must exit 0 on all of them. Record revision, command, exit and the printed result line for each. Missing evidence, a frozen block changed beyond the table or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, jq, yq and Python 3. Everything runs offline in temporary directories and no agent starts. No Check needs the process table or live credentials.
