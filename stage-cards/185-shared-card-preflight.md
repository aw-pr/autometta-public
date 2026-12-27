# Stage card 185: Run the same cheap card checks at review and queue insertion

## Metadata

- **Authored:** 2026-11-25
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Verifier:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/185-shared-card-preflight
- **Proposal:** P-20261125-f01a
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 3
- **Dispatch:** serial
- **Depends on:** 184-preparation-receipts
- **Pairing rationale:** Sonnet implements the shared validation. Sol verifies the historical contradictions and legacy admissions.
- **Open decisions:** none
- **Cold read:** Claude Sonnet reviewed the four cards and frozen fixtures together. Its material findings are incorporated in the criteria. Review used 48,965 cache-inclusive tokens.

## Surfacing concern

Strict lint accepted the original Promo Flow 71 screenshot instruction and the mixed Gate and Depends on fixture. Queue insertion refused the latter. A second full rehearsal missed both.

## Objective

Make a bounded worker attempt the default once the inexpensive admission checks pass.

## Inputs

- `scripts/card-lint.sh`
- `scripts/add-stage.sh`
- `templates/stage-card.md`
- `templates/verifier-prompt.md`
- `skills/autometta-card-review/SKILL.md`
- `skills/autometta-oracle/SKILL.md`
- `skills/autometta-run-design/SKILL.md`

## Deliverables

1. Share the deterministic rules between card lint and insertion. Reject conflicting dependency metadata, absent explicitly named existing regression scripts, a stale named assertion digest and an explicit instruction for the verifier to persist screenshots outside its report. Allow the worker to save evidence and the verifier to inspect it. Limit path matching to concrete command inputs. Treat an exact path in this card’s numbered Deliverables or a named prerequisite’s numbered Deliverables as declared new. Handle those files according to when they become available.
2. Preserve the lightweight legacy fixture and no-oracle card formats supported at admission. Keep the existing full authoring lint for full cards, plus static preflight checks. Apply relevant shared checks before queue mutation. Retain idempotent admission and a useful diagnosis. Advisory findings such as a symbol named in prose should stay advisory.
3. Align the three skills and card template. Default to the core red-on-base oracle, seat and evidence ownership, cheap claims and input checks, boundaries and headroom. Cold reads may be pooled or omitted for routine work, with the reason recorded. Require a named risk for a reference build or repeated whole-suite baseline. Reuse evidence from unchanged inputs, command, environment and seat. At the existing 10% or 15-minute checkpoint choose dispatch, reduce scope or justify specific extra proof. Cross-family verification on the candidate remains mandatory for this workflow.

## Acceptance criteria

1. Both seats run the frozen shared preflight smoke and `bash scripts/card-lint-smoke.sh`. The same bad card fails each normal entry point with the specific same rule, and the valid worker-saves/verifier-inspects card is admitted. Refusal preserves the queue bytes.
2. The verifier also probes a stale well-formed digest, an input promised by a queued prerequisite, duplicate admission and a legacy minimal card. The insertion boundary verifies the named frozen bytes without executing acceptance commands. Queue prerequisites wait for landed evidence as before.
3. The verifier checks the three skills and stage-card template agree on the light default, conditional extra checks, reuse and independent acceptance. Run `bash scripts/dependency-graph-smoke.sh dispatch` to prove compatibility.

Both seats run `bash scripts/shared-preflight-contract-smoke.sh` from the candidate checkout. The verifier records commands and observations for every criterion. Use disposable fixtures. The initial frozen positive path is intentionally left to the worker and independent verifier.

The baseline graph regression passed all 15 tests using the existing JupyterLab interpreter with jsonschema. In a seat where the default Python lacks that package, use `PATH="$(brew --prefix jupyterlab)/libexec/bin:$PATH" bash scripts/dependency-graph-smoke.sh` or an equivalent local interpreter. No dependency installation is required on this host.

## Constraints

Keep the frozen block intact. Preserve historical cards, role boundaries, subscription routes and existing caps. Paths in committed material are repo-relative.

## Contract test

- **Test file:** `scripts/shared-preflight-contract-smoke.sh`
- **Assertions digest:** `sha256:e81ab41e821802e49e38c5dfd397d8d764b7b60348bd12ea5c1ad1995a7c0ebd`
- **Oracle proof:** On 32df27e the good control lints and queues. Strict lint then accepts mixed Gate and Depends on. The original screenshot direction was separately reproduced. Full positive replay is owed by both seats.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 3M cache-inclusive tokens for one worker and verifier. Four first attempts total 12M, with 12M pooled for diagnosed retries. Recent harness pairs typically used around 2.5M. Track preparation and attendance separately.

## Dispatch envelope

Worker writes `state/envelopes/185-shared-card-preflight.json`. Verifier writes `state/verifiers/185-shared-card-preflight.json`.

## Recovery log

Attempt 1 started at 20:46:49 UTC on 25 November 2026 from `862e4a41`. The worker reported PASS. The independent verifier failed C1, C2 and C3. The tick preserved the six changed files at `wip/185-shared-card-preflight-attempt-1`, commit `dcffd5df7381956b1f03d658fb46758feca638cf`. The verified archive at `state/uat/185-shared-card-preflight/attempt-1/` contains the card, frozen test, worker envelope, verifier report and both logs. The worker used 1,175,824 and the verifier 873,836 cache-inclusive tokens. Attempt 2 has the same acceptance criteria, digest and pairing. Its re-brief is the commit introducing this entry.

## Re-brief for attempt 2

Start by restoring only the six implementation and guidance files from the preserved commit into the fresh worktree. Obtain their exact names with `git diff-tree --no-commit-id --name-only -r dcffd5df`. Keep this card and every frozen block from the dispatch base. The archived verifier report contains the independent observations for all three criteria.

1. Check the entire historical C11 criterion from Promo Flow 71 at `8460e893`: the verifier opens the page, then “It saves screenshots under” the stage UAT directory. Compare that with “The verifier inspects the evidence after the worker saves screenshots”. Determine who performs the write across clauses and within the criterion. Preserve worker-owned writes, independent visual inspection and verifier report writes. Keep this distinction in ordinary regression tests.
2. Parse exact backticked file paths in numbered deliverables, including prose such as “Create” before the path. Cover both the current card and its named queued prerequisite. The consumer may queue ahead of the landing. A missing, explicitly existing regression script still requires a diagnostic even if its basename contains the card ID. Honour the narrow legacy no-oracle convention covered by the card-lint smoke. A general card-ID substring exemption is too broad.
3. Reuse the full static named-contract validator in strict lint and at insertion, including presence, valid markers, card ownership and the computed digest. Apply the same specific finding before queue mutation. Retain no-oracle compatibility and idempotence. Inspect files as data. Acceptance commands execute only in their assigned seats.
4. Audit the frontmatter descriptions, main instructions, completion checklists and template together. Align how they describe conditional cold reads, full reference builds, baseline reuse and the 10% or 15-minute checkpoint. Report the reason for any extra preparation. The independent verifier still checks the candidate.
5. Replay every failed observation from the archived report at both public entry points using disposable fixtures. Check the two existing passing smokes and the dependency graph regression using the interpreter named above. The independent verifier checks all three criteria again before landing.


## Recovery log for attempt 2

Dispatched at 21:04:01 UTC on 25 November 2026 from `18464a12`. The worker reported PASS. The verifier failed C1 to C3 at 21:15:24. Its successful replays include the original historical C11, worker-owned evidence, stale and wrongly owned oracles, idempotent insertion and a simple promised prerequisite deliverable. Two full pairs have now run. Attempt 2 used 2,504,339 cache-inclusive tokens. The tick retained `wip/185-shared-card-preflight-attempt-2` at `511189cb8df421b8a9dc9561d17665dff7f25ded`. The report, envelope, logs, freeze and card are archived and checksummed in `state/uat/185-shared-card-preflight/attempt-2/`. The next attempt is the third and final one.

## Re-brief for attempt 3

Restore the changed implementation and guidance files from attempt 2 into the fresh checkout. Use the diff from its parent to list those paths. Preserve this re-brief and the current freeze. Read both archived verifier reports. Use the matrix below and retain the previous positive controls. Add ordinary regression coverage in the worker deliverables for these actual cases. The verifier checks all three criteria through both public entry points.

1. Distinguish the actor, polarity and direct object when checking evidence ownership. Permit a verifier to write its JSON report describing screenshots, to inspect worker captures, and to be explicitly prohibited from saving screenshots outside its report. Continue to refuse a verifier instructed to save screenshots outside the report, including the historical two-sentence wording. Keep the rule scoped to actual acceptance instructions.
2. Parse literal acceptance command arguments without executing them. Cover direct relative invocation, quoted paths and interpreter invocations. Limit existence checks to concrete scripts, and recognise exact backticked paths throughout a numbered deliverable, including after longer prose and in later spans. Preserve the legacy controls and the time distinction for a prerequisite's promised file. Cover current and prerequisite cards.
3. Share the canonical static rules for a single complete, correctly owned frozen block and digest. Structural validity, named-path existence, marker ownership and declared bytes must agree at strict lint and insertion, with a diagnostic and identical queue bytes on refusal. Keep this check local to the named card. Run the existing named-contract, legacy-template and graph cases from both reports.
4. Read the three skills and template as an author would, including their frontmatter and checklists. State the distinction between the core red-on-base check and optional extra whole-suite work consistently. Missing evidence for an expensive suite calls for a named risk or candidate verification; it does not automatically require a whole-suite rerun. Preserve the checkpoint, seat evidence and independent final verification.

## Final disposition

Attempt 3 started at 21:21:09 UTC on 25 November 2026. The worker reported PASS. Independent verification failed C1, C2 and C3 at 21:33:37. The two smokes and the graph regression passed, but evidence ownership and script references still produced incorrect decisions, canonical contract-declaration checks disagreed and the template still contradicted the oracle guidance. The tick preserved 628bbe9261eccca0c1c001ddfa1027c6275df3b2 on wip/185-shared-card-preflight-attempt-3. All three attempt archives are under state/uat/185-shared-card-preflight/. The last pair used 1,930,709 cache-inclusive tokens and the three pairs used 6,484,708. The stage is parked at its three-attempt cap. Dependants 186 and 187 remain blocked. Follow-up proposal P-20261125-f756 goes to the weekly review.

Superseded on 26 November 2026 by `191-one-card-check-at-lint-and-queue` under the operator-approved P-20261125-f756: a declared evidence-capture line and one shared contract check replace prose matching. Its frozen `scripts/shared-preflight-contract-smoke.sh` is left untouched and stays red by design.

## Retired contract test, 24 December 2026

This card was parked after three failed attempts and never landed. Its last attempt is preserved at `628bbe9261eccca0c1c001ddfa1027c6275df3b2` on `refs/heads/wip/185-shared-card-preflight-attempt-3` in the operator's main checkout. The smoke passed on that attempt and independent verification failed. `191-one-card-check-at-lint-and-queue` superseded this card and never landed either.

The operator rejected P-20261125-f01a and P-20261125-f756 on 3 December 2026. The operator approved retiring both smokes on 24 December 2026 at 22:28 UTC: "accept your recomedations". Card 461 deleted `scripts/shared-preflight-contract-smoke.sh`.

`222-card-test` replays a card's Checks and runs the contract gate before a card is queued. `225-card-lint-gaps` makes strict lint refuse a card with both Gate and Depends on. The Test file and digest above describe the test as it was written.
