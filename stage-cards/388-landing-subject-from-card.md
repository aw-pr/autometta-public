# Stage card 388: A landing takes its commit subject from the card

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/388-landing-subject-from-card
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261211-6c30
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Path claims:** scripts/tick.sh, docs/dispatch-contract.md, docs/verification.md, templates/orchestrator-checklist.md, scripts/landing-subject-from-card-contract-smoke.sh, scripts/landing-hygiene-contract-smoke.sh, stage-cards/216-landing-hygiene.md, scripts/failed-add-does-not-complete-a-stage-contract-smoke.sh, stage-cards/349-failed-add-does-not-complete-a-stage.md, scripts/state-branch-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium for one removed read, three sentences and listed test lines. Opus 5.6 independently checks that no other subject moves.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at 7749133f; findings folded in at 7a025867: both amendment notes are given word for word and `owners` checks all of each, and card 216's note supersedes that card's own definition of the landing subject.

## Surfacing concern

On a PASS, `_process_verifier_artefact` in `scripts/tick.sh` reads `.headline` from the verifier report before it falls back to the card's title line. `schemas/verifier.json` sets `additionalProperties: false` and has no `headline`, and no prompt asks for one. A report that carried it would fail the schema, and the tick, which does not validate against the schema, would still put the verifier's words in the commit subject.

**Decision: the schema is right and the read goes.** The evidence at `dd62d7bc`:

- None of the 352 files in `state/verifiers/` of four live repositories has the field (the author's count on 23 December 2026; those files are not in a checkout), so every landing already takes its subject from the card. Removing the read changes no live subject. Defining the field would change every one.
- The title line is text the operator approved. A headline would be new text from the verifier, whose job is a verdict.
- The report schema is embedded in the SDK prompt and read by `scripts/validate-verifier-artefacts.sh`. Defining the field means changing it, the prompts and every vendored template, for a line the card already supplies.

The cost is that three existing smokes used a fixture headline as a convenient subject. Two are frozen, and this card amends them.

## Objective

The commit subject of a landing comes from the stage card, whatever the verifier report holds.

## Inputs (read these in your own context)

- `scripts/landing-subject-from-card-contract-smoke.sh` (frozen). Read it first.
- `scripts/tick.sh`: `_process_verifier_artefact` (the PASS path) and `stage_card_summary`.
- The passage on the landing subject in `docs/dispatch-contract.md` (step 7), `docs/verification.md` ("Commit-on-verifier-pass branching") and `templates/orchestrator-checklist.md`.
- `Contract test` in `stage-cards/216-landing-hygiene.md` and `stage-cards/349-failed-add-does-not-complete-a-stage.md`.

## Deliverables

1. `scripts/tick.sh`: `_process_verifier_artefact` no longer reads `headline` from the report. The subject is `<stage-id>: ` and the card's title line, or `worker output accepted` when the card has none. Correct the comment above `stage_card_summary`, which calls it a fallback.
2. `docs/dispatch-contract.md`, `docs/verification.md` and `templates/orchestrator-checklist.md`: in the one passage of each that describes the landing subject, say that it comes from the card's title line, in those words, and drop the headline. `docs/dispatch-contract.md` keeps `worker output accepted`.
3. The amendments. Change these lines and no others. Reports in the fixtures may keep their `headline`, which now proves that it is ignored.

| File | Case | Before | After |
| --- | --- | --- | --- |
| `scripts/landing-hygiene-contract-smoke.sh` (card 216) | `card` helper | `printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$id"` | `printf '# Stage card %s: %s\n\n## Metadata\n\n' "$id" "${title:-fixture}"` |
| same | `reassessed_landing` | `"$id: the repair holds"` and, in its message, `not '$id: the repair holds'` | `"$id: fixture"` and `not '$id: fixture'` |
| same | `first_attempt_landing` | `== "$id: the work holds"` | `== "$id: fixture"` |
| same | comment above `case_paths_redacted` | `# PASS whose headline names the checkout.` | `# PASS whose card title names the checkout.` |
| same | `paths_subject`, in `check_paths` | `card "$second"` | `title="checked $repo/scripts/check.sh" card "$second"` |
| same | `paths_subject`, in `check_paths` | `verdict "$second" PASS "checked $repo/scripts/check.sh"` | `verdict "$second" PASS` |
| `scripts/failed-add-does-not-complete-a-stage-contract-smoke.sh` (card 349) | `ordinary-pass-lands` | `"$id: the work holds\|$worker_id"` | `"$id: fixture\|$worker_id"` |
| `scripts/state-branch-smoke.sh`, outside its frozen block | section 8, twice | `"20-pass: the thing works"` | `"20-pass: worker output accepted"` |

The `\|` in the card 349 row is a table escape for `|`. The amended cases still prove that a reassessed and a first-attempt PASS land with the stage's subject, author and trailers, and that a home path in the subject is redacted.

4. `stage-cards/216-landing-hygiene.md` and `stage-cards/349-failed-add-does-not-complete-a-stage.md`: set the `Assertions digest` line to the new digest. At the end append `## Amendment, <day> <month> <year>` with the date of the change, a blank line, and the text for that card word for word. Card 216's definition of the landing commit gives a headline priority. Leave that line as the record it is; the note supersedes it. On card 216:

```text
Card 388 (P-20261211-6c30, approved on 22 December 2026 in the operator's words "Approve non-policy, report after (Recommended)"). This note supersedes the subject in this card's definition of the landing commit: a landing takes its subject from the card's title line, or `worker output accepted` when the card has none, and a `headline` in the verifier report is not read. Three cases took their expected subject from a fixture headline and now take it from the fixture card's title. `reassessed_landing` still proves that a reassessed candidate lands as one commit with the stage's subject, author and role trailers. `first_attempt_landing` still proves the same of a first-attempt PASS. `paths_subject` still proves that an absolute path in the subject is written repo-relative; the path now stands in the card's title. The `card` helper takes that title, and one comment is reworded. Nothing else in the block changes.

Digest before: `sha256:65accd84d0c2fa9e105c136176b2bbd831691a4ab9d31ccf86351b0adcd36692`. Digest after: `sha256:af2b3d0111535979bfe56822754a80b0f61a0513be2d5c5166281485edbdc72f`.
```

On card 349:

```text
Card 388 (P-20261211-6c30, approved on 22 December 2026 in the operator's words "Approve non-policy, report after (Recommended)"). A landing takes its subject from the card's title line, and a `headline` in the verifier report is not read. `ordinary-pass-lands` expected the fixture's headline as the subject and now expects the fixture card's title. It still proves that an ordinary PASS lands with its subject and its worker as author. Nothing else in the block changes.

Digest before: `sha256:3621f139a3aa5a15f6eaf8eeeaafcccdf50e4f4e825f51abd01f6130d118a968`. Digest after: `sha256:05a9183ac671779ff92cb5c0302f3ad4c6b04998ec5ffbe64f3653febaedbfc9`.
```

| Card | Before | After |
| --- | --- | --- |
| 216 | `sha256:65accd84d0c2fa9e105c136176b2bbd831691a4ab9d31ccf86351b0adcd36692` | `sha256:af2b3d0111535979bfe56822754a80b0f61a0513be2d5c5166281485edbdc72f` |
| 349 | `sha256:3621f139a3aa5a15f6eaf8eeeaafcccdf50e4f4e825f51abd01f6130d118a968` | `sha256:05a9183ac671779ff92cb5c0302f3ad4c6b04998ec5ffbe64f3653febaedbfc9` |

## Constraints

- `schemas/`, `templates/verifier-prompt.md` and the SDK verifier scripts do not change.
- `stage_card_summary` keeps its results, and `redact_stage_paths` still filters the subject.
- Nothing else in the frozen block of card 216 or 349 changes, and nothing in card 116's block in `scripts/state-branch-smoke.sh`.

## Checks

- red: bash scripts/landing-subject-from-card-contract-smoke.sh
- green: bash scripts/landing-subject-from-card-contract-smoke.sh shapes report
- green: bash scripts/landing-hygiene-contract-smoke.sh
- green: bash scripts/failed-add-does-not-complete-a-stage-contract-smoke.sh
- green: bash scripts/state-branch-smoke.sh
- green: bash scripts/attempt-ledger-contract-smoke.sh
- green: bash scripts/reassessment-landing-smoke.sh
- green: bash scripts/landing-correctness-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all eight Checks from the checkout root, one at a time. Each exits 0 after the change.

1. **The card supplies the subject (P-20261211-6c30).** Check 1, `subject`: a PASS whose report carries a headline lands under the card's title line, or under `worker output accepted` when the card has none.
2. **Today's subjects stay.** Check 2, `shapes`: a stage card title, a plain title and a card with no title line land as they do on the base. `report`: both report schemas stay closed and no verifier prompt asks for a headline.
3. **The text is true.** Check 1, `docs`: the three passages name the card's title line and no headline.
4. **The amendments are recorded.** Check 1, `owners`: each frozen block changed only as Deliverable 3 says, and each owning card carries the new digest and its note, word for word. `bash scripts/check-contract-test-gate.sh --verify-card <card> --base <dispatch-base-sha>` exits 0 for cards 216 and 349. Checks 3 to 8 are green.
5. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work. Only claimed paths changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/landing-subject-from-card-contract-smoke.sh`
- **Assertions digest:** `sha256:8ad13e5ee10cb7ad215932863c2d8eb84e2d3fb5cc26846a7a4bf47c16daea64`
- **Oracle proof:** At `dd62d7bc` Check 1 exits 1. First failure, `subject: a report with a headline landed as '20-pass: what the verifier says', not '20-pass: The gate counts once'`. `docs` finds `docs/dispatch-contract.md still speaks of a headline` and `owners` finds card 216's smoke not amended. `shapes` and `report` are controls and pass on the base. All five pass on a disposable stand-in, on the host and in the Codex sandbox (`sb388.log`). Twenty-five altered stand-ins each turned their named case red (`mut388.log`). With the read removed and the tests not amended, card 216's smoke fails at `reassessed-landing`. The 27 existing smokes that write a `headline` or read a landing subject pass on the stand-in (`reg388-stand.log`). The logs are author scratch, not committed.
- **Residual risk:** The smoke pins today's digests of card 216's and card 349's blocks, so a later authorised amendment of either turns `owners` red, as it does for card 364's `owners`.
- **Preparation receipt:** Harness card. Seats checked, every reader of `headline` and every pin of the two digests searched for in the whole tree, base red and stand-in green recorded. Usage recorded by the parent.

## Out of scope

Validating reports against the schema on intake. Headlines in the fixtures of other smokes, which the tick now ignores. The manual commit recipe in `CLAUDE.md`.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair, for one removed read, three sentences and two recorded amendments. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence or a test altered beyond Deliverable 3 fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3. Homes and repositories are disposable. No network, agent or live credentials.
