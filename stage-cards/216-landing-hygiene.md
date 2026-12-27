# Stage card 216: What the tick commits is clean: landing subjects, preserved files and paths

## Metadata

- **Authored:** 2026-12-01
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Earlier draft:** Claude Opus 5.5 and the weekly review drafting team.
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/216-landing-hygiene
- **Proposal:** P-20261130-9861
- **Depends on:** 215-landing-correctness
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 1 December 2026: this batch runs on the OpenAI subscription in a separate clone of the repo while the Claude session is short, so this is a same-family pairing. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work. GPT-6.1 Sol verifies, because GPT-6.2 Sol verdicts ran 27 FAIL to 1 PASS in this repo (P-20261130-4abc). The cost is a verifier that shares the worker's blind spots; the compensating control is one Claude Opus review of the whole batch diff before the clone's dev is merged into the main checkout.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, independent read-only session on 1 December 2026. Added the two reassessment regression expectations that depended on landing the original commit identity.

## Surfacing concern

Four defects in what the tick writes into the repository, all approved by the operator at the weekly review on 1 December 2026 ("Yes approve those and the policy ones", card A5 landing hygiene).

**A reassessed candidate lands as its wip commit (P-20261130-9861, primary).** After a reassessment PASS the tick finds the run worktree clean (the candidate is already committed), skips its landing commit ("PASS but no diff to commit") and fast-forwards the candidate as it is. 207a landed as 26fb2c1, whose subject is `wip(207a-attempts-display): attempt 2, verifier FAIL: criterion 4 Required contract check: ...`, and 207 as the orchestrator's repair commit 2be9a0c; neither carries the `Autometta-Orchestrator`, `-Worker` or `-Verifier` trailers, so role queries and the fact ledger lose both stages. Evidence: commits 26fb2c1 and 2be9a0c, `state/verifiers/207a-attempts-display.json`.

**Preservation force-adds ignored files under any named directory (P-20261130-089e).** `force_add_card_deliverables` walks every backticked path in the Deliverables section and force-adds every file under a named directory. Card 199's Deliverable 1 mentions `scripts/` in passing, and 199 attempt 1's preserved commit d11e089 carries eight `.pyc` files from `scripts/__pycache__` and `scripts/lib/__pycache__`. A PASS commit does not force-add, but a reassessment lands the committed candidate and the fixer commits on top of it, so either would land the compiled files. Evidence: 20261130T1204Z-autometta#8, the 199 escalation. The force-add exists for a reason that stays: an ignored output the card asks for, such as `build/` (card 158) or `out/frame.png` (card 110), must survive a FAIL.

**Home paths reach the public mirror (P-20261201-9c2d).** A failed-criterion fact and a wip commit message take the verifier's text verbatim, and the contract gate's refusal text names the run worktree and the checker by absolute path. Three `memory/facts.jsonl` lines and commit 26fb2c1's message carried this machine's home path towards the public mirror and had to be redacted at publish on 1 December 2026. There is no `scripts/lib/facts.py`; the fact writers are the `facts_*` functions in `scripts/tick.sh`.

**The verifier preflight redirect needs `state/logs` (P-20261201-266c).** Since card 199 the tick redirects `spawn_verifier_for_stage` into `state/logs/<stage>-verifier-preflight.out` without creating the directory; where it is absent the redirect fails and the stage halts as `dispatch-configuration-fault`. Production repos always have the directory, but a fixture without it broke unnoticed (`scripts/budget-cap-smoke.sh` section 8, now creating it itself). This card's frozen test reproduces the halt at d1a8545.

## Objective

Everything the tick commits reads as the loop meant it to: a reassessed stage lands with the same landing commit a first-attempt PASS makes, a preserved attempt holds only what the card names plus the worker's ordinary changes, no absolute home path reaches `memory/facts.jsonl` or a commit message the tick writes, and the verifier dispatch makes its own log directory.

Definitions this card fixes, so no seat has to infer them:

- **Reassessed stage.** A stage whose state row carries a `reassessment` record when the tick consumes its PASS.
- **Landing commit.** What a first-attempt PASS makes today: one commit on the run branch, authored by the stage's `worker`, with subject `<stage-id>: <headline>` (the verdict's `headline`, else the card's title summary), the tick's trailer block (`Co-Authored-By` for the orchestrator and the verifier, `Autometta-Orchestrator`, `Autometta-Worker`, `Autometta-Verifier`, and the spend trailers), and the landing's own `memory/facts.jsonl` lines.
- **Reassessed landing.** A reassessed stage's candidate, everything on its run branch since the stage's `dispatch_base_tip`, lands as one landing commit whose tree is the candidate's tree plus the landing's own fact ledger lines. No commit of the candidate, and so no `wip(` subject, becomes reachable from the base; every `wip/<stage>-attempt-N` ref keeps pointing at the commit it pinned; the stage's `commit` and `integration.head` name the landing commit, as they do for a first-attempt PASS. A base that moved after dispatch then takes the ordinary landing routes with that one commit.
- **Named ignored file.** When a failed attempt is preserved, an ignored file is force-added only if a Deliverables path names that file, or names a directory that the repo's ignore rules ignore and that holds the file. An ignored file beneath a named directory that is not itself ignored, such as `scripts/__pycache__/x.pyc` under `scripts/`, is left out. Files that are not ignored are staged by the ordinary add, as today.
- **Redaction.** Applied to a whole text before it is shortened to its one-line limit, in every line the tick appends to `memory/facts.jsonl` (including spooled lines written before this change, as they are drained) and in every commit message the tick writes (the landing commit and the wip preservation commit): an absolute path inside the stage's run worktree or the subscriber checkout becomes the repo-relative path (the root itself becomes `.`); any other absolute path inside the home directory becomes `~/` followed by the rest of the path. Matching respects path boundaries, so `<checkout>-run-<stage>/x` is a run worktree path, not a checkout path. Text with no such path is unchanged.

## Inputs (read these in your own context)

- `scripts/tick.sh` (`_process_verifier_artefact`, its PASS commit block and integration block; `card_deliverable_paths`, `card_deliverables_exist` and `force_add_card_deliverables`; `commit_stage_work` and `preserve_failed_work`; `facts_oneline`, `facts_line`, `facts_failed_criterion_object`, `facts_queue_failed_criterion` and `facts_record_landing`; the verifier dispatch where `verifier_preflight` is set; `worktree_path_for_stage`)
- `scripts/lib/reassessment.py` (read only, to see what a reassessment record holds)
- `docs/tick-loop.md` ("Fix loop", first paragraph)
- `docs/dispatch-contract.md` (the paragraph that begins "A preserve stays inside its run worktree")
- `docs/fact-ledger.md` ("Who writes")
- `scripts/preserve-stays-inside-smoke.sh` and `scripts/preserve-failed-work-smoke.sh` (read only: the ignored deliverables that must stay preserved)
- `scripts/landing-hygiene-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/tick.sh`: (a) the PASS path of `_process_verifier_artefact` makes the reassessed landing defined above for a reassessed stage, through the same commit, facts and integration code a first-attempt PASS uses; a first-attempt PASS, and a stage with nothing to commit that carries no reassessment record, behave as today. (b) `force_add_card_deliverables` force-adds only named ignored files as defined above; `card_deliverable_paths` and the size and inside-the-worktree checks are unchanged. (c) One redaction helper, applied as defined above to the wip preservation message in `preserve_failed_work`, the landing commit message, the failed-criterion fact object before `facts_oneline` shortens it, and each spooled line `facts_record_landing` drains into the ledger. (d) The verifier dispatch creates `state/logs` when it is absent before redirecting the preflight output there.
2. `docs/tick-loop.md`: "Fix loop" says that a reassessed PASS lands as one landing commit with the stage's subject and role trailers, and that the preserved commits stay on their `wip/` refs.
3. `docs/dispatch-contract.md`: the preserve paragraph states the named ignored file rule, with the `build/` and `__pycache__` examples.
4. `docs/fact-ledger.md`: "Who writes" says that the tick redacts absolute paths, as defined above, in every fact it writes and every commit message it writes.
5. `scripts/reassessment-smoke.sh`: replace the two reassessed PASS checks that compare the dev commit ID to the preserved or repair commit. In both cases require the intended candidate contents apart from the fact-ledger append, the single landing commit on the dispatch base, and the original candidate still reachable by its preserved ref. Keep the recovery, successor and verifier checks.
6. `scripts/landing-hygiene-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

## Constraints

A first-attempt PASS lands exactly as today: one commit, same subject, author, trailers and facts. The verifier's verdict is never re-run and the candidate's tree is never changed by the landing beyond the fact ledger lines. Preserved commits and their `wip/` refs are never rewritten or deleted. The ignored outputs cards 110 and 158 rely on are still preserved. Redaction changes only text the tick writes into facts and commit messages; the verifier prompt, the contract gate's receipt, the verdict files under `state/verifiers/` and the tick log are unchanged, because a verifier needs runnable absolute commands. No new state field, fact predicate, schema property or verb. The frozen tests of cards 110, 158, 199, 199a, 200, 202, 206, 207 and 215 stay green and unedited. Use the repository’s British English prose rules. Paths in committed material are repo-relative.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/landing-hygiene-contract-smoke.sh` and it exits 0. Baseline: red on 1 December 2026 at 9e5166a. The first failure is `reassessed-landing: the reassessed landing added 2 commits to dev, not one`. Case results are recorded below. Each case builds its own subscriber inside a temporary `HOME` and drives the real queue insertion, the tick's own fire, the real worker launcher (with a stand-in `op-fetch` on `PATH`) and the real `recovery-plan` and `reassess` verbs; the verifier process, push check, quota, spend and network gates and state-branch snapshot are fixture substitutes. It asserts: (reassessed-landing) a FAIL, an orchestrator repair commit and a reassessment PASS land as one commit on dev with subject `<stage>: <headline>`, the worker as author and the three role trailers, a tree equal to the candidate's apart from `memory/facts.jsonl`, the recorded `commit` and `integration.head` naming it, the original ledger line and the new verification fact, spend and co-author trailers, no `wip(` subject on dev, and the `wip/` ref unmoved; (first-attempt-landing) a first-attempt PASS still lands as one commit with its subject, author, trailers, `commit` and a `verified-by` fact; (preserve-named-kept) the preserved commit of a FAIL still holds a new file under a named tracked directory, a file in an ignored directory the card asks for and an ignored file the card names, and not an ignored file the card does not name; (preserve-pycache-skipped) it holds no `__pycache__` directory or `.pyc` file from beneath `scripts/`; (paths-redacted, paths-ledger, paths-subject) in independent cases with the checkout under the home directory and paths long enough to pass the 200-character fact limit, a FAIL whose evidence names the checkout, the run worktree and another home path gives a wip message and, after another stage lands, a failed-criterion fact carrying `Checked scripts/check.sh against work.txt; notes in ~/notes/run.log.`, an older spooled fact is drained with its home path as `~`, the landing subject is redacted, and no commit message in the repository carries the home path; (preflight-logs) with `state/logs` removed before the verifier dispatch, the verifier starts, the stage stays `in_progress` without a stall marker and the budget is not halted. The offline baseline took 89 seconds.
2. Both seats run the regressions and each exits 0, in isolated temporary homes (export `HOME`, `AUTOMETTA_HOME` and `PHAT_CONTROLLER_HOME`, with both controller variables pointing to the same empty directory): `bash scripts/landing-correctness-contract-smoke.sh`, `bash scripts/preserve-failed-work-smoke.sh`, `bash scripts/preserve-stays-inside-smoke.sh`, `bash scripts/auto-retry-smoke.sh`, `bash scripts/phat-controller-smoke.sh`, `bash scripts/first-attempt-history-smoke.sh`, `bash scripts/reassessment-smoke.sh`, `bash scripts/attempt-ledger-contract-smoke.sh`, `bash scripts/contract-check-fails-attempt-contract-smoke.sh`, `bash scripts/failed-stage-not-awaiting-contract-smoke.sh`, `bash scripts/fix-loop-contract-smoke.sh`, `bash scripts/referee-contract-smoke.sh`, `bash scripts/stacked-start-contract-smoke.sh`, `bash scripts/session-window-smoke.sh`. Baseline: on 1 December 2026 at d1a8545 the last thirteen exit 0 and the first, card 215's frozen test, is red until card 215 lands; the prior drafter’s exit records confirm those thirteen results. Their scripts and the implementation they exercise are unchanged at 9e5166a. Fresh isolated runs of preserve-stays-inside and first-attempt-history also exited 0 there. Both seats must establish a green 215 on the actual dispatch base after its landing. Together they take about 15 minutes run one after another. `bash scripts/budget-cap-smoke.sh` is not a criterion: with `AUTOMETTA_HOME` exported it looks for the tick log under its own `PHAT_CONTROLLER_HOME` and failed its section 8 log assertion on the prior base. The required session-window regression already runs budget-cap with the environment its fixture expects.
3. Verifier judgement, from the Codex seat. Baseline: not applicable. The verifier checks the following requirements in the candidate diff. A violation fails the stage. (a) Reading the diff: the reassessed landing is reached only for a stage carrying a `reassessment` record, it runs after the reassessment guard has matched the candidate, the ordinary clean, unreassessed no-diff case still skips the landing commit, and no path can drop or rewrite a `wip/` ref or land a tree other than the candidate's plus the ledger lines. (b) Redaction happens before every shortening of the text it applies to, respects path boundaries, maps the checkout and run roots themselves to a dot, preserves unrelated text, and leaves the input verdict, gate receipt, prompt and tick log intact. (c) The size limit, the inside-the-worktree check and the named-file force-add in `force_add_card_deliverables` still hold. (d) The three documents say what Deliverables 2 to 4 ask, and the diff edits no file outside Deliverables 1 to 6 and introduces no fact predicate, state field, schema property, verb, em dash, banned word or absolute machine path. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/landing-hygiene-contract-smoke.sh`
- **Assertions digest:** `sha256:af2b3d0111535979bfe56822754a80b0f61a0513be2d5c5166281485edbdc72f`
- **Oracle proof:** Eight independent temporary subscribers on 9e5166a. Six cases were red and two green (suite exit 1, 89 seconds). Reassessment lands two commits, preservation stages ignored bytecode, the wip message, fact ledger and landing subject each leak a home path, and missing state/logs prevents verifier dispatch. The first-attempt landing and explicit ignored deliverables are the two green controls. The earlier draft reports a six-case green reference on d1a8545. No reference regression results for 216 were retained. That reference did not exercise the final assertions. No new reference was built. Both seats must prove the full frozen contract and regressions on the candidate.

## Out of scope

- Having `reassess` refuse a candidate whose diff adds an ignored path (the other half of P-20261130-089e's suggestion); this card addresses how the tick constructs a preserved attempt. An independently committed candidate would require a separate admission rule.
- Changing what the contract gate or `scripts/verify-sdk.py` prints: a verifier needs runnable absolute commands, and redaction happens where the tick writes.
- Rewriting history: commit 26fb2c1 and the facts already redacted by hand stay as they are.
- An `Autometta-Fixer` trailer for a fixer-made candidate.
- Refreshing the Homebrew install after landing; that is the operator's routine upgrade.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Preparation checkpoint:** 700,000 cache-inclusive tokens, including independent review.
- **Spend basis:** 7M cache-inclusive tokens for one worker and verifier attempt: about forty lines in one large script and three doc paragraphs; both seats run the frozen test and fourteen regressions that take about 15 minutes together.

## Dispatch envelope

Worker writes `state/envelopes/216-landing-hygiene.json`. Verifier writes `state/verifiers/216-landing-hygiene.json`. The worker cites the frozen test red before the change and green after it, and each regression in criterion 2. The verifier cites the diff lines it read for criterion 3 (a) to (d).

## Family-specific notes

The Astra worker and Sol verifier use Codex workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`). The frozen test and the regressions use only temporary directories and fixture Git repositories, start no agent (the launcher's `op-fetch` is a stand-in that sleeps until stopped) and need no network or GUI. The test exports its own `HOME`, `AUTOMETTA_HOME` and `PHAT_CONTROLLER_HOME` inside its temporary directory and makes no assumption about `claude -p` or `codex exec` ancestry. It uses `git`, `jq`, `yq` and `python3`, and starts and stops background `sleep` processes, which it cleans up on exit.

## Amendment, 23 December 2026

Card 388 (P-20261211-6c30, approved on 22 December 2026 in the operator's words "Approve non-policy, report after (Recommended)"). This note supersedes the subject in this card's definition of the landing commit: a landing takes its subject from the card's title line, or `worker output accepted` when the card has none, and a `headline` in the verifier report is not read. Three cases took their expected subject from a fixture headline and now take it from the fixture card's title. `reassessed_landing` still proves that a reassessed candidate lands as one commit with the stage's subject, author and role trailers. `first_attempt_landing` still proves the same of a first-attempt PASS. `paths_subject` still proves that an absolute path in the subject is written repo-relative; the path now stands in the card's title. The `card` helper takes that title, and one comment is reworded. Nothing else in the block changes.

Digest before: `sha256:65accd84d0c2fa9e105c136176b2bbd831691a4ab9d31ccf86351b0adcd36692`. Digest after: `sha256:af2b3d0111535979bfe56822754a80b0f61a0513be2d5c5166281485edbdc72f`.
