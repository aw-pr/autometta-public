# Stage card 259: A limit refusal pauses to the reset, not for a blind hour

## Metadata

- **Authored:** 2026-12-10
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/259-limit-refusal-waits-for-the-reset
- **Proposal:** P-20261116-7e35
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254: a Codex worker and a Claude verifier, cross-family. A parser with exact cases and one new function in `scripts/tick.sh` needs care, not a frontier tier; worker effort is high because the time arithmetic has edges.
- **Open decisions:** none
- **Cold read:** GPT-6.2 Sol (Codex, read-only) on 10 December 2026, pooled with cards 258 to 261; nothing material; three minor points folded into Deliverable 5, the Oracle proof and Out of scope.

## Surfacing concern

When a provider refuses a role at its limit, `handle_limit_refusal` pauses the repo until the time `usage_limit_reset_epoch` reads from the refusal line, and for one hour when it reads none. The parser knows only Claude's `resets 1:10pm` form. Codex says `try again at 3:49 PM.` or `try again at Sep 12th, 2026 2:18 AM`, so every Codex refusal gets exactly 3,600 seconds: on 12 September a pause window ran from 1789158387 to 1789161987, and the queue redispatched into the same exhausted window. The parser also throws away the zone Claude's line names (`(Europe/London)`) and reads the time in the host's zone. An attending chat is then given a restart time that is not the reset, and the yolo skill tells it to work the real one out by hand.

## Objective

A limit refusal pauses the repo to the provider's stated reset whichever family refused. When the line states no time, the pause runs to the reset of the exhausted window in that family's fresh quota reading. Only with neither does it fall back to one hour.

## Inputs (read these in your own context)

- `scripts/usage-limit.sh`: `usage_limit_reset_epoch`, `USAGE_LIMIT_MAX_PAUSE_SECONDS`, `USAGE_LIMIT_RESET_GRACE_SECONDS`
- `scripts/tick.sh`: `handle_limit_refusal` and `record_pause_window` (near line 1072)
- `scripts/quota-window.sh`: `quota_refresh_tick` and the `AUTOMETTA_QUOTA_TICK_JSON` variable it fills
- `scripts/quota-window.py`: `claude_reset_time` (an existing zone-aware parser to model on)
- `docs/tick-loop.md`: the paragraph that begins `**Provider-limit refusal.**`
- `skills/yolo/SKILL.md`: the Session holds passage from "A session that runs out altogether" to "With carry-over agreed:"
- `scripts/limit-refusal-reset-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `scripts/usage-limit.sh`, `usage_limit_reset_epoch`:
   - Read `try again at <H:MM AM|PM>` as the next occurrence of that clock time in the host's zone, with the same 900-second grace the `resets` form has (a time just passed means now).
   - Read `try again at <Mon> <D>[st|nd|rd|th], <YYYY> <H:MM AM|PM>` as that instant in the host's zone.
   - For the `resets` form, honour an IANA zone named in parentheses after the time. With no zone named, the host's zone as today.
   - Every result stays capped at now plus `USAGE_LIMIT_MAX_PAUSE_SECONDS`. A line with no usable time still prints nothing.
2. `scripts/tick.sh`, new function `limit_refusal_pause_epoch <refusal-line> <family> [now_epoch]`, printing `<epoch><TAB><source>`:
   - `parsed` when `usage_limit_reset_epoch` gives a time.
   - Otherwise `reading` when the tick's quota reading for the family (`claude` or `codex`, from `AUTOMETTA_QUOTA_TICK_JSON`, a JSON string) has status `known` and a window with utilisation of 100 or more whose `resets_at` is in the future. Take the earliest such reset, capped like a parsed time.
   - Otherwise `fallback`: now plus 3,600.
   - An unknown or stale reading is never used, even if it lists an exhausted window.
3. `scripts/tick.sh`, `handle_limit_refusal`: take the family from the stage's worker or verifier identity, by role, and use the new function in place of the inline hour. Its log line names the source. `paused_until`, `paused_reason` and the `pause_windows` entry are written as before.
4. `docs/tick-loop.md`, the provider-limit refusal paragraph: state the order (the line's time, then the exhausted window's `resets_at` from a fresh quota reading, then one hour).
5. `skills/yolo/SKILL.md`, the passage named in Inputs: replace the sentence that a refusal with no parsed time gets a blind pause of exactly one hour with the same order, and say when the blind hour still happens (no time in the line and no usable reading). Where the restart-time bullet just below ("Take the restart time from the record") would now mislead, for a Codex refusal or a capped pause, correct it in the same edit; it sits after "With carry-over agreed:", outside the span the oracle reads.

## Constraints

Path claims: `scripts/usage-limit.sh`, `scripts/tick.sh`, `docs/tick-loop.md`, `skills/yolo/SKILL.md`.

- Keep the two prose passages where the oracle looks for them: the `docs/tick-loop.md` paragraph still begins `**Provider-limit refusal.**` and runs to the next line starting `**` or `#`; the yolo passage still sits between "A session that runs out altogether" and "With carry-over agreed:".
- Do not change `USAGE_LIMIT_PATTERN`, what counts as a refusal, the rewind bounds from card 168, or `budget_pause_until`.
- Do not re-read quota inside `handle_limit_refusal`. Use the reading the tick already holds.
- Existing behaviour that stays: the `resets` form with no zone, the 900-second grace, the six-hour cap, and a one-hour pause when nothing else is known.
- British English, no em dashes, none of the repo's banned words.
- Baseline: fourteen frozen contracts were red on 8 December and are excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). `escalations-and-yolo-guidance-contract-smoke.sh` reads the yolo skill and is one of them; its first failure ("233: 1: missing recovery log") must not change.

## Checks

- red: bash scripts/limit-refusal-reset-contract-smoke.sh
- green: bash scripts/usage-error-smoke.sh
- green: bash scripts/limit-refusal-keeps-work-smoke.sh
- green: bash scripts/repo-hold-contract-smoke.sh
- green: bash scripts/interrupted-spend-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's seven cases are the whole of its coverage.
   - `codex_time_only`: a time-only Codex line gives that clock time, now within the grace, and the cap when the next occurrence is beyond six hours.
   - `codex_full_date`: a dated Codex line, with or without the ordinal, gives that instant, capped when it is days away.
   - `claude_zone_honoured`: a named zone is used whatever the host's zone.
   - `existing_forms_unchanged`: the zoneless `resets` forms resolve as before and an impossible time prints nothing.
   - `reading_fallback`: the earliest exhausted window of the right family's known reading is used and capped; an unknown reading, no exhausted window or only past resets fall back to the hour; a parsed time wins over a reading.
   - `refusal_end_to_end`: `handle_limit_refusal` pauses a Codex worker's stage and a Claude verifier's stage to their own family's reset, records the matching pause window, names the source in the log, and pauses for an hour when there is no reading.
   - `docs`: the yolo passage no longer says a blind pause of exactly one hour and mentions the reading; the tick-loop paragraph mentions `resets_at` or the quota reading.
2. The independent verifier confirms from the diff against the recorded dispatch base that no file outside the Path claims changed, and runs `bash scripts/escalations-and-yolo-guidance-contract-smoke.sh` to confirm its first failure is unchanged from base. It reads deliverables 4 and 5 against the code and fails the stage on a statement the code contradicts. These are the complete cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/limit-refusal-reset-contract-smoke.sh`
- **Assertions digest:** `sha256:62631872f6ff56773d451fc923a7a516362eef600f9bd5485062478680f519e1`
- **Oracle proof:** On dev `1e84430`, each case run alone: `codex_time_only` exits 1 at "15:49 still ahead at 13:00: expected 1787582940, got nothing"; `codex_full_date` at "full date with ordinal, two hours ahead: expected 1789175880, got nothing"; `claude_zone_honoured` at "expected 1787573400, got 1787590800"; `reading_fallback` at "limit_refusal_pause_epoch is not defined"; `refusal_end_to_end` at "paused_until is the exhausted codex window's reset: expected ..., got ..." (now plus 3,600); `docs` at "skills/yolo/SKILL.md unexpectedly contains blind pause of exactly one hour". `existing_forms_unchanged` passes, as a regression guard should. Positive control: a stand-in implementation applied to a scratch copy passes all seven cases (re-run by the orchestrator on the final digest), and four of the five regression smokes in Checks stay green with it (`loop-policy-docs-contract-smoke.sh` was not re-run on the stand-in). Mutants of the stand-in: zone ignored fails `claude_zone_honoured`; cap dropped fails `codex_full_date`; the later of two exhausted windows and a stale reading each fail `reading_fallback`; the inline hour left in place fails only `refusal_end_to_end`.

## Out of scope

Clearing a pause early when a window resets (card 260). Holding one card instead of the repo (card 261). A clock time that the host's zone repeats or skips at a daylight-saving change (take whatever the platform's time conversion gives). A full date in the past, an unknown zone name, a null `resets_at` and a family other than the two: none is specified or tested, and each should fall through to the next source without an error. Lengthening the six-hour cap for weekly refusals.

## Budget

- **Preparation allowance:** none set. The preparation checkpoint was removed on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline. The oracle fixes its own clock and zone for the parser cases, sets the quota reading directly and switches live quota reads off. `refusal_end_to_end` is relative to the real clock, with a two-second tolerance on the fallback.
