# Stage card 218: A fixer round is spent once, and the fixer's reports say what happened

## Metadata

- **Authored:** 2026-12-01
- **Draft credit:** Claude weekly-review drafting team under Claude Opus 5.5.
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/218-fixer-role-follow-ups
- **Proposal:** P-20261130-e614
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Depends on:** 217-fix-loop-follow-ups
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 1 December 2026: this batch runs on the OpenAI subscription in a separate clone of the repo while the Claude session is short, so this is a same-family pairing. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work. GPT-6.1 Sol verifies, because GPT-6.2 Sol verdicts ran 27 FAIL to 1 PASS in this repo (P-20261130-4abc). The cost is a verifier that shares the worker's blind spots; the compensating control is one Claude Opus review of the whole batch diff before the clone's dev is merged into the main checkout.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, independent read-only session on 1 December 2026. The decision table retains the prior dispatch’s archived round and checks that a fresh worker dispatch can use its own first round. The verifier checks the production validator supplies archive-derived data to this policy and enforces its result before updating the stage.

## Surfacing concern

The verifiers of cards 200, 200a and 207 recorded follow-ups that the weekly review of 1 December 2026 clustered under P-20261130-e614, with P-20261130-0b68 and P-20261130-83ae merged into it. The operator approved the cluster that day ("Yes approve those and the policy ones"), with an explicit yes to the policy item, the route past the attempt cap.

1. **A spent fixer round needs dispatch-scoped authorisation.** The first follow-up in `state/verifiers/200a-fix-collect.json` records the gap in round accounting and candidate authorship at the attempt cap. An archived decision must authorise only its own retry. A new dispatch has its own round history.
2. **fix-collect's exit code for a missing envelope depends on the worktree** (second FOLLOW-UP). When the run worktree no longer matches the preserved checkout, `fix-collect` exits 3 "run worktree differs" even when the fixer wrote no envelope, where `MANUAL.md` says exit 1. The callers decide which is right: no chat-side caller reads the code (`skills/`, `docs/` and `bin/autometta` were searched), and the tick reads the collection outcome, which today becomes `refused` (a spent round followed by a `fix` refusal on the dirty worktree) instead of `none` (the `no-envelope` stop). The manual is right: a fixer that wrote no valid envelope is reported as failed first.
3. **A refused card commit leaves the card staged** (third FOLLOW-UP). `pc_record_fixed_round` restores the card bytes when `pc_card_commit` fails, but the `git add` inside it leaves the appended card staged in the primary index. Reproduced with a pre-commit hook that refuses card commits (`c-index`).
4. **P-20261130-0b68**, from `state/verifiers/200-fixer-role.json`: `scripts/card-lint.sh`'s frontier-tier advisory calls a Fixer "the Verifier"; `scripts/spawn-worker.sh` in fixer mode logs "worker effort" and "worker ... not started", so a fixer's quota refusal reads as a worker's (the referee mode does the same); and the template's optional Fixer placeholder, left in a card, is read as an identity (lint today says "choose a Fixer in the Worker family" and `fix` refuses it). The operator chose that lint must flag it. Its fourth item, the outlier-warning smoke's exit code, belongs to card 210 and is not in this card.
5. **P-20261130-83ae**, from `state/verifiers/207-attempt-ledger.json`: for a dispute or a blocked round the `fixer_round` ledger line carries the held commit as its `candidate`; the operator accepted the recommendation that it carries null. And `attempt_ledger.py summarise` exits 1 on one malformed cost row (`{"stage_id":[1]}`), so `scripts/aggregate-dashboard.sh` drops every stage's ledger keys for that repo.

## Objective

A fixer decision arms only the fixer's own work, once: the stage's latest round, never reassessed before, on a commit the fixer authored. Everything else a fixer leaves behind is reported for what it is: a missing envelope is a failure whatever the worktree looks like, a refused card commit leaves the primary index as it was, a held round names no candidate, and one bad cost row costs one row of the summary, not the summary. The lint and the spawn log name the fixer as the fixer.

Definitions this card fixes, so no seat has to infer them:

- **Spent round.** A fixer round whose decision has already been through `reassess`: another verifier episode of the same worker dispatch archived a decision carrying the same `fixer_round`. Match the stage, run and worker start in the archived episode. A full requeue resets the counter for its new worker dispatch. A decision is the same one when its archive is the archive of the episode being checked; re-running `reassess` on the decision of an interrupted reassessment stays legal.
- **Fixer-authored candidate.** The candidate commit's author, as `git show -s --format='%an <%ae>'` prints it, equals the stage's `fixer_identity`.
- **Accepted fixer decision.** A decision with `fixer_round` is accepted only when the round equals the stage's `fixer_round`, is not spent, and its candidate is fixer-authored; every other check is as today. A decision without `fixer_round`, and a referee decision, validate exactly as today. These stay legal and are covered by regressions: consecutive fixer rounds collected and reassessed by a chat or by the tick, a referee `rebrief` followed by the next `fix`, and a repeated `reassess` of the same decision after an interruption.
- **No valid envelope.** As card 200a defines it. Once the caller owns the repair and the fixer has exited, when the envelope inspector returns `missing`, `fix-collect` reports it before any other refusal: exit 1, journal `failed`, the log path printed, `fixer_pid` cleared, the spend accounted, and for the tick the collection outcome `none`. If the run worktree also differs from the preserved checkout, nothing in it is committed, pinned or reset.
- **Held candidate.** For a `dispute`, a `blocked` round and a round with no valid envelope, the `fixer_round` ledger line carries `candidate: null`. On a matching preserved checkout any leftover change is still pinned on `refs/autometta/fixes/<stage-id>/held-<round>` as today. A `fixed` round carries its commit and a `refused` round its refused commit, as today.
- **Malformed cost row.** A JSON object in `state/cost-log.jsonl` whose `stage_id` is not a string, or whose `role`, when present and not null, is not a string, or whose `total_tokens` or `cost_usd_est`, when present and not null, is not a finite non-negative number (a boolean is not a number). `summarise` leaves such a row out of every total, exits 0 as long as the rest can be read, and writes to stderr one line containing the word `malformed`, the number of rows left out and the line number of the first. Lines that are not JSON objects are skipped silently, as today.
- **Optional placeholder.** A Metadata line `Fixer`, `Referee`, `Referee effort`, `Fixer effort` or `Amendment authority` whose value still contains `<<` and `>>`. card-lint reports it as a finding that names the line and tells the author to delete the line or fill it in, and does not read the placeholder as an identity, an effort or an authority (no pairing or authority finding from it).
- **Role label.** In `scripts/spawn-worker.sh`, every log line that begins with `worker` in worker mode begins with `fixer` in fixer mode and `referee` in referee mode. Worker mode prints exactly what it prints today.

## Inputs (read these in your own context)

- `scripts/lib/reassessment.py` (`validate_decision`, `checked_archive`, `archive_episode`, `fixer_round_limit`, `check_referee_decision`)
- `scripts/phat-controller.sh` (`pc_fix_collect_locked`, `pc_record_fixed_round`, `pc_record_fixer_collection`, `pc_card_commit`, `pc_card_append_text`, `pc_reassessment_locked`)
- `scripts/lib/attempt_ledger.py` (`sum_cost_rows`, `summarise`, `json_objects`, `main`)
- `scripts/card-lint.sh` (`lint_card`: the pairing, authority, effort and frontier-tier blocks)
- `scripts/spawn-worker.sh` (`main`, the role branches and its `log_msg` lines)
- `templates/stage-card.md` (Metadata, read only: the optional placeholders)
- `MANUAL.md` (the `fix-collect` row), `docs/dispatch-contract.md` ("Fixer after a verifier FAIL"), `docs/observability.md` (the attempt ledger event table), `docs/dashboard.md` (the attempts summary)
- `scripts/fix-collect-contract-smoke.sh` (card 200a's frozen test; this card's fixture is copied from it)
- `scripts/fixer-role-follow-ups-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/lib/reassessment.py`: factor the round-history and author decision into `fixer_round_refusal(current, history, expected_author, actual_author)`, a side-effect-free policy returning None, spent or author. Its record keys are specified by the synthetic table in the frozen test. The real validator supplies the verified candidate commit author, recorded fixer identity and archive-derived keys, and must enforce every refusal before authorising a state change. `validate_decision` accepts a fixer decision only as Accepted fixer decision defines, refusing a spent round and a candidate that is not fixer-authored with a reason that says which. No other branch of the function changes behaviour.
2. `scripts/phat-controller.sh`, `pc_fix_collect_locked`: a fixer with no valid envelope is reported as No valid envelope defines, whatever the run worktree's state, and the tick's collection records outcome `none` for it.
3. `scripts/phat-controller.sh`, `pc_record_fixed_round` (or `pc_card_commit`, if every caller keeps its behaviour): when the card commit fails, the primary index entry for the card is restored to what it was before the append, as well as the card's bytes.
4. `scripts/phat-controller.sh`, `pc_record_fixer_collection`: the `fixer_round` line's `candidate` as Held candidate defines.
5. `scripts/lib/attempt_ledger.py`: `summarise` as Malformed cost row defines. `total`, the landing trailers and `fix-loop-spend` give the same results as today for well-formed rows.
6. `scripts/card-lint.sh`: the frontier-tier advisory names each role it reports by its own name (`is the Fixer` for a Fixer), and the Optional placeholder finding. No other finding changes.
7. `scripts/spawn-worker.sh`: the Role label.
8. Docs, one or two sentences each. `docs/dispatch-contract.md`, "Fixer after a verifier FAIL": a fixer decision is accepted once, for the stage's latest round, on the fixer's own commit; and a fixer with no valid envelope is reported as failed whatever the run worktree holds. `MANUAL.md`, the `fix-collect` row: exit 1 for no valid envelope applies whatever the state of the run worktree. `docs/observability.md`, the `fixer_round` row: `candidate` is null for a dispute, a blocked round and a round with no envelope. `docs/dashboard.md`, the attempts summary: malformed cost rows are left out and reported on stderr.
9. `scripts/fixer-role-follow-ups-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

## Constraints

A decision without `fixer_round` and a referee decision validate exactly as on the dispatch base, the attempt cap included. A fixer round still never consumes an implementation attempt, and a stage with one attempt left can have its fixer's own collected, unspent round reassessed (cases `s-fresh` and `s-retry`). Stage 228 governs the exhausted ceiling. `fix-collect` never runs `git clean`, never stages or removes the run worktree's state link, never moves `wip_commit` or `wip_branch`, and never commits, pins or resets a run worktree that differs from the preserved checkout. The tick's fix loop records `fix_collected` exactly as today, apart from outcome `none` where Deliverable 2 says so. The frozen tests of cards 200, 200a, 201, 202, 207, 207a and 217 stay unedited and green. Prose in British English with no em dashes and the repository vocabulary rules. Paths in committed material are repo-relative.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/fixer-role-follow-ups-contract-smoke.sh` and require exit 0. Exercise round reuse independently of authorship, wrong author on a fresh round, a valid round at the cap and resumption after archival. A missing envelope on a diverged checkout must give the documented chat and tick outcomes. Refusal at the primary card commit must preserve its bytes and the operator's staged index entry. Dispute, blocked and missing rounds must retain the held ref and write explicit null candidates. Summary totals must exclude malformed rows and report the count and first line. Lint must identify the frontier Fixer and diagnose each of the five optional placeholders individually. Verify fixer effort and the worker, fixer and referee quota-refusal labels. Offline baseline below.
2. Both seats run the regressions and each exits 0, each in a temporary home with `HOME`, `AUTOMETTA_HOME` and `PHAT_CONTROLLER_HOME` isolated and network access disabled: `bash scripts/fix-collect-contract-smoke.sh`, `bash scripts/fixer-role-contract-smoke.sh`, `bash scripts/fix-loop-contract-smoke.sh`, `bash scripts/referee-contract-smoke.sh`, `bash scripts/attempt-ledger-contract-smoke.sh`, `bash scripts/attempts-display-contract-smoke.sh`, `bash scripts/reassessment-smoke.sh`, `bash scripts/card-lint-smoke.sh`, `bash scripts/tier-checks-contract-smoke.sh`, `bash scripts/effort-flags-smoke.sh`, and card 217's `bash scripts/fix-loop-follow-ups-contract-smoke.sh`. Baseline: recorded under Contract test.
3. Verifier judgement, from the Codex seat. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) Reading the diff of `validate_decision`: a decision without `fixer_round` and a referee decision reach exactly the checks they reached on the dispatch base, and the spent-round check distinguishes another verifier episode in the same worker dispatch from an interrupted retry or a subsequent requeued worker dispatch. (b) Run the frozen `l-placeholder` case. (c) Inspect every role-dependent log in `scripts/spawn-worker.sh` against the dispatch base, including the admitted referee effort line and unchanged worker output. (d) The four documents say what Deliverable 8 asks, and the diff edits no file outside Deliverables 1 to 9 and adds no em dash, banned word or absolute path. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/fixer-role-follow-ups-contract-smoke.sh`
- **Assertions digest:** `sha256:773d7bde503b60d87d6d0cfbb1a2bb84ab28e8fcfd16d530b9c6c9c3c646bcd9`
- **Oracle proof:** The operator approved decision-record tests plus a normal successful repair on 1 December 2026. The decision-record case is red on the base because the policy function is absent. Its five records cover fresh admission, an identical retry, a consumed round, a different author and a new worker dispatch. The positive `s-fresh` and `s-retry` cases exercise collection and reassessment on the ordinary local fixture.
- **Regression baselines:** Prior offline receipts record exit 0 for original fix-loop, referee, fixer-role, attempt-ledger and reassessment. Production and these scripts are unchanged from drafting base `d1a8545`. Fresh scratch runs of fix-collect, attempts-display, card-lint and tier-checks each exited 0. Effort-flags exited 1 with no quota snapshot (Codex reading unavailable), then 0 with the fixture below. The 217 oracle is deliberately red on this base. Run it and the approved version of 201 again on the 218 dispatch base after 217 lands.

For the effort-flags regression, initialise the temporary controller homes as above and supply fresh offline snapshots:

```sh
export AI_QUOTA_DIR="$(mktemp -d)" AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_CODEX_LIVE_READ=0
jq -n --arg n "$(date -u +%FT%TZ)" --arg r "$(date -u -v+3d +%FT%TZ 2>/dev/null || date -u -d '+3 days' +%FT%TZ)" \
  '{fetched_at:$n,source:"fixture",windows:[{key:"weekly",label:"Weekly",utilization:1,resets_at:$r}]}' >"$AI_QUOTA_DIR/codex.json"
cp "$AI_QUOTA_DIR/codex.json" "$AI_QUOTA_DIR/claude.json"
bash scripts/effort-flags-smoke.sh
```

## Out of scope

- The outlier-warning smoke's exit code (P-20261130-0b68 item 4), which card 210 handles.
- The loop's `fix_collected` event and the `.fix_loop.collection.candidate` field, which keep today's values.
- Removing or rewording the optional placeholders in `templates/stage-card.md`; the operator chose a lint finding.
- Any change to the repair, oracle or evidence routes, the attempt cap, `Fix rounds`, or the referee's validation.
- Backfilling or rewriting existing `fixer_round` lines in any ledger.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 8M cache-inclusive tokens for one worker and verifier attempt: about forty lines across `validate_decision`, three `phat-controller.sh` functions and `summarise`, a lint finding and a label, six doc sentences.

## Dispatch envelope

Worker writes `state/envelopes/218-fixer-role-follow-ups.json`. Verifier writes `state/verifiers/218-fixer-role-follow-ups.json`. The worker cites the frozen test red before the change and green after it, each regression in criterion 2, and says whether Deliverable 3 changed `pc_record_fixed_round` or `pc_card_commit` and why. The verifier cites the lint output of criterion 3 (b).

## Family-specific notes

Astra works at medium effort. Sol verifies independently at high effort. Both Codex seats use workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`). The oracle uses temporary Git repositories and controller homes, stub agents and offline quota data. It needs no GUI or particular parent process.

## Orchestrator amendment for stage 240

P-20261206-148e. Stage 228 explicitly reserved this owner amendment. Round 1 is refused at the exhausted ceiling. Both fixtures now leave one attempt and retain collection, candidate binding, archive and resume assertions. Stage 228 continues to exercise refusal at the ceiling.

Old digest `sha256:eef1621c07b377e3cc4369d4f5458f033485e98b11855c3d94469fe84dba9386`. New digest `sha256:773d7bde503b60d87d6d0cfbb1a2bb84ab28e8fcfd16d530b9c6c9c3c646bcd9`.
