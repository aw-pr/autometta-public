# Stage card 463: Card 212's smoke finds the command line on a busy host

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/463-command-line-read-survives-load
- **Source:** Backlog after the 24 December cutover. Found by the author of card 454, whose card-test met the fault on 24 December 2026.
- **Approval:** The operator, 2026-12-25T01:34:58Z, in the carding chat: "yep go with the recomendatons theh lets call it a day". This answered a list that named this card as waiting, with a recommended yes.
- **Capabilities:** testing
- **Path claims:** scripts/contract-gate-reliable-contract-smoke.sh, stage-cards/212-contract-gate-reliable.md, scripts/command-line-read-survives-load-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium effort for one given line and one note. Opus 5.6 independently compares the diff with this card. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 24 December 2026, read-only at `8113f133`. No blocking contradiction beyond the approval, since given. Folded in at the commit titled `card(463): record the operator's approval and fold in the cold read`: what `owners` does not establish is now four verifier probes.

## Surfacing concern

`scripts/contract-gate-reliable-contract-smoke.sh` is card 212's frozen test and a Check on cards 454 and 455. Its case `base-tip-in-command` pipes the rendered prompt into `grep -m1` under `pipefail`. `grep` leaves at the match, `printf` can then die of SIGPIPE, and the smoke reports that the prompt carries no command line. On 24 December 2026 it failed so once in the Codex sandbox on a busy host, after `line 216: printf: write error: Broken pipe`, and passed three times out of three when run alone. With a megabyte of text after the command line it fails every time. The fault is the one card 212 removed from the gate itself.

## Objective

`base-tip-in-command` finds the command line in a prompt of any size, and card 212 records the amendment.

## Inputs (read these in your own context)

- `scripts/command-line-read-survives-load-contract-smoke.sh` (frozen). Read it first.
- `scripts/contract-gate-reliable-contract-smoke.sh`, the case `base-tip-in-command`.
- `stage-cards/212-contract-gate-reliable.md`

## Deliverables

This card authorises one amendment to card 212's frozen block and nothing else in that block moves. The digest is exact, so copy the text exactly.

| Owning card | Smoke | Case | Digest before | Digest after |
| --- | --- | --- | --- | --- |
| `stage-cards/212-contract-gate-reliable.md` | `scripts/contract-gate-reliable-contract-smoke.sh` | `base-tip-in-command` | `sha256:f605c39d00387a15b168b7e31847e8b742c86beacce00cbab19d126404f547e1` | `sha256:2628916e52d605c6284ef9b06daaf3e5ac17ff724faae19c2c7508d8264262db` |

1. `scripts/contract-gate-reliable-contract-smoke.sh`: in the line that sets `command_line`, `"$(printf '%s\n' "$prompt" | grep -m1 '^- Command: ')"` becomes `"$(grep -m1 '^- Command: ' <<<"$prompt")"`. Old expectation: the first `- Command:` line of the prompt is found, unless the writer dies first. New expectation: it is found. The case still proves that a plain and a reassessed stage's prompt each carry a command line with `--base <dispatch base tip>`, and that a refusal of a reassessed stage never runs the base checker. No other assertion moves.
2. `stage-cards/212-contract-gate-reliable.md`: the `Assertions digest` line takes the digest after. At the end append a blank line, `## Amendment, <day> <month> <year>` with the date of the change, a blank line and a note. The note names card 463, the words on this card's Approval line in full, the smoke, the case, why the line moved, what the case still proves, and both digests. It ends the card.

## Constraints

- No condition, message or fixture in the smoke changes, and no other line of card 212.
- No product script changes. British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/command-line-read-survives-load-contract-smoke.sh large
- red: bash scripts/command-line-read-survives-load-contract-smoke.sh owners
- green: bash scripts/command-line-read-survives-load-contract-smoke.sh bites
- green: bash scripts/contract-gate-reliable-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all four Checks from the checkout root, one at a time. Each exits 0 after the change.

1. **Size does not decide.** Check 1, `large`: card 212's case passes with a megabyte of prompt after the command line.
2. **Nothing was given up.** Check 3, `bites`: the case still fails, with its own message, when the command line or its `--base` is missing. Check 4 passes.
3. **Only the line moved, and it is recorded.** Check 2, `owners`: the block has the digest after, card 212 declares it, ends with a dated note that quotes the approval, and is otherwise unchanged. The verifier compares the diff of the smoke with Deliverable 1, makes the four probes below, and runs `bash scripts/check-contract-test-gate.sh --verify-card stage-cards/212-contract-gate-reliable.md --base <dispatch-base-sha>`, which exits 0. `owners` does not establish what the probes ask, so each needs its own quoted evidence from the note, and a failed probe fails this criterion:
   - the note says why the line changed: the writer could die of SIGPIPE when `grep -m1` left at its match, and the smoke then missed a command line that was there;
   - it describes both guarantees the case keeps, as Deliverable 1 states them;
   - its heading carries the real date of the change, compared with the date the worker ran;
   - it quotes the words on this card's Approval line verbatim, in quotation marks.
4. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only the smoke and card 212 changed, apart from the harness's own records. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/command-line-read-survives-load-contract-smoke.sh`
- **Assertions digest:** `sha256:6bf5c55e4dbaf6d41423b66cb681821cc6a1875b8b6cc5bc87f66bcdf2d48f21`
- **Oracle proof:** At `f0ee1f6e` `large` exits 1 with card 212's own `the prompt carries no required-check command` after `printf: write error: Broken pipe`, and `owners` with `is not amended as card 463 lists`. `bites` is a control and passes there. All three pass on a scratch stand-in whose copy of this card had placeholder words on the Approval line. Ten altered stand-ins each turned red the case they should: a digest line, a note, its approval, its case name, a second heading or earlier text of card 212 wrong, another line of the block moved, a pipe into `sed` with an early exit, and a case that no longer looks for the command line or for its base. The logs are author scratch, not committed.
- **Regression list:** `scripts/contract-gate-reliable-contract-smoke.sh` exits 0 on the base and on the stand-in. No other pre-existing test runs it or pins its digest. This card gives no full-suite baseline.
- **Residual risk:** `owners` pins the new digest, so a later authorised amendment of card 212's block turns it red. It fails while the Approval line quotes nothing. Early readers elsewhere in the tree were not surveyed.
- **Preparation receipt:** Harness card. Seats, claims, digest pins, base red, stand-in and altered stand-ins done. Usage recorded by the parent.

## Out of scope

- The three smokes card 452 repairs. It replaces a pipe into an early reader with a here-string too, so the two agree.
- The gate, the spawner and every other case of card 212's smoke.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker/verifier pair, below the 2.4M measured for card 418, which wrote a new reader. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE stage-cards/463-command-line-read-survives-load.md` and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. The colours describe the base; the candidate must exit 0 on all of them. Record revision, command, exit and the printed result line for each. Missing evidence, a frozen block changed beyond the table or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash 3.2, Git and Python 3. Everything runs offline in temporary directories and no agent starts. Until the change is in, Check 4 can fail on a busy host for the reason this card repairs: run it again alone, and record both runs.
