# Stage card 232: The oracle, card-review and run-design skills close the proof gaps the last two weeks exposed

## Metadata

- **Authored:** 2026-12-03
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Original draft:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/232-oracle-and-card-review-guidance
- **Proposal:** P-20261126-6fbb
- **Also closes:** P-20261202-eaee, P-20261203-9577, P-20261202-1da6, P-20261201-4645, P-20261201-0d89, P-20261201-a68f, P-20261202-d5cb, P-20261202-3bed, P-20261203-45be, P-20261201-a0fe, P-20261201-46b3
- **Depends on:** 231-attempts-and-fix-rounds-columns
- **Dispatch:** serial
- **Amendment authority:** decide-and-flag
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Pairing rationale:** Operator decision, 3 December 2026 ("why dont we split model families like normal?"): cross-family pairing, Codex worker on the OpenAI subscription and Claude verifier, run from the autometta-batch clone. GPT-6.2 Sol is enough for the worker because the deliverable is wording in three skill files, fixed by a grep test over named key terms, with no script or tick change. Claude Sonnet 5.5 verifies because this is a prose card judged against a grep oracle and a reading of the named skills or template; checking criteria is a reading task and the cheaper Claude tier suffices.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, read-only shared review on 3 December 2026.

## Surfacing concern

Twelve approved proposals ask for one more sentence or two in three skills, and between them they describe one pattern: a proof that was green or red for the wrong reason, found only after a verifier round.

P-20261126-6fbb (26 November 2026): cards 185, 187 and 191 each used three attempts the same way. The frozen oracle pinned a few cases and each independent verifier found the next edge of an unstated grammar (fence styles, duplicate fields, section scope, trailing whitespace, landing order on a missing tip). The operator approved it that day and card 194 applied it as a method (rule tables, one frozen assertion per row), but the skill changes it names were not made.

The operator accepted the weekly review's recommendations on 3 December 2026 ("okay ill take your recomendations card it up"), batches B1 and B2:

- Oracle skill (B1). P-20261202-eaee: card 83's stillness constraint covered every level but the frozen test measured the overview only, so a 7/7 worker pass hid the defect (promo-flow, run-20261129-144030). P-20261203-9577: promo-flow card 90 attempt 1, a case looping nine settled page loads timed out at 30 seconds on a correct candidate, because red-only proof never ran the green path's duration. P-20261202-1da6: in stage 181 screenshot decoding took about ten seconds while the replay kept advancing, so the frame labelled 20s captured the start of a second cycle (state/verifiers/181-naming-game-exhibit.json). P-20261201-4645: stage 215 attempt 1 passed all eleven regressions but four refusal assertions rejected a preserved worktree because its pre-existing `state` symlink was untracked (stage-cards/215-landing-correctness.md). P-20261201-0d89: the class-opening case for 217 used jq syntax in Mike Farah yq and rejected a valid candidate, 7,496,466 cache-inclusive tokens (scripts/fix-loop-contract-smoke.sh). P-20261201-a68f: the reviewed 222 fixture created a child-process driver but the card still invoked `sleep` directly, so the declared check could not produce its PID evidence and the worker stopped after 311,494 tokens (stage-cards/222-card-test.md).
- Card-review skill (B2). P-20261202-d5cb: cat-herdr's regression gate silently skipped a long-standing red contract (contracts/02a-help-and-provider-hooks.py). P-20261202-3bed: stage 187 described exit 2 for an untouched oracle in worktree mode while the checker returned 0 (state/verifiers/187-naming-game-group-sizes.json). P-20261203-45be: promo-flow's manual Codex cold read inherited the CLI default, GPT-6.2 Astra at max effort (stage-cards/88-jev-race-seven-judges.md). P-20261201-a0fe: five drafting sessions and pooled reads had already contributed to a 32.86M cache-inclusive preparation receipt before queue admission (stage-cards/223-prep-meter.md); it recurs P-20261130-1972.
- Run-design skill (B2). P-20261201-46b3: stage 220 ran while 217 was blocked because its declared dependency was 219, and its mandatory 201 regression, re-pinned by 217, failed identically on base and candidate (stage-cards/220-repo-hold.md).

This card puts each proposal's guidance in the file the proposal names and nowhere else, as one deliverable each, so the weekly review can close all twelve against one landing.

## Objective

The three skills carry the twelve pieces of guidance below, each in the named file, in the skill's own voice, short enough to read as one sentence or a short paragraph (a table row or a list item where the surrounding text is a table or list), conditional where the proposal is conditional, so that a reader following the skill makes none of the twelve mistakes above.

Definitions this card fixes, so no seat has to infer them:

- **Surface.** One of `skills/autometta-oracle/SKILL.md`, `skills/autometta-card-review/SKILL.md`, `skills/autometta-run-design/SKILL.md`.
- **Key terms.** The words and phrases that must appear in a surface for one deliverable, matched case-insensitively and in any order, with whitespace and line wrapping flattened. They are the test's evidence, not the required sentence: the wording is the worker's, and a synonym that keeps the meaning is fine so long as the listed terms also appear.
- **Proportionality.** The oracle skill's "Keep proof proportional" section governs how much proof a card earns. Each oracle deliverable below states when it applies (a constraint of that shape, a case of that length, a refusal test, an amended oracle) and does not become a blanket extra step for every card.

## Inputs (read these in your own context)

- `skills/autometta-oracle/SKILL.md`
- `skills/autometta-card-review/SKILL.md` (sections "1. Interview, briefly" item 10, "2. The oracle", "3. Cold read by the other family", "4. Lint, then queue", and the preparation sections above them)
- `skills/autometta-run-design/SKILL.md` (sections 4 "The parallelism plan" and "Recovery planning")
- `scripts/proposals.sh show P-20261126-6fbb` and each id in the Also closes line (the proposal text and evidence)
- `scripts/oracle-and-card-review-guidance-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root. One deliverable per proposal, each placed in the file named.

Oracle skill, `skills/autometta-oracle/SKILL.md`:

1. P-20261202-eaee: for each "never" or "does not" constraint on the card, the oracle lists every level or state the constraint covers and freezes a case that measures each, or records the uncovered level or state as a gap on the card.
2. P-20261203-9577: before freezing a case that loops many settled page loads or is otherwise long, time a green-path run against a passing build or a stub, or require an explicit timeout sized to the loop, because red-only proof never exercises the green path's duration.
3. P-20261202-1da6: a case that captures replay or animation frames binds each frame to a measured playback position, records the round and cycle actually observed at capture, and defers expensive decoding until after capture.
4. P-20261201-4645: a refusal test (a case that expects an operation to refuse and leave a worktree alone) compares the worktree's status before and after the refusal rather than demanding a clean status, and includes a control in which the status does change.
5. P-20261201-0d89 and P-20261201-a68f together, as one paragraph: after amending an oracle or its fixture, run the literal command the card declares and the post-dispatch assertions with the production parser (the tool the harness itself uses, not a lookalike), through both termination outcomes of the declared check (the check ending in time and the check being cut off).
6. P-20261126-6fbb, oracle half: for a card that states a grammar table (see Deliverable 7), the oracle freezes one assertion per row of the table.

Card-review skill, `skills/autometta-card-review/SKILL.md`:

7. P-20261126-6fbb, card half: a card that parses card text or admits work states its grammar as a table before it is queued, covering the section scoped, the fence forms, duplicates, whitespace and missing fields, so the verifier judges against a stated rule instead of discovering the next edge.
8. P-20261202-d5cb: a card's green regression gate runs every frozen contract in the repo, or names each excluded contract with the reason it is red or irrelevant on the base, and the full-suite result at authoring time is recorded on the card, so a long-standing red contract is seen.
9. P-20261202-3bed: check every exit code a card claims for a checker or gate against the installed checker, run on the base, before recording it.
10. P-20261203-45be: the codex exec cold-read command in section 3 pins the model and effort, for example `-m gpt-6.1-sol -c model_reasoning_effort=medium`, so a read-only review does not run at the CLI default.
11. P-20261201-a0fe: when several cards are prepared, stagger the drafting sessions and read the shared preparation receipt early enough to narrow the remaining work.

Run-design skill, `skills/autometta-run-design/SKILL.md`:

12. P-20261201-46b3: when a card re-pins a regression (changes what an existing frozen test expects), the cards that run that regression join the batch dependency check and declare `Depends on` for the card that re-pinned it.

13. `scripts/oracle-and-card-review-guidance-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

## Constraints

Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Edit each of the three surfaces once, and no other file: no script, no other skill, no template, no card, no proposal record (`memory/proposals.jsonl` is the orchestrator's). Every command, flag, field and file a surface names exists today: verify `-m` and `-c model_reasoning_effort=...` against `codex exec --help` before writing the example, and use the card-review skill's existing names for the preparation receipt. Do not renumber the interview items or sections, and do not change the text the regression cases hold (card-review item 10, the ten-attempt lines, rule 11 of the verifier prompt). Do not name this card, any other card or any proposal id inside the skills' prose (the skills state rules; the ledger holds the history), except where a skill already cites one. Paths in committed material are repo-relative.

## Checks

- red: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/oracle-and-card-review-guidance-contract-smoke.sh` and it exits 0. Baseline: red on preparation revision `584e397`; see Oracle proof. The test has one case per deliverable 1 to 12, runnable alone with `bash scripts/oracle-and-card-review-guidance-contract-smoke.sh <case>`, and asserts the key terms below on the named surface, case-insensitively and in any order. Oracle skill: (1) `never`, `level`, `state`, `gap`, `card`; (2) `green path` or `green-path`, `timeout`, `stub`, `passing build`; (3) `replay`, `playback position`, `round`, `cycle`, `decod`; (4) `refusal`, `worktree`, `status`, `before`, `after`, `control`; (5) `literal`, `declared`, `post-dispatch`, `production parser`, `termination`; (6) `grammar`, `table`, `row`, `assertion`. Card-review skill: (7) `grammar`, `table`, `parser`, `admission`, `fence`, `duplicate`, `whitespace`, `missing`; (8) `every frozen contract`, `excluded`, `baseline`, `full-suite` or `full suite`, `authoring`; (9) `exit code`, `installed checker`; (10) inside section 3 only (between the heading `## 3. Cold read by the other family` and `## 4. Lint, then queue`): `codex exec`, `-m`, `model_reasoning_effort`, `medium`; (11) `stagger`, `draft`, `receipt`, `early`. Run-design skill: (12) `re-pin`, `regression`, `depends on`, `dependency`. Two regression cases hold the unchanged lines named in Constraints and must stay green on the base and after.
2. Both seats run the regressions and each exits 0. Baseline: all four exit 0 on 3 December 2026 at c9fdd6c (0, 1, 0 and 5 seconds). Run each with `AUTOMETTA_HOME="$(mktemp -d)"`, `AUTOMETTA_CLAUDE_LIVE_READ=0` and `AUTOMETTA_CODEX_LIVE_READ=0`: `bash scripts/loop-policy-docs-contract-smoke.sh`, `bash scripts/card-template-smoke.sh`, `bash scripts/card-template-fields-smoke.sh`, `bash scripts/card-lint-smoke.sh`.
3. Verifier judgement, from the Claude verifier seat, with fixtures of its own. Baseline: not applicable. This is a closed list of named cases and the stage fails on any of them; anything further goes in `additional_findings` as a `FOLLOW-UP:` line. (a) Placement. Each of deliverables 1 to 12 is in the file the deliverable names, and `git diff --stat` against the dispatch base shows exactly the three surfaces and nothing else outside `state/`. (b) Fidelity. Each piece of guidance says what its proposal asks, read from `scripts/proposals.sh show <id>` (for example deliverable 4 compares status before and after and names a control in which status changes; deliverable 5 names both termination outcomes; deliverable 10 pins model and effort in the command block of section 3, not in prose only). (c) Conditionality. Deliverables 1, 2, 3, 4 and 5 state when they apply and do not read as a step required of every card, so the oracle skill's "Keep proof proportional" section still governs. (d) Truth of names. The pinned example in deliverable 10 is accepted by `codex exec --help` (flags `-m` and `-c`); no surface names a file, flag, verb or field that does not exist on the base. (e) Style. The diff contains no em dash and none of the four banned words, uses British English, and carries no absolute home-directory path.

**Preparation regression receipt.** Preparation baseline in the offline Codex workspace-write seat on `584e397`, with the approved preparatory test changes present: 4 green (all listed regressions).

## Contract test

- **Test file:** `scripts/oracle-and-card-review-guidance-contract-smoke.sh`
- **Assertions digest:** `sha256:206070b8516271d2ad225483e4357bf10c1985c9910a03ae788170fa4d7397d0`
- **Oracle proof:** Base `584e397` returned exit 1. FAIL: 232: 1: missing level

**Cold-read disposition.** The Codex CLI here accepts -m and -c. The example model named on this card is independent of the batch worker selection. The verifier judges placement and conditional wording by reading the diff; the oracle checks the requested terms.

## Out of scope

- Any script, template, schema, other skill, or other card, and `docs/`.
- Any change to what `scripts/card-lint.sh` or the contract gate enforces; this card is guidance only.
- The rewording of existing guidance beyond the insertions above, and renumbering.
- Closing the proposals in the ledger; the orchestrator does that after landing.
- The weekly review's other batches (231, 233, 234).

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2M cache-inclusive tokens for one worker and verifier attempt: twelve short insertions in three skill files and a grep test, the verifier reading the diff against twelve proposals.

## Dispatch envelope

Worker writes `state/envelopes/232-oracle-and-card-review-guidance.json`. Verifier writes `state/verifiers/232-oracle-and-card-review-guidance.json`. The worker cites the frozen test's output after the change and each regression in criterion 2, and lists for each deliverable the heading under which it placed the guidance. The verifier cites, for criterion 3, the diff line of each deliverable it read.

## Family-specific notes

The Sol worker uses Codex workspace-write with the network off; the Claude verifier runs through `claude -p` outside the worker sandbox, and judges with the same offline commands. The frozen test and the regressions need no network, no GUI and no write outside a temporary directory; `codex exec --help` runs offline.
