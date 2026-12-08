# Stage card 249: Dispatch flags a card that changed after it was queued

## Metadata

- **Authored:** 2026-12-08
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/249-card-digest-at-queue
- **Proposal:** P-20261207-8269
- **Capabilities:** orchestration
- **Depends on:** 248-declared-seat-gaps
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Batch 245 to 254 design (docs/reviews/2026-12-08-batch-245-254-design.md), following the batch 236 to 244 pattern. Sol implements a bounded change to queueing and dispatch; Opus, in the other family, checks the dispatch path and the schema.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol (Codex, medium effort, read-only), pooled read of cards 249, 251 and 252 on 8 December 2026. 249 READY; 251 and 252 NOT READY on verdict sealing (the completion receipt seals the artefact's bytes before routing), the SDK reminder that overall FAIL needs a FAIL criterion, and card 234's prompt structure. All folded in before queueing.

## Surfacing concern

On 7 December a peer session revised queued emergence-lab card 205 on `dev` after `add-stage`, adding an oracle case and changing the oracle digest. The stage record held no card or oracle digest, so dispatch silently used the revised card. That edit was wanted, but nothing would have noticed an unwanted one. The operator approved P-20261207-8269 on 8 December: "record card and oracle digests at add-stage and flag a difference at dispatch". The design adds: "without holding the stage". A requeue re-brief and a referee amendment also edit a card after queueing. They are flagged too, once per revision, as a notice the operator can read; they are not refused.

## Objective

`add-stage` records the card's sha256 and its declared assertions digest on the stage record. Every worker dispatch through `spawn-worker.sh` compares them with the card as it is now. A difference produces one log line, and one lifecycle notice per distinct revision. The dispatch outcome is unchanged.

## Inputs (read these in your own context)

- `scripts/add-stage.sh` (`validate_contract_test` 160-177, `fresh_card_test` 134-157, the `yq -i` stage record 316-334)
- `scripts/spawn-worker.sh` (`main`, about 161-215: stage id at ~186, `quota_spawn_permits` at ~204)
- `scripts/lib/lifecycle_events.py` (`emit`, `actionable`), `schemas/state.yaml.json` (stage items are `additionalProperties: false`)
- `scripts/card-digest-at-queue-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `scripts/add-stage.sh`: add `queued_card_sha256` to the new stage record. This is the lower-case hex sha256 of the card file's bytes at queue time, the same form as `fresh_card_test`. Also add `queued_assertions_digest`, the card's declared `sha256:<hex>` Assertions digest, or `null` when Test file is `None`.
2. `schemas/state.yaml.json`: admit both fields on a stage item (string pattern for the hex and the `sha256:` form, `null` allowed for the digest).
3. `scripts/spawn-worker.sh` `main`: for the worker role only, after the stage id is known and before quota admission (so a refused dispatch still reports), read the stage record. If it carries `queued_card_sha256` and the card's current sha256 or declared assertions digest differs:
   - Print one stderr line containing `card changed since queue`, the stage id, and the first 12 hex characters of the old and new value of each field that changed (`null` for a null digest).
   - Emit one lifecycle event of kind `card_changed_since_queue` for the stage. Use the new card sha256 as the episode, so the same revision raises it once and each further revision raises its own.
   - Do not change the stage record, its status, or the rest of the dispatch.

   A record without `queued_card_sha256` (queued before this card) is not compared.
4. `scripts/lib/lifecycle_events.py`: register the kind so the notice is delivered to the repo's chats as an informational lifecycle notice, not a wake action.

## Constraints

Path claims: `scripts/add-stage.sh`, `scripts/spawn-worker.sh`, `scripts/lib/lifecycle_events.py`, `schemas/state.yaml.json`.

- No hold, refusal, halt or status change follows from a difference. Fixer and referee dispatches are not compared.
- The tick (`scripts/tick.sh`) is not edited; it reaches the check through `spawn_worker_for_stage`.
- Card 248 edits `add-stage.sh` (`fresh_card_test`) before this card. Keep its GAP handling.
- Baseline: 14 frozen contracts are red on the preparation base and excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). `ready-siblings-contract-smoke.sh`, `budget-fail-closed-smoke.sh`, `landing-dispatch-smoke.sh` and `retry-after-reap-smoke.sh` drive `add-stage.sh` or dispatch. Their first failures must not change.

## Checks

- red: bash scripts/card-digest-at-queue-contract-smoke.sh
- green: bash scripts/gate-smoke.sh
- green: bash scripts/auto-retry-smoke.sh
- green: bash scripts/codex-card-quota-smoke.sh
- green: bash scripts/effort-flags-smoke.sh
- green: bash scripts/serial-claims-contract-smoke.sh
- red/green after 248-declared-seat-gaps: bash scripts/declared-seat-gaps-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's seven cases are the whole of its coverage. They run the real `add-stage.sh` and `spawn-worker.sh` against a disposable subscriber with an isolated home and live quota reads off. Spawn stops at quota admission, which every spawn case checks as reachability.
   - `queue_records` and `queue_records_no_test`: both fields are recorded, with a null digest when Test file is `None`.
   - `unchanged_quiet`: no line and no notice for an unchanged card.
   - `changed_flags`: one line names the stage and the old and new card digests, and the exit code is the same as for an unchanged card. The stage stays pending and its queue-time digest is kept. One notice is raised, the same revision raises no second notice, and a further revision raises a second.
   - `assertions_changed`: the line names the old and new assertions digests.
   - `legacy_record`: a record without the fields is not flagged.
   - `schema`: the schema names both fields.
2. The green Checks are dispatch, schema and add-stage regressions. The qualified row guards card 248 once it lands.
3. The independent verifier confirms from the diff that `tick.sh` is untouched and that fixer and referee dispatches are not compared, and checks that the new kind is informational in `lifecycle_events.py`. These are the complete prose cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/card-digest-at-queue-contract-smoke.sh`
- **Assertions digest:** `sha256:ba690d979d8ed3c11a890bb27868640aaf95a8dcc45756877065d2dd75cb0203`
- **Oracle proof:** On dev `1959374`, each case run alone:
  - `queue_records` exits 1 at "queued_card_sha256 None != sha256 of the card".
  - `queue_records_no_test` exits 1 at "card sha not recorded".
  - `changed_flags` and `assertions_changed` exit 1 at "expected one 'card changed since queue' line". Their output shows `worker 10-fixture (codex) not started: Codex quota reading unavailable`, so the real spawn-worker reached quota admission.
  - `schema` exits 1 at "does not admit the two queue-time digest fields".
  - `unchanged_quiet` and `legacy_record` pass, as regression guards should.

  No positive control was built.

## Out of scope

Holding or refusing a changed card, comparing the frozen test file's own block (the contract gate does that), and changing how requeue or the referee edit cards.

## Budget

- **Preparation allowance:** 2.5M cache-inclusive tokens (design planning figure), including a share of the pooled cold read.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 35 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline. The oracle never launches an agent: with no quota reading in its isolated home, spawn-worker stops at admission with exit 4.
