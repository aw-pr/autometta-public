# Stage card 245: The preparation meter keeps counting past the checkpoint

## Metadata

- **Authored:** 2026-12-08
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/245-prep-meter-continues
- **Proposal:** P-20261207-d015, P-20261206-5ad5
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Batch 245 to 254 design (docs/reviews/2026-12-08-batch-245-254-design.md), following the batch 236 to 244 pattern. Sol implements a bounded harness change; Opus, in the other family, checks the hook entry point and the guidance.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol (Codex, medium effort, read-only), pooled read of cards 245, 250, 246 and 247 on 8 December 2026. One material finding (card 246: the oracle did not accept a harness path as a seeding seam) and five minor ones were folded into the cards and oracles before queueing.

## Surfacing concern

The preparation meter falls silent once a chat passes 100% of its checkpoint, and it counts only from `prep-start`. Cat-herdr cards 42 to 45 reported about 1.3M at the checkpoint against a 9.45M receipt. Card 39's preparation read 4.9M tokens against a 250k checkpoint. Both overspends were seen only at admission. P-20261206-5ad5 was merged into P-20261207-d015 as one mechanism, and the operator approved it on 8 December: "meter keeps reporting past 100% at each further checkpoint multiple and says when it started late".

## Objective

Each chat sees a notice at 50% and at every further whole multiple of the checkpoint (100%, 200%, 300% and so on). When `prep-start` ran after the chat's transcript had already begun, the chat is told once, with the start of the uncounted span.

## Inputs (read these in your own context)

- `scripts/lib/prep-meter.py`, `scripts/lib/prep-usage.py`, `scripts/hooks/escalation-context.py`
- `scripts/prep-meter-contract-smoke.sh` (card 223's frozen smoke; must stay green)
- `scripts/prep-meter-continues-contract-smoke.sh` (this card's frozen oracle)
- `skills/autometta-card-review/SKILL.md`, section "Snapshot preparation usage"
- `docs/cost-log.md`, section "Preparation meter"
- `MANUAL.md`, the `prep-start` row of the command table

## Deliverables

1. `scripts/lib/prep-meter.py`: thresholds are 50% and then each whole multiple of 100% of the checkpoint, with no upper limit. A chat gets one line per newly crossed threshold, in ascending order, each in the existing form: it names the card, the measured tokens and the checkpoint, and the percentage followed by `%`. A threshold is never repeated in the same chat. The `prep-start` description and help say the meter reports at 50% and each multiple of the checkpoint.
2. `scripts/lib/prep-meter.py`: on the first threshold delivery to a chat (not the first hook; card 223 requires silence below 50% even when the transcript began earlier) whose transcript has a record timestamped before the meter's start, add exactly one extra line. It names the card, the timestamp of the transcript's first record and the meter's start instant (ISO 8601 UTC to at least the second), and says the span between them is not counted. The line carries no percentage. Later deliveries to the same chat do not repeat it. A chat whose transcript has no record before the start never sees it.
3. `skills/autometta-card-review/SKILL.md` ("Snapshot preparation usage"): replace "a line at 50% and 100%" with the new thresholds and the late-start line. At each checkpoint notice, the preparer takes a live `autometta prep-usage` receipt for the full scope rather than relying on the line (the d015 advice), and runs `prep-start` before the chat's first authoring turn.
4. `docs/cost-log.md` ("Preparation meter") and the `prep-start` row in `MANUAL.md`: describe the further multiples and the late-start line.

## Constraints

Path claims: `scripts/lib/prep-meter.py`, `skills/autometta-card-review/SKILL.md`, `docs/cost-log.md`, `MANUAL.md`.

- Card 223's frozen smoke `scripts/prep-meter-contract-smoke.sh` stays green unchanged: the 50% and 100% wording, a jump across both producing two lines, Codex deltas, subagent and cold-read sources, prep-stop, admission ending the meter, repository and subagent isolation, and escalations not being displaced.
- The meter still delivers nothing after `prep-stop` or admission, and nothing to subagents or forks.
- Do not change `scripts/lib/prep-usage.py` or the receipt format. Do not change the hook's 2-second receipt deadline.
- Keep the edit to the card-review skill inside "Snapshot preparation usage". Cards 246 and 247 edit other sections of the same file after this card lands.
- Baseline: 14 frozen contracts are red on the preparation base and excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). None of them reads this card's claimed files.

## Checks

- red: bash scripts/prep-meter-continues-contract-smoke.sh
- green: bash scripts/prep-meter-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/outlier-uncached-smoke.sh
- green: bash scripts/repo-hold-contract-smoke.sh
- green: bash scripts/wake-lease-until-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The green Checks after the frozen smoke are regressions that read the same files. The frozen oracle covers these cases, and they are the whole of the frozen coverage. `multiples`: crossing 50 and 100 together gives exactly those two lines; nothing below 200%; exactly one 200% line naming 203 of 100; no repeat; a jump to 403 gives exactly the 300% and 400% lines; nothing after `prep-stop`. `late-claude` and `late-codex`: a transcript with a record at 2020-01-01T00:00:00 before `prep-start` gets the 50% notice plus exactly one late-start line naming the card, that timestamp and the meter's start instant. The 100% delivery that follows in the same Claude chat has no late-start line. `in-time`: a chat whose transcript began after the start gets only the threshold line.
2. Card 223's frozen smoke passes unchanged.
3. The independent verifier checks the parts of deliverables 1 and 2 the oracle does not freeze: lines appear in ascending order, and the late-start line says the span is not counted, carries no percentage and gives UTC instants. It reads deliverables 3 and 4 against the rules above: further multiples, the once-per-chat late-start line, a live receipt at each checkpoint, and `prep-start` before the first authoring turn. It also confirms that the help text no longer says 50% and 100% only. These are the complete prose cases. Anything further the verifier finds goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/prep-meter-continues-contract-smoke.sh`
- **Assertions digest:** `sha256:4587dfef7a32e9b5e1e5cfdca651695ca66ff6597d5507ee9136aa92374134ba`
- **Oracle proof:** On dev `542f6e5`, `bash scripts/prep-meter-continues-contract-smoke.sh` exited 1 at "multiples: crossing 200%: expected only (200,) notices, got []". The 50% and 100% lines arrived first, which shows the real hook and meter ran. Per case: `late-claude` and `late-codex` failed with "expected one late-start line", having received only the 50% notice (the hook reached delivery). `in-time` passed, as the control should. Positive control: a 20-line scratch patch to `prep-meter.py` passed all four cases with card 223's smoke still green, and was then reverted. It is not part of the dispatch base.

## Out of scope

Changing what `prep-usage` counts, the receipt schema, the checkpoint default, or making the meter block anything. Metering from a chat's first turn automatically (the late-start line reports the gap; it does not close it).

## Budget

- **Preparation allowance:** 2.5M cache-inclusive tokens (design planning figure), including a share of the pooled cold read.
- **Worker wall-clock:** 35 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians 2.42M worker, 1.84M verifier). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and run under workspace-write. The smokes build disposable Git repositories and an isolated Autometta home under a temporary directory.

## Retired contract test, 10 December 2026

The operator removed the preparation checkpoint and its notices (P-20261208-2a9b, approved 10 December). This card's frozen smoke, `scripts/prep-meter-continues-contract-smoke.sh`, asserted those notices in nearly every case, so the orchestrator deleted it in the commit that added card 255. The surviving behaviour it pinned (the meter file, `prep-stop`, the end at queue insertion and undisturbed escalation delivery) is carried by `scripts/prep-meter-passive-contract-smoke.sh`. The Test file and digest above describe the smoke as it was when this card landed.
