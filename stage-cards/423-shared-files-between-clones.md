# Stage card 423: A card is compared with the other clone's cards before it is queued

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/423-shared-files-between-clones
- **Source:** Weekly backlog, 23 December 2026. Carded on the operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261223-9b14
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 422-merged-checks
- **Scope:** scripts/card-lanes.sh, skills/autometta-run-design/SKILL.md, scripts/shared-files-between-clones-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium effort for one read-only option in an existing script and one passage. Opus 5.6 checks its precision from the other family.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `46037187`. Findings folded in at the commit titled `card(423): fold in the cold read`.

## Surfacing concern

Two build clones ran at once on 22 and 23 December 2026. The only rule between them was that no file may be claimed in both. Card 354, in one clone, listed `scripts/spawn-verifier-panel.sh` under Inputs as a file that "must keep [its] behaviour". Card 394, in the other, claimed that file. Neither card broke the rule, and nobody compared them. The clash showed as a red only on the merged tree, after 40 cards had landed (`P-20261223-c0c0`). Cards 373 and 392 also both claimed `docs/lessons.md`, so the rule itself was not kept.

## Objective

Before a card is queued in one clone, one command lists every file on which it and the other clone's cards meet.

## Inputs (read these in your own context)

- `scripts/shared-files-between-clones-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-lanes.sh`. The Python sits inside single quotes, so it holds no single quote itself.
- `scripts/card-lanes-contract-smoke.sh`: what card 313 froze, to read only.
- `skills/autometta-run-design/SKILL.md`: section 4, the part on two build clones from card 422.

## Deliverables

1. `scripts/card-lanes.sh`: `bash scripts/card-lanes.sh --shared CARD OTHER...`, as below. The usage text names it.
2. `skills/autometta-run-design/SKILL.md`, section 4, in the part on two build clones: before a card is queued while the other clone has a batch, run this. Keep a file that both change in one clone. For any other row, run the Checks of the card that relies on the file against the change before queueing, or queue both cards in the same clone.

| Term | Meaning |
| --- | --- |
| The other cards | Every `stage-cards/*.md` in each OTHER whose file name is not in the directory that holds CARD |
| Changes | A path in `Path claims` or `Scope`, both comma-separated |
| Relies on | A path anywhere in the text of `## Inputs`, in backticks or not, or in a command under `## Checks`. A trailing line number is not part of it. HTML comments and other sections are not read. |
| Meet | The same path, or a file under a directory that the other side names. A longer name that begins the same is another file. |

A path is a run of letters, digits, `.`, `_`, `-` and `/`; a leading `./` or a trailing `/` makes no difference. A path with a space is not supported. A card with both `Path claims` and `Scope` has both read.

Each row is one file, one `where` and one direction, with every card it concerns. A file that a card names in both Inputs and Checks, or both changes and relies on, therefore has a row for each:

| Key | Value |
| --- | --- |
| `file` | The path, the longer one when a directory and a file meet |
| `where` | `Path claims` when both change it. Otherwise `Inputs` or `Checks`, where the card that relies on it names it. |
| `changed_by`, `used_by` | Lists of stage ids, sorted. CARD is `changed_by` in a `Path claims` row. |

It prints one JSON object, `{"mode": "shared", "card": ..., "rows": [...]}`, and exits 0 with or without rows. An absent card or an OTHER without `stage-cards/` is refused with exit 1, and so is a card that is not readable UTF-8 text. The message has the form of the script's other refusals, `card-lanes: <reason> <detail>`. Too few arguments print the usage and exit 2.

## Constraints

- Report only. It writes nothing, reads no queue state and refuses no card.
- The planning and `--create` forms stay as they are.
- A file that both cards only read is not a row.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/shared-files-between-clones-contract-smoke.sh
- green: bash scripts/card-lanes-contract-smoke.sh control
- green: bash scripts/card-lanes-contract-smoke.sh plan
- green: bash scripts/card-lanes-contract-smoke.sh create
- green: bash scripts/card-lanes-contract-smoke.sh refuse
- green: bash scripts/card-lanes-contract-smoke.sh safety
- green: bash scripts/run-design-modes-contract-smoke.sh
- green: bash scripts/run-design-batch-preparation-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh
- red/green after 422-merged-checks: bash scripts/merged-checks-contract-smoke.sh skill

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The clash of 23 December is found from either side (P-20261223-9b14).** `the_real_pair`, built from the lines of cards 354 and 394.
2. **Every meeting has its row.** `both_change`, `directories`, `groups_cards` and `overlap`.
3. **Nothing else is.** `silent`.
4. **It refuses what it cannot read, and its other forms are unchanged.** `refuses` and Checks 2 to 6.
5. **The reader meets it before queueing and knows what a row asks.** `skill`. The verifier quotes the passage.
6. **The real cards.** The verifier copies `stage-cards/354-verifier-host-access.md` into one temporary directory's `stage-cards/` and `stage-cards/394-panel-cleanup-without-process-listing.md` into another's, runs the command on them, and finds a row for `scripts/spawn-verifier-panel.sh`.
7. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short --untracked-files=all` for uncommitted work, new files included. Only files under Scope changed, and in the skill only the added passage. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/shared-files-between-clones-contract-smoke.sh`
- **Assertions digest:** `sha256:bcb9fbe941e6d9d243c3bede7b694d881c9fc4d8fa9af2c94a3ff45e7dd46be1`
- **Oracle proof:** Red was proved on `7c1cc006`, and again on the build clone's dev at `4bc39495`, both without the prerequisite card 422: Check 1 exits 1 with `the_real_pair: exit 1, expected 0: card-lanes: invalid-source '--shared'`. Every other case is red the same way, `skill` on its missing passage. All eight pass on a disposable stand-in built on card 422's, on the host and in the Codex worker sandbox (`n423.log`). Twenty-three altered stand-ins each turned their named case red, among them one that compares in one direction only, one that matches a longer name, one that reads the whole card, one that merges a file's places into one row and one that leaves a file behind (`mut423d.log`). The five cases of `scripts/card-lanes-contract-smoke.sh` pass on that stand-in (`lanes423.log`). The 47 existing smokes run on an earlier form of the stand-in, which also held the later cards of the chain, had the same exit there as on the base (`regall.log`): all 0 except `scripts/card-check-contract-smoke.sh`, `scripts/shared-preflight-contract-smoke.sh` and `scripts/verifier-host-access-contract-smoke.sh`, which exit 1 on both and are not Checks, and two lint fixtures that went red on an earlier form of card 429, which is not part of this card. The logs and the stand-in are author scratch, not committed.
- **Residual risk:** It knows only what a card names. A test that reaches a file through another script is found only if its card lists that file. A card that both clones hold is taken as shared history and skipped. A card that names a whole directory such as `scripts/` under Inputs gets a row for every file the other cards change in it. A row is a prompt to look, not a proof of a clash. Run back over the 40 cards of the last batch, each card of one clone against all of the other's, it gave 20 rows for 22 cards, with none for 10 of them (`noise/out.jsonl`, author scratch, not committed).
- **Preparation receipt:** Harness card. Seats checked: no Check needs the process table, the network or a browser. Readers of the skill and callers of the script searched for. Base red, stand-in green on both seats, altered stand-ins and existing smokes recorded above. The parent re-proves on the base that holds card 422. Usage recorded by the parent.

## Out of scope

A lint finding or a queue refusal from a row. Comparing cards within one clone. Following a script to the scripts it calls. Repairing the panel case, which card 413 does.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, from 2.8M measured for card 377 and 3.3M for card 369 (small script and skill edits with the same pairing). Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git and Python 3. Everything runs offline in temporary directories. For these Checks and criteria, do not run the command on the live checkout or on a build clone. Its users will.
