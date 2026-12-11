# Stage card 267: The contract gate reads the card's digest line and says which file failed

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/267-contract-gate-reads-the-right-digest
- **Proposal:** P-20261208-47e6, P-20261128-f3a0
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254: a Codex worker and a Claude verifier, cross-family. The change is one script, but that script is the guard that stops a worker editing a frozen test, so every refusal it makes today has a frozen case and the verifier effort is high.
- **Open decisions:** 1. P-20261128-f3a0's first option, that `--verify-card` exits by the named oracle's result alone, conflicts with the frozen contract of card 199: `scripts/contract-check-fails-attempt-contract-smoke.sh` case (b), lines 345 to 358, has a worker leave an untracked `scripts/helper-smoke.sh` in the run worktree and requires `--verify-card` (no `--base`, line 211) to refuse it; a stand-in with that exit rule turned case (b) red at "(b) setup: the checker passed the candidate tree". The tick's contract-check verdict (`scripts/tick.sh`, `write_contract_check_verdict`) and `docs/dispatch-contract.md` ("invalid unrelated changed candidates fail") rely on the same whole-tree exit at verification. This card therefore keeps the exit status and changes only what is printed. Recommended answer: yes, keep the exit and label the output, as carded. A no (exit by the named oracle) needs a re-freeze of card 199's oracle and of this card's `verify_card_labels_others` and `landing_with_base` cases, so a new digest here.
- **Cold read:** GPT-6.2 Sol (Codex, read-only) on 11 December 2026, pooled with cards 262 to 271; four material findings: the whole-tree exit restates Open decision 1 (left there); the `--staged` card source and the Test file boundary each got a grammar row, judged under criterion 2; the opt-out reading of malformed and duplicate declarations got a grammar row and two frozen refusals in `none_marker_reads_metadata` (new digest); `panel-run-tree-smoke.sh`, which needs `ps -o pgid=` and never reaches the gate, was dropped from Checks.

## Surfacing concern

Two defects in `scripts/check-contract-test-gate.sh`, the guard that keeps a frozen contract test and its card's recorded digest moving together.

First (P-20261208-47e6). The staged and worktree gates find a card's declared digest with `declared_digest` (lines 71 to 77): the first whitespace-separated token beginning with the digest prefix on any line of the card that mentions the field name. A prose example is read as the declaration. On 8 December a chmod of `scripts/card-digest-at-queue-contract-smoke.sh` was refused by `--staged` because line 42 of `stage-cards/249-card-digest-at-queue.md` quotes the example form, while `--verify-card` on the same card passed: its Python parser (lines 165 to 189) reads only the Contract test section's field. On the base the first-match reader picks the wrong value for three live cards (131, 191 and 249). The same reader fails open: a card whose right digest appears only in prose, with no metadata line, passes `--staged` today. The staged gate also judges a change that only flips a file's mode (`--diff-filter=ACM`, line 270, with no content check), so a chmod of a test whose card is stale is refused although no assertion moved.

Second (P-20261128-f3a0). `--verify-card` checks the named oracle and then runs the whole-worktree gate (line 258), which adds every untracked `scripts/*-smoke.sh` (lines 282 to 293). On 28 November an author's check of card 195 printed matching digests for its own oracle and exited 1 because of two untracked drafts left by other chats. The output did not say which result belonged to the card. The two drafts are gone; the oracle reproduces the case with its own fixture.

## Objective

The staged, worktree and verify-card gates take a card's declared digest from its Contract test metadata line and nowhere else. The staged gate does not judge a change that only flips a file's mode. When `--verify-card`'s named oracle passes but another file breaks the freeze, the output says the named oracle passed and labels each other file's violation as not the named oracle's. The exit status is unchanged.

## Inputs (read these in your own context)

- `scripts/check-contract-test-gate.sh`, all of it: `declared_digest`, `named_oracle` (the Python `contract_declaration`), `cmd_verify_card`, `cmd_gate`
- `stage-cards/249-card-digest-at-queue.md`, line 42 and the Contract test section (the live example)
- `docs/dispatch-contract.md`, "The gate" (what each verb checks and its exit for an empty change set)
- `scripts/verify-sdk.py`, `_run_contract_checker` and `_foreign_stderr` (every stderr line the checker writes must start `contract-gate: `)
- `scripts/contract-check-fails-attempt-contract-smoke.sh`, case (b) (the whole-tree exit at verification this card must keep)
- `scripts/contract-gate-digest-line-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `scripts/check-contract-test-gate.sh`: every place the gate reads a card's declared digest (the BEGIN-marker branch of `cmd_gate` and the opt-out contradiction check in the same function) uses the grammar in the table below. For a card with a Contract test section it is the rule `contract_declaration` already applies; one shared parser is preferred to a second copy of the rule. Whatever the parser, the staged gate must parse the staged content of the card (`staged_content`), not the working file. `--verify-card`'s own named-oracle check keeps its present rule, including its handling of a card with no Contract test section.
2. Same file, `--staged` only: a path whose staged change has the same blob as HEAD and a different mode is not a candidate. A change that alters content and mode together is judged as before. When the mode-only paths were the whole change set, the gate behaves as for an empty change set: the existing warning and exit 2.
3. Same file, `--verify-card`: when the named oracle check succeeds and the worktree gate then refuses, (a) every `contract-gate: ` line the gate prints while judging a path other than the named oracle's path contains the words `not the named oracle`, including the lines the digest computation prints (an unterminated block names the path; "more than one frozen block" names none, and still carries the words), and (b) one further line, starting `contract-gate: `, contains `named oracle`, the oracle's path and `PASS`. The closing count of violations needs no label. The exit status stays what it is today, non-zero. No such PASS line is printed when the named oracle itself fails. Every line the checker writes to stderr still starts `contract-gate: `.

### Declared digest grammar

| Card text | Declared digest |
| --- | --- |
| The single `## Contract test` (or `## Contract tests`) section, a line reading `Assertions digest:` then a value, with an optional leading `- ` and optional `**` and backticks, as `contract_declaration` strips them | That value |
| A card with no Contract test section: the same field line anywhere in the card (card 129's fixture shape, frozen in `tests/contract-gate-smoke.sh`) | That value |
| The same words, or a digest-shaped token, on any other line of the card, inside or outside the section | Ignored |
| No field line, two field lines, or two Contract test sections | No declaration: the BEGIN-marker branch refuses the file as it does today for a card with no digest line |
| A field value with words before the digest (`see` and then the digest) | Not a digest: refused |
| A value that is not a 64-hex digest (`None`, a placeholder, a short digest) | Never matches a recomputed digest, so a marked file is refused |
| `Test file` lines in the same section: missing, duplicated or `None` | No effect on the declared digest; only the field line counts. If `contract_declaration` is reused, its Test file checks do not come with it into the gate |
| Opt-out check (a file carrying the opt-out marker, named by this card) | The card declares nothing only with no field line, or exactly one whose value is empty or `None` (a note may follow). Any other value, a malformed digest included, or two field lines, contradicts the opt-out and is refused |
| Where `--staged` reads the card | The index entry when there is one; a card with no index entry (untracked, or not yet added) is read from the working tree, as `staged_content` does today |

## Constraints

Path claims: `scripts/check-contract-test-gate.sh`.

These refusals must not weaken; each has a frozen case:

- A changed frozen block is refused by `--staged`, `--worktree` and `--verify-card`, and at landing, which is `--verify-card <card> --base <dispatch tip>` in the run worktree (the tick's required contract check and `card-test`) (`frozen_block_refused`, `landing_with_base`).
- At landing a committed change to another card's frozen block is still refused, and so is a change to the named oracle's own block (`landing_with_base`).
- A content change that also flips the mode is judged (`mode_and_content_judged`).
- A card with no digest line is refused by `--staged` and `--worktree` (`no_digest_line_refused`), and so is a card whose only digest is in prose (`prose_only_refused`).
- The staged gate reads the staged card, not the working copy (`staged_card_content`).
- An opt-out smoke named by a card that declares a real digest, a malformed digest, or `None` and then a digest on a second field line is refused (`none_marker_reads_metadata`).
- A card with no Contract test section and a matching field line still passes the staged gate, and a stale one is refused (`no_section_card`, and card 129's frozen `tests/contract-gate-smoke.sh` in Checks).
- `--verify-card` still exits non-zero when another file breaks the freeze, with or without `--base`, and `--worktree` and `--staged` are unchanged apart from Deliverables 1 and 2 (`verify_card_labels_others`).

Also:

- `--worktree` and `--verify-card` keep judging mode-only changes; Deliverable 2 is for `--staged` only.
- Do not change `print`, the digest computation, the marker grammar, `--read-declaration`'s output, or the exit codes of any verb.
- Keep every existing message's wording; Deliverable 3 adds words to lines, it does not reword them. `scripts/gate-consistency-smoke.sh` and `scripts/gate-smoke.sh` read some of them.
- Baseline: fourteen frozen contracts were red on 8 December and are excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). `scripts/card-check-contract-smoke.sh` is one of them and drives this gate through `--verify-card`; its first failure ("191: 11-prefixed strict lint exit 0, want 1") comes from `card-lint.sh` and must not change.

## Checks

- red: bash scripts/contract-gate-digest-line-contract-smoke.sh
- green: bash scripts/gate-smoke.sh
- green: bash scripts/gate-consistency-smoke.sh
- green: bash scripts/contract-optout-smoke.sh
- green: bash scripts/contract-gate-end-marker-contract-smoke.sh
- green: bash scripts/contract-gate-reliable-contract-smoke.sh
- green: bash scripts/contract-check-fails-attempt-contract-smoke.sh
- green: bash scripts/named-verifier-contract-smoke.sh
- green: bash scripts/card-digest-at-queue-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/card-template-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-test-replay-smoke.sh
- green: bash scripts/card-test-replay-contract-smoke.sh
- green: bash scripts/card-test-dependency-baselines-contract-smoke.sh
- green: bash scripts/red-smokes-green-contract-smoke.sh
- green: bash scripts/reassessment-smoke.sh
- green: bash scripts/reassess-same-visit-contract-smoke.sh
- green: bash scripts/verifier-not-judged-contract-smoke.sh
- green: bash scripts/collect-missing-failure-class-contract-smoke.sh
- green: bash scripts/fix-collect-contract-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/fix-loop-follow-ups-contract-smoke.sh
- green: bash scripts/fixer-role-follow-ups-contract-smoke.sh
- green: bash scripts/referee-contract-smoke.sh
- green: bash scripts/offline-smoke-discovery-contract-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/vendor-staleness-smoke.sh
- green: bash tests/contract-gate-smoke.sh
- green: bash scripts/tier-checks-contract-smoke.sh
- green: bash scripts/verdict-class-contract-smoke.sh
- green: bash scripts/no-operator-dotfiles-contract-smoke.sh
- green: bash scripts/small-dispatch-fixes-smoke.sh
- green: bash scripts/verifier-tick-wake-smoke.sh
- green: bash scripts/effort-flags-smoke.sh
- green: bash scripts/log-streams-smoke.sh
- green: bash scripts/mcp-isolation-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's fifteen cases are the whole of its coverage.
   - `prose_example_passes`: a correct card whose Deliverables quote the example digest form (card 249's line) passes `--staged`, `--worktree` and `--verify-card`.
   - `prose_only_refused`: a card whose right digest appears only in prose, with no metadata line, is refused by `--staged` and `--worktree`.
   - `duplicate_field_refused`: two field lines in the section, or two Contract test sections, with the right digest first, are refused by `--staged`.
   - `prefixed_value_refused`: a field value with a word before the right digest, and a short digest, are refused by `--staged`.
   - `prose_in_section_ignored`: a prose line inside the section, above the field line, quoting another digest, does not decide; `--staged` and `--worktree` pass.
   - `no_section_card`: a card with no Contract test section whose prose quotes the example form above a matching field line passes `--staged` and `--worktree`; with a stale field line it is refused.
   - `mode_only_skipped`: a staged mode-only flip of a test whose card is stale gives exit 2 with no line naming it, and exit 0 beside a correct new oracle.
   - `mode_and_content_judged`: a staged change to the frozen block together with a mode flip is refused.
   - `frozen_block_refused`: a changed frozen block is refused by `--worktree`, `--verify-card` and `--staged`.
   - `no_digest_line_refused`: a card with no digest line is refused by `--staged` and `--worktree`.
   - `staged_card_content`: `--staged` judges the staged card, not an edited working copy.
   - `none_marker_reads_metadata`: an opt-out smoke whose card declares `None` and quotes a digest in prose passes; one whose card declares a digest, a malformed digest, or `None` followed by a second field line with a digest is refused.
   - `verify_card_labels_others`: with the named oracle correct and three untracked draft smokes present (unmarked, an unterminated block, two blocks), `--verify-card` exits non-zero, reports the named oracle as PASS, labels every other line but the closing count `not the named oracle`, prefixes every stderr line `contract-gate: `, and does not print the combined PASS line; `--worktree` still refuses the drafts.
   - `verify_card_oracle_fails`: with the named oracle's block changed, `--verify-card` exits non-zero and no line reports the named oracle as PASS.
   - `landing_with_base`: `--verify-card --base` passes a clean candidate and refuses a committed change to another card's frozen block, labelling it, or to the named oracle's block.
2. The independent verifier confirms from the diff against the recorded dispatch base that only `scripts/check-contract-test-gate.sh` changed, that every reader of a declared digest in that file follows the grammar table (the Test file row and the `--staged` source row have no frozen case and are judged here from the code), and that no existing message was reworded. It runs `bash scripts/card-check-contract-smoke.sh` and confirms its first failure is unchanged from base. These are the complete cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/contract-gate-digest-line-contract-smoke.sh`
- **Assertions digest:** `sha256:debd5fdb8e31aaf8bc486b3345ba851271917f972d32b973fc661e91528225de`
- **Oracle proof:** On dev `08131bb`, with `AUTOMETTA_HOME` exported to a temporary directory, each case run alone: `prose_example_passes` exits 1 at "--staged on a correct card whose prose quotes" the example form, "exit 1, want 0" (the gate reports the prose example as the declared value); `prose_only_refused` at "--staged with the right digest only in prose: exit 0, want a refusal"; `duplicate_field_refused` at "--staged with two digest lines, the right one first: exit 0, want a refusal", and with that assertion removed, at "two Contract test sections, the right digest first: exit 0"; `prefixed_value_refused` at "--staged with a prefixed digest value: exit 0, want a refusal" (its short-digest assertion passes on the base); `prose_in_section_ignored` at "--staged with a prose line above the digest line in the section: exit 1, want 0"; `no_section_card` at "--staged on a card with no Contract test section: exit 1, want 0" (the prose example is read); `mode_only_skipped` at "--staged with a mode-only change as the whole change set: exit 1, want 2"; `none_marker_reads_metadata` at "an opt-out smoke whose card declares None and quotes a digest in prose: exit 1, want 0" (its malformed-digest and second-field-line refusals pass on the base); `verify_card_labels_others` at "no contract-gate line reports the named oracle scripts/fixture-contract-smoke.sh as PASS" (exit 1, matching digests on stdout, the drafts' lines unlabelled); `landing_with_base` at "--verify-card --base: the other card's violation is not labelled" (its clean-candidate pass and both refusals hold on the base). `mode_and_content_judged`, `frozen_block_refused`, `no_digest_line_refused`, `staged_card_content` and `verify_card_oracle_fails` pass on the base, as regression guards should. Positive control: a stand-in of about thirty-five changed lines in a scratch copy outside the repo passes all fifteen cases. Mutants of the stand-in: exiting by the named oracle alone fails `verify_card_labels_others` and `landing_with_base`, and also turns card 199's frozen case (b) red; taking the first of two field lines, or the first of two sections, fails `duplicate_field_refused`; searching the field value for a digest fails `prefixed_value_refused`; requiring a Contract test section fails `no_section_card` and card 129's `tests/contract-gate-smoke.sh`; dropping the label inside the digest computation fails `verify_card_labels_others`; skipping every staged mode flip fails `mode_and_content_judged`; reading the working card in `--staged` fails `staged_card_content`; keeping the first-match reader in the opt-out check fails `none_marker_reads_metadata`, and so does an opt-out reader that takes only the first field line or ignores a malformed digest.

## Out of scope

Changing `--verify-card`'s exit status (Open decision 1). Skipping untracked files in any mode. Judging mode-only changes differently in `--worktree` or `--verify-card`. The gate's rename handling (`--diff-filter=ACM` drops renamed paths), which is a separate question. Docs and skill text: `docs/dispatch-contract.md` and the oracle skill are not edited by this card. Editing card 249 or any other card.

## Budget

- **Preparation allowance:** none set. The preparation checkpoint was removed on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and use temporary git repositories. The oracle takes about 10 seconds; `contract-check-fails-attempt-contract-smoke.sh` runs real tick turns and takes several minutes.

The file you change is the guard that judges this card, but not at verification: the required contract check runs the harness's installed copy (`verify-sdk.py` uses the checker beside itself, under the Autometta root, not the run worktree's), so the gate as it stood at dispatch judges your candidate tree and only the Checks exercise your edited copy. Three traps follow. Do not edit the oracle or this card. If you add a helper smoke or a test fixture under `scripts/`, any text in it that a gate would read as a marker must be assembled from parts (`"AUTOMETTA-CONTRACT-""BEGIN"`), as the oracle does, or the gate sees a second frozen block; and do not leave an untracked `scripts/*-smoke.sh` behind, because the required check refuses it. In this card the field name and a digest-shaped token never share a line above the Contract test section, so the old reader and yours find the same declaration; keep it that way in anything you write.

The oracle sets `core.fileMode true` in each fixture repository and flips modes with `git update-index --chmod`, so its mode cases do not depend on the host's file system.
