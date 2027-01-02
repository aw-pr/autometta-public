# Stage card 453: Strict lint no longer misreads four things on a good card

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/453-lint-reader-follow-ups
- **Source:** Backlog after the 24 December cutover. The operator chose the scope on 24 December 2026: "Owed work + 1ac0", then in the same chat: "please look at the back log there was one about upwards delegation in yolo, orcestartors should be able to mediate and see if there is anything else in the back log while we have tokens."
- **Proposal:** P-20261223-4325
- **Capabilities:** orchestration, card-authoring
- **Path claims:** scripts/card-lint.sh, scripts/lint-reader-follow-ups-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at high effort, because the last two cards on these readers each needed a repair for a form they had not considered. Opus 5.6 checks from the other family.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 24 December 2026, read-only at `b12d4e78`. It found that the rule on findings contradicted the corrections, that criterion 6 missed committed work, that four stated rules had no direct case, and that the follow-ups' source was unclear. All are folded in by the commit that adds this line.

## Surfacing concern

Card 375's second verifier passed it with three follow-ups, all in how `scripts/card-lint.sh` reads a card. They are in the attending chat's log for run `20261223T1424Z-autometta-batch`, entry 20. The three that card 375's own Recovery log names came from its first verifier. They are different, and are out of scope here. Card 427's note has a fourth fault (P-20261223-4325). All four are on the base:

| What the card holds | What lint does on the base |
| --- | --- |
| An opening comment marker quoted in a code span, or shown in a fenced block | Reads the rest of the card as a comment. Under Inputs, later paths are not checked. From a code span, the next section headings are lost too, so a good card is refused with "add the missing '## Deliverables' section" and its Checks are not read. |
| `<dispatch base >`, with a space before the closing bracket | Splits it, so a commits-only scope criterion passes. |
| Two redirections, as in `sort <names.txt \| xargs git rm 2>errors.txt` | Reads everything between the brackets as one placeholder. The index step is hidden. In a criterion, a `git status` between them is hidden too, and a good card is refused. |
| A neighbour's plain command, such as `bash -n scripts/tick.sh`, named with the reason it is left out | Keeps it in the note. Only a test file can be named. |

Card 375's frozen test also lacks two cases that its criteria cover and its attempt 1 got wrong. Both forms are right on the base. They are frozen here so that they stay right, and card 375's test is not edited.

## Objective

Strict lint reads quoted comment markers, spaced placeholders, redirections and named plain commands for what they are, and every other card reads as before.

## Inputs (read these in your own context)

- `scripts/lint-reader-follow-ups-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-lint.sh`: `sections_from`, `section_content`, `criterion_items`, `inline_code_spans`, `shell_commands` and `neighbour_checks_notes`.

## Deliverables

1. `scripts/card-lint.sh`: the four readings under Constraints.

## Constraints

**Comment markers.** These rules hold in all three readers that skip comments: `sections_from`, `section_content` and `criterion_items`.

- An opening marker inside a code span that closes on the same line is text. So is one inside a fenced block: it hides nothing after the block ends.
- An unmatched backtick opens no code span, so a marker after it is a real comment.
- Inside a real comment nothing is code, and a second opening marker is text. The first closing marker ends it, in backticks or not, and a fence line there opens no fence.
- A whole comment inside a fenced block stays hidden, as now.

**Placeholders.** `shell_commands` replaces a placeholder with one word. A bracketed text with no space in it is a placeholder, as now. One with a space in it is a placeholder, with or without a space before the closing bracket, unless one of these shows two redirections:

| Sign | Example |
| --- | --- |
| `;`, `\|`, `&`, `(` or `)` between the brackets | `sort <names; git rm a>out.log` |
| A word between them starts with `-` | `xargs <names -n1 git rm>out.log` |
| The first word is a file name or path: it holds `/`, ends in an extension, or starts with `$` or a quote | `xargs <names.txt git rm>out.log` |
| The closing bracket directly follows a word that is all digits | `xargs <names git rm 2>errors.txt` |
| There is a space before the closing bracket, and it is followed by anything but a space, the end or a `..` range. `../` is a path, not a range | `xargs <names git rm >out.log` |

**Named commands.** A neighbour's Check that runs no test file is named when the card holds the whole command in a code span, anywhere, with runs of white space, line breaks included, counted as one space. A longer or shorter command does not name it, nor does prose. Spans are read within one paragraph or list item, so an odd backtick elsewhere on the card does not matter. When the note lists such a command, it ends with the sentence `Name a plain command whole, in backticks.` A note that lists only test files keeps its exact text.

Also:

- The note stays a note. The finding types and their message templates stay as they are. A card's findings change only where one of the readings above corrects them.
- `inline_code_spans`, `path_token` and the keys of the JSON plan stay as they are.
- The frozen test is claimed because the card brings it. Nobody edits it, card 375's or card 427's.

## Checks

- red: bash scripts/lint-reader-follow-ups-contract-smoke.sh
- green: bash scripts/lint-reader-follow-ups-contract-smoke.sh spaced_placeholder command_in_inputs real_comment test_file_note
- green: bash scripts/card-lint-checks-contract-smoke.sh
- green: bash scripts/neighbour-checks-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/card-lint-gaps-contract-smoke.sh
- green: bash scripts/digest-pins-contract-smoke.sh
- green: bash scripts/measured-basis-contract-smoke.sh
- green: bash scripts/smokes-keep-their-mode-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/owner-digest-preflight-contract-smoke.sh
- green: bash scripts/tier-checks-contract-smoke.sh
- green: bash scripts/fable-default-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-test-replays-criterion-commands-contract-smoke.sh

## Acceptance criteria

Each Check exits 0 after the change. Named cases belong to Check 1.

1. **A quoted comment marker hides nothing.** `quoted_marker`, and `real_comment` for the comments that must stay hidden.
2. **A space before the closing bracket does not split a placeholder.** `space_before_close`.
3. **Two redirections are not a placeholder.** `two_redirections`.
4. **A plain command can be named (P-20261223-4325).** `named_command`, `unnamed_command` and `test_file_note`.
5. **Card 375's two missing cases hold.** `spaced_placeholder` and `command_in_inputs`.
6. **Nothing else about lint changes.** Every Check after the first exits 0. The verifier reads `git diff <dispatch-base-sha> -- scripts/card-lint.sh`, which covers committed and uncommitted work, and confirms that `inline_code_spans` and `path_token` are untouched, and that no finding type or message template is added, removed or reworded. The `neighbour-checks` sentence is the one new text.
7. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded base, together with `git status --short --untracked-files=all`, new files included. Only claimed paths changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/lint-reader-follow-ups-contract-smoke.sh`
- **Assertions digest:** `sha256:4562f8557bf296d1e70a2d08ce9721f72a32afbb0ed108fe12c2ff77d6cbc2fd`
- **Oracle proof:** At `f0ee1f6e` Check 1 exits 1. First failure, `space_before_close: then ' HEAD': expected ['scope-base'], got []`. `two_redirections`, `quoted_marker`, `named_command` and `unnamed_command` are red too, each for the fault it names. `spaced_placeholder`, `command_in_inputs`, `real_comment` and `test_file_note` are controls and pass on the base (Check 2). All nine pass on a disposable stand-in, on the host and in the Codex sandbox. Forty-two altered stand-ins, each breaking one rule, turned the case that covers it red (`mut453-cr.log`). Over 1,305 real cards in 18 repositories the stand-in moved no finding, plan field or other note. It dropped a named command from the `neighbour-checks` note of 50 cards and added the backticks sentence on 108 (`cmp2.py`). The logs and the stand-in are author scratch, not committed.
- **Regression list:** Forty-two existing smokes that call card-lint or card-test, or that the last five cards on `scripts/card-lint.sh` carry, were run on the stand-in (`reg453.tsv`), and 40 exit 0. `scripts/card-check-contract-smoke.sh` and `scripts/shared-preflight-contract-smoke.sh` exit 1 there and on the base, so they are not Checks. They belong to cards 191 and 185, which never landed. Of the neighbours' Checks, these exit 0 on the stand-in and are left out because they test the template, the skills, the gate or the halt guards: `card-baseline-guidance-contract-smoke.sh`, `card-template-fields-smoke.sh`, `card-template-smoke.sh`, `contract-gate-end-marker-contract-smoke.sh`, `halt-guards-contract-smoke.sh`, `preparation-tiers-contract-smoke.sh`, `preparation-trial-contract-smoke.sh` and `run-design-batch-preparation-contract-smoke.sh`.
- **Residual risk:** A code span that wraps onto a second line does not protect a marker inside it. A Checks row is read as text, so a bare opening marker in a command there still hides what follows. `xargs <names git rm > out.log` cannot be told from a placeholder and is read as one. `<attempt 2>` is read as a redirection. A redirection with no space between its brackets, such as `sort <in>out`, is read as a placeholder, as before.
- **Preparation receipt:** Harness card. No Check needs the process table, the network or a browser. This card amends no frozen test. The parent records the cold read and usage.

## Out of scope

- The separate placeholder pattern in `criterion_commands`, which decides what card-test replays.
- The follow-ups in card 375's own Recovery log: a reading inside a command substitution, a bare list that wraps onto a second line, and `sh -c` with a quoted script.
- Card 375's and card 427's frozen tests, `templates/stage-card.md` and the skills.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker/verifier pair. The worker and verifier on card 427, one reader in the same script, measured 3,857,048 tokens, and one fixer round took 4,019,426 more. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

The worker and the verifier each run the Checks with `scripts/run-checks.sh --out FILE stage-cards/453-lint-reader-follow-ups.md`, FILE outside the deliverables, and repeat the same call while it exits 3. Record the revision and, for each Check, the command, exit and result line. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash, Git and Python 3. Everything runs offline in temporary repositories.

## Recovery log

- Fixer round 1, dispatched 2026-12-25T12:21:57Z on base dcc5dae119d33e09ed4de7f6e30d4799d167263f. Fixed from 1c5c73ad432910eb5a1c0357428b6eb562886bae (wip/453-lint-reader-follow-ups-attempt-1) in 0ac98b56d4408f390fccf6242ff75c5fc626f53a. The section heading reader ignored fence delimiters indented four or more spaces or a tab, allowing an opening HTML comment marker inside the fence to hide later headings.. Evidence in state/uat/453-lint-reader-follow-ups/fix/1/evidence.md.

## Amendment, 31 December 2026

The operator's tuning change, made in chat, alters the `neighbour-checks` note. The tests it lists stay ranked by how many neighbours carry them, it lists at most six for each claimed file and counts the rest, and it no longer asks for every test to be added to Checks. A card whose Preparation is `small` gets no note. The case `test_file_note` wanted the note to end `Add to Checks, or name on the card with the reason for leaving out.` It now wants `Rehearse these once before queueing. Add one to Checks only if it guards something this change could break.` Nothing else in the block changes.

Digest before: `sha256:b32e5e678048fdb585c5b7ee6844b4cfe8f9ae7e3be0207eef9e6630c6e8bd04`. Digest after: `sha256:4562f8557bf296d1e70a2d08ce9721f72a32afbb0ed108fe12c2ff77d6cbc2fd`.
