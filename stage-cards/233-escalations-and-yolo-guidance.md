# Stage card 233: The escalations and yolo skills say what the repair route, a live fix round, a red check and a long attendance need

## Metadata

- **Authored:** 2026-12-03
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Original draft:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/233-escalations-and-yolo-guidance
- **Proposal:** P-20261203-f4c5
- **Also closes:** P-20261202-f2b0, P-20261201-db4f, P-20261201-8c8b, P-20261202-8c20 (skill half only), P-20261202-7ddd (already merged into P-20261203-f4c5)
- **Depends on:** 232-oracle-and-card-review-guidance
- **Dispatch:** serial
- **Amendment authority:** decide-and-flag
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Pairing rationale:** Operator decision, 3 December 2026 ("why dont we split model families like normal?"): cross-family pairing, Codex worker on the OpenAI subscription and Claude verifier, run from the autometta-batch clone. GPT-6.2 Sol is enough for the worker because the deliverable is wording in two skill files, fixed by a grep test over named key terms, with one rule in the escalations skill that the worker must quote from `scripts/lib/reassessment.py` rather than infer. Claude Sonnet 5.5 verifies because this is a prose card judged against a grep oracle and a reading of the named skills or template; checking criteria is a reading task and the cheaper Claude tier suffices.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, read-only shared review on 3 December 2026.

## Surfacing concern

Five approved proposals from the attending chats of 1 to 3 December 2026 each cost a verifier round, a stuck reassessment or a lost episode, and each is one rule the two skills do not state.

P-20261203-f4c5 (promo-flow stage 87, merged with P-20261202-7ddd): the repair route has two silent preconditions. The orchestrator's repair child commit must go on its own branch: `reassess` requires `refs/heads/<wip_branch>` to still equal the preserved commit and otherwise refuses with "preservation ref does not match" (`scripts/lib/reassessment.py`, the check at lines 286 to 287). And the card's recovery note must be appended under a new trailing `## Recovery log` heading: the card may differ from the previous one only by the `Recovery attempt` counter and an appendix that begins with a blank line and a `## Recovery log` heading and has no later level-one or level-two heading (lines 304 to 310); an entry added inside an existing Recovery log section is refused with "card changed outside recovery metadata or an appended Recovery log" (evidence: the 20261202T2040Z-promo-flow yolo log). The proposal also offers relaxing the check instead; it was approved as a doc change, so this card takes the guidance route and leaves the check as it is.

Approved by the operator on 3 December 2026 ("okay ill take your recomendations card it up", batch B4), each a rule for the yolo skill unless noted:

- P-20261202-f2b0: the first repair for promo-flow stage 84 fixed the failing literal case and broke interface-typed manifests that attempt 1 had accepted, costing a verifier round. A repair's proof should rerun the failed reproduction and probe what the preserved commit already accepted.
- P-20261201-db4f: on 1 December the tick dispatched emergence-lab stage 194 within four seconds of its head landing, so the yolo chat's red check ran while 194's worker was live; its Playwright run held the card's oracle port for about five minutes and could have failed the worker's own oracle run. Card 220 has since added `autometta hold`, which stops a repo starting new work while running work finishes.
- P-20261201-8c8b: the emergence-lab attending chat ran from 30 November 21:51Z to 1 December 18:05Z and was compacted several times; by evening the operator saw it "loosing updates" and asked for a fresh orchestrator. The skill assumes one chat holds a run to its stop time.
- P-20261202-8c20, skill half, for the escalations skill: in cat-herdr stage 18 the orchestrator committed an operator-approved card amendment while fixer round 1 was running. The tick refused the round's reassessment ("reassessment inputs or dispatch changed before dispatch") and closed the loop `fix-refused`; the episode lost its verifier report, and only a full worker requeue (about 5M tokens) remained for a stage whose code already passed. The proposal's second half (recovery-plan and reassess binding to the archived verdict, in `scripts/phat-controller.sh`) is a code change and is not in this card.

## Objective

The escalations skill says, where the chat reads about the repair route and the fix loop, the two preconditions of `reassess` and not to amend a card while a fix round is in flight. The yolo skill says to rerun the failing case and probe the already-accepted cases before arming a repair, never to run a card's oracle while the tick could dispatch that card, and when to hand a long attendance to a fresh chat and what the handover carries.

Definitions this card fixes, so no seat has to infer them:

- **Surface.** One of `skills/autometta-escalations/SKILL.md`, `skills/yolo/SKILL.md`.
- **Key terms.** The words and phrases that must appear in a surface for one deliverable, matched case-insensitively and in any order, with whitespace and line wrapping flattened. They are the test's evidence, not the required sentence: a synonym that keeps the meaning is fine so long as the listed terms also appear.
- **The repair row.** The row of the table in "Choose a recovery route before spending an attempt" whose first cell begins "One reproducible implementation defect".
- **The Recovery log rule.** As `scripts/lib/reassessment.py` states it, to be quoted accurately and not paraphrased loosely: after the card counter line `Recovery attempt` is set aside, the card may differ from the preserved dispatch's card only by an appendix that begins with a blank line and a `## Recovery log` heading and has no `#` or `##` heading after it. So an entry added to a Recovery log section the card already has is refused, and the entry goes under a new trailing `## Recovery log` heading at the end of the card.
- **Handover trigger.** The skill states one: at the second compaction of the attending chat, or after eight hours of attendance, whichever comes first. Operator decision, 3 December 2026 (took the recommendation). Eight hours was the card's choice where the proposal says "N hours"; the operator may change it.

## Inputs (read these in your own context)

- `skills/autometta-escalations/SKILL.md` ("Standard recovery policy", "Choose a recovery route before spending an attempt", "Preserving a failed attempt's work", "Boundaries")
- `skills/yolo/SKILL.md` ("Before the operator leaves", "Deciding alone", "Hard stops", "Hand-back")
- `scripts/lib/reassessment.py` (lines 281 to 310, and `card_comparison` at line 149)
- `scripts/wakeups.sh` and `scripts/lib/wakeups.py` (what `enable` does for a repo another session owns, and when it refuses)
- `docs/tick-loop.md` (the Operator hold paragraph and the wake-up section)
- `scripts/proposals.sh show P-20261203-f4c5` and each other id in the Also closes line
- `scripts/escalations-and-yolo-guidance-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

Escalations skill, `skills/autometta-escalations/SKILL.md`:

1. P-20261203-f4c5, in the repair row: the repair child commit goes on its own branch so that the `wip/<stage>-attempt-N` branch still points at the preserved commit (otherwise `reassess` refuses with "preservation ref does not match"), and the card's recovery note goes under a new trailing `## Recovery log` heading with no heading after it, per the Recovery log rule above.
2. P-20261202-8c20, skill half: do not amend a card while a fix round is in flight (amend before the round is dispatched, or after it is collected), because the tick refuses the round's reassessment when the card changed and closes the loop `fix-refused`. Place it where the skill already says an episode the loop is working is not the chat's to act on.

Yolo skill, `skills/yolo/SKILL.md`:

3. P-20261202-f2b0: before arming an orchestrator repair (the claim and `fixing` step), rerun the failing reproduction on the preserved commit and run a regression probe of what the preserved commit already accepted, and cite both in the repair's evidence.
4. P-20261201-db4f: never run a card's oracle or red check while the tick could dispatch that card; run it before the card is queued, or with the repo held (`autometta hold <repo>`, released with `autometta release <repo>`), or skip a card already in flight.
5. P-20261201-8c8b: hand a multi-day attendance to a fresh chat before compaction degrades it. The skill says when (the Handover trigger above) and what the handover carries: the hand-back summary so far, a start prompt for the successor with the caps, stop time, queue position, open items and the lease mechanics, then the successor registers its own wake-ups with `scripts/wakeups.sh enable` for the repo and the predecessor stops its timers and wake-ups; the skill states the condition under which `enable` replaces or refuses, as `scripts/lib/wakeups.py` has it.

6. `scripts/escalations-and-yolo-guidance-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

## Constraints

Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Edit each of the two surfaces once, and no other file: no script (the check in `scripts/lib/reassessment.py` is not relaxed), no other skill, no template, no card, no proposal record. Every verb, flag, state and path a surface names exists today: `autometta hold`, `autometta release`, `wip/<stage>-attempt-N`, `fix-refused`, `scripts/wakeups.sh enable` and the refusal texts quoted above are all in the code or the docs on the base; quote none from memory. The text the regression cases hold stays: the ten-attempt lines in both skills, and the yolo skill's carry-over text for `autometta hold <repo> --on-next-pause`. Do not name any card, proposal id or run id in the skills' prose. Paths in committed material are repo-relative.

## Checks

- red: bash scripts/escalations-and-yolo-guidance-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/escalations-and-yolo-guidance-contract-smoke.sh` and it exits 0. Baseline: red on preparation revision `584e397`; see Oracle proof. The test has one case per deliverable 1 to 5, runnable alone with `bash scripts/escalations-and-yolo-guidance-contract-smoke.sh <case>`, and asserts the key terms below on the named surface, case-insensitively and in any order. Escalations skill: (1) inside the repair row only (the preservation-ref match applies on the first reassessment; later reassessments validate the saved archive): `own branch`, `wip/`, `preserved commit`, `preservation ref does not match`, `recovery log`, `new`, `trailing`, `heading`; (2) `fix round`, `in flight`, `amend`, `fix-refused`, `collected`. Yolo skill: (3) `before arming`, `repair`, `failing reproduction`, `regression probe`, `preserved commit`, `already accepted`; (4) `never`, `oracle`, `red check`, `dispatch`, `autometta hold`, `before` and `queue`; (5) `fresh chat`, `compaction`, `multi-day`, `successor`, `second compaction`, `eight hours`, `caps`, `queue position`, `open items`, `lease`, `wakeups.sh enable`. A regression case holds the unchanged ten-attempt lines and the carry-over hold text.
2. Both seats run the regressions and each exits 0. Baseline: all four exit 0 on 3 December 2026 at c9fdd6c (0, 1, 0 and 5 seconds). Run each with `AUTOMETTA_HOME="$(mktemp -d)"`, `AUTOMETTA_CLAUDE_LIVE_READ=0` and `AUTOMETTA_CODEX_LIVE_READ=0`: `bash scripts/loop-policy-docs-contract-smoke.sh`, `bash scripts/card-template-smoke.sh`, `bash scripts/card-template-fields-smoke.sh`, `bash scripts/card-lint-smoke.sh`.
3. Verifier judgement, from the Claude verifier seat, with fixtures of its own. Baseline: not applicable. This is a closed list of named cases and the stage fails on any of them; anything further goes in `additional_findings` as a `FOLLOW-UP:` line. (a) The Recovery log rule. The repair row states it as `scripts/lib/reassessment.py` lines 304 to 310 implement it: the verifier builds, in a temporary directory, one card that ends with a new `## Recovery log` section and one that has the entry added inside an existing Recovery log section, applies the `log_heading` and `log_only` expressions from the file to each appendix, and confirms the skill's statement predicts both outcomes. (b) Branch rule. The row says the child commit goes on a branch other than the `wip/` branch, and the reason named is the check at lines 286 to 287. (c) Placement. Deliverables 1 and 2 sit in the escalations skill, 3 to 5 in the yolo skill, and `git diff --stat` against the dispatch base shows those two files and nothing else outside `state/`. (d) Truth of names. Every command and state a deliverable names is found by `grep` on the base: `autometta hold`, `autometta release`, `fix-refused`, `wakeups.sh enable`, and the claim of how `enable` treats another session's registration matches `scripts/lib/wakeups.py`. (e) Style. The diff contains no em dash and none of the four banned words, uses British English, and carries no absolute home-directory path.

**Preparation regression receipt.** Preparation baseline in the offline Codex workspace-write seat on `584e397`, with the approved preparatory test changes present: 4 green (all listed regressions).

## Contract test

- **Test file:** `scripts/escalations-and-yolo-guidance-contract-smoke.sh`
- **Assertions digest:** `sha256:79692c946b28b5a342e3381a204cd6d5f79023e7af697861642f425e4ea04626`
- **Oracle proof:** Base `584e397` returned exit 1. FAIL: 233: 1: missing own branch

**Cold-read disposition.** Qualify the preservation-ref check for first reassessment. Subsequent checks bind to the archived episode. The verifier must judge the new sentences and their placement, since existing words alone do not establish the new instructions.

## Out of scope

- Relaxing the Recovery log or preservation-ref checks in `scripts/lib/reassessment.py`.
- P-20261202-8c20's code half: binding recovery-plan and reassess to the archived verdict under `state/uat/STAGE/reassessments/` when the live verifier artefact is gone, and any warning verb in `scripts/phat-controller.sh`. It stays open for its own card.
- Any other skill, template, script or card, and `docs/`.
- Closing the proposals in the ledger; the orchestrator does that after landing.
- The weekly review's other batches (231, 232, 234).

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens for one worker and verifier attempt: five short insertions in two skill files and a grep test, the verifier reading the diff against the reassessment check.

## Dispatch envelope

Worker writes `state/envelopes/233-escalations-and-yolo-guidance.json`. Verifier writes `state/verifiers/233-escalations-and-yolo-guidance.json`. The worker cites the frozen test's output after the change and each regression in criterion 2, and lists for each deliverable the heading under which it placed the guidance and the line of `scripts/lib/reassessment.py` or `scripts/lib/wakeups.py` it took each claim from. The verifier cites, for criterion 3 (a), the two cards it built and the result of each expression.

## Family-specific notes

The Sol worker uses Codex workspace-write with the network off; the Claude verifier runs through `claude -p` outside the worker sandbox, and judges with the same offline commands. The frozen test, the regressions and the criterion 3 (a) fixtures need no network, no GUI and no write outside a temporary directory.

## Orchestrator amendment for stage 359

Stage 244 moved the Recovery log instructions below the diagnosis table. The test now checks the repair row for the appendix reference and the passage it points to for the full rule.

- Previous digest `sha256:98cda712778ca003866ff8b16a5b2810233293077893e8f88fd736526a927cf9`
- Amended digest `sha256:79692c946b28b5a342e3381a204cd6d5f79023e7af697861642f425e4ea04626`
