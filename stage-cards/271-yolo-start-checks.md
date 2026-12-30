# Stage card 271: The yolo skill carries the start checks and unattended lessons from nine runs

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/271-yolo-start-checks
- **Proposal:** P-20261118-1366, P-20261127-a9c1, P-20261130-d99a, P-20261210-6dfe, P-20261125-8181, P-20261117-a1b1, P-20261123-1c68, P-20261117-9eaa
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254 and card 254: a Codex worker and a Claude verifier, cross-family. Skill text only, so no reason for a frontier tier.
- **Open decisions:** none
- **Cold read:** GPT-6.2 Sol (Codex, read-only), pooled read on 11 December 2026. Decisions: the card's open decisions 1, 2 and 3 already covered them; decision 4 now answered the already-dispatched case and the one-prompt question, and deliverable 2 says the same. Hold authority: the yolo skill authorises a chat-placed hold only for red checks and the escalations skill says to leave a working fix loop alone, so the 6124 wording was taken out of the deliverables (6 now adds nothing), its oracle case removed, and the question put to the operator as a policy widening; criterion 2 fails a stage that adds it. Evidence gaps (minor): power and timing cases now pin steps 4 and 2, the failure-cap case requires `consecutive_failures`, and a renamed `--run` is given to the verifier in criterion 2. No Check needs host process inspection or timing.

## Surfacing concern

Nine yolo proposals, each recorded from an unattended run, ask for the same kind of change: something the attending chat should check before the operator leaves, or a step it had to reason out alone. From the proposal records and the yolo logs they cite:

- fin-ops, 17 November (log `20261117T1914Z-fin-ops`, entry 6): the lid was closed at 23:36 and the host slept despite an idle-sleep assertion. The tick and the backstop stopped for 26 minutes. The chat reasoned out holding `caffeinate -s` with no guidance (P-20261118-1366).
- autometta, 27 November (`20261127T1723Z-autometta`, header and entry 2): the start questions were put after card 194 was queued and dispatched and were answered about eleven hours later. A failure sat unworked meanwhile, and the 09:00Z stop default had already passed when the answer came (P-20261127-a9c1).
- emergence-lab, 30 November (`20261129T1826Z-emergence-lab`, entries 8 and 9): the run sheet expected a consecutive-failure cap of eight, the budget file held three, and a 32-card run halted on `failure-cap` 87 minutes in (P-20261130-d99a).
- contract-crawler, 10 December: according to the proposal record, a 22:00 nightly scorer shares the Claude session with card workers, and nothing prompted the question at the start. The cited log does not record the scorer itself (P-20261210-6dfe).
- promo-flow, 25 November (`20261125T0715Z-promo-flow`, entry 5): the skill's proposal template passes `--run <run-id>`, and the ledger refuses a yolo log id there. `schemas/proposals-ledger.json` accepts only `^run-[0-9]{8}-[0-9]{6}$` (P-20261125-8181).
- cat-herdr, 8 December (`20261208T2228Z-cat-herdr`, entry 6): a card defect was classed as implementation, the tick opened a fix loop, and the only way to stop the fixer was `autometta hold`, which the skill does not name for this (P-20261208-6124). Placing that hold alone was not authorised; the operator has since said yes, for a follow-up card (see Constraints), so this card carries no wording for it.

Three were found partly done. P-20261117-a1b1: the skill already prefers native timers and asks for the fire time to be read back (Session holds); what is left is that a `launchctl submit` job restarts after it exits, so a timer outside the harness needs a single-delivery and cleanup check (`20261116T1828Z-fin-ops`, the entry recording the probe cleanup). P-20261123-1c68: `templates/launchagent.plist.tpl` and the installer already set `AbandonProcessGroup`; what is left is guidance that a temporary runner must show a harmless child outliving its parent before it is relied on (`20261122T1658Z-emergence-viewer`, entry 13). P-20261117-9eaa: the verifier-only `evidence` route already exists in `autometta-escalations`, and the yolo Standing authority already allows handing over missing evidence; what is left is that orchestrator-owned acceptance work finished while a verifier runs is not found by that verifier, so it needs an explicit evidence index (`20261116T1955Z-contract-crawler`, section 6 and the 06:23Z entry).

This card is wording only. It adds no script, verb or cap. Four of the proposals touched policy; the operator decided them on 11 December 2026 (see Constraints). The one authority it adds is the operator-approved `caffeinate -s` in deliverable 1.

## Objective

`skills/yolo/SKILL.md` carries eight of the nine lessons as guidance (P-20261208-6124 is left for a follow-up card): a power check and two new start questions (consecutive-failure cap, scheduled work on the host) before the operator leaves, the start questions asked before queueing with time defaults recomputed on a late answer single-delivery checks for a timer outside the harness, a proof before relying on a temporary runner, an evidence index for work finished while a verifier runs, and a proposal template the ledger accepts. The only new thing the chat may do is hold a bounded `caffeinate -s` the operator agreed at the start prompt.

## Inputs (read these in your own context)

- `skills/yolo/SKILL.md` (Before the operator leaves, Standing authority, Deciding alone, Session holds, Recording what the run taught)
- `skills/autometta-escalations/SKILL.md` (the verifier-only `evidence` route and its evidence file; read only)
- `docs/tick-loop.md` (Operator hold: `autometta hold REPO --at`, and that a hold stops fixer starts; `consecutive_failure_cap`)
- `schemas/proposals-ledger.json` (the `run_id` pattern)
- `schemas/budget.json` (`consecutive_failure_cap`, `consecutive_failures`)
- `templates/launchagent.plist.tpl` (`AbandonProcessGroup`)
- `scripts/yolo-start-checks-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

All in `skills/yolo/SKILL.md`. The step numbers 1 to 6 under "Before the operator leaves" stay as they are; add text inside the existing steps.

1. **Power check (P-20261118-1366)**, inside step 4, "Check that events can reach you": read `pmset -g` and `pmset -g assertions`; say that an idle-sleep assertion (Amphetamine, `caffeinate -i`) does not survive closing a laptop lid, and that a sleeping host stops the tick and the backstop and makes an agent in flight read as a stall; tell the operator and agree before they leave how the host stays awake until the stop time. Then say the chat may itself hold `caffeinate -s`, within three bounds stated in the same sentence as `caffeinate -s`: only when the operator agrees at the start prompt, bounded by `-t` to the seconds left until the stop time, and logged (process id and end time). Without that agreement the chat never holds a sleep assertion itself.
2. **When to ask (P-20261127-a9c1)**, inside step 2: ask the start questions before the first dispatch, and before queueing when this chat also queues the run; when the answers arrive, recompute each time-based default (the stop time, the session resets before it) against the clock and confirm again any that has passed. That reconfirmation is part of the same exchange before the operator leaves; if the operator has already gone, the existing "Run yolo, I'm off" defaults apply, computed from the current time. Leave the frontmatter description unchanged.
3. **Failure cap (P-20261130-d99a)**, a new start-question bullet in step 2: the `consecutive_failure_cap` and current `consecutive_failures` from `<repo>/state/budget.json`, compared with the run sheet when there is one, saying how many failures in a row the queue can absorb before a `failure-cap` halt, with a mismatch warned in the start report. Say nothing about whether a reassessment counts as another failure (decided: it counts once per stage, a tick matter for its own card).
4. **Scheduled work (P-20261210-6dfe)**, a new start-question bullet in step 2: name any scheduled job on the host that needs the same Claude session before the stop time, and offer `autometta hold <repo> --at <UTC time>` ahead of it. If the operator says yes, step 3 applies it like the other answers.
5. **Proposal template (P-20261125-8181)**, in "Recording what the run taught": remove `--run <run-id>` from the `proposals.sh add` template and say why: the ledger accepts only a queued run id of the form `run-YYYYMMDD-HHMMSS` there (a stage's `run_id` in `state/state.yaml`), and the log id already sits in `--evidence`. Keep `--evidence`.
6. **Open fix loop (P-20261208-6124): no text in this card.** Do not tell the chat to place a hold, or take any other step, to stop or park a fix loop. The operator approved that hold for a follow-up card, not this one (see Constraints).
7. **Timer outside the harness (P-20261117-a1b1 remainder)**, in step 5 or Session holds: a timer the operator set up or asked for outside the harness (for example a `launchctl submit` job) is not one-shot by itself, because launchd restarts a submitted job after it exits. Read back its absolute fire time when armed, check after that time that it delivered once and was removed, and log both.
8. **Temporary runner (P-20261123-1c68 remainder)**, a bullet or paragraph in "Deciding alone", or a paragraph in step 4 or after the Standing authority bullets: a runner other than the fleet tick, set up by the operator for the run, is not relied on until a harmless child process has been shown to write evidence after its parent exits. Name `AbandonProcessGroup` in the fleet template as the reason, and say that creating a runner is not the chat's; dispatch stays with the tick.
9. **Evidence index (P-20261117-9eaa remainder)**, a paragraph in "Standing authority" after its four bullets: orchestrator-owned acceptance work finished while a verifier is running does not reach that verifier. Write an evidence index under `state/uat/<stage>/` naming each artefact and the criterion it serves, log its path, and if the verifier fails that criterion for missing evidence, hand the index over through the verifier-only `evidence` route and reassess, rather than spending an implementation attempt.

## Constraints

Path claims: `skills/yolo/SKILL.md`.

- Decided by the operator on 11 December 2026 ("yes to all, yes to 16, yes to 18"):
  - P-20261118-1366, YES: the attending chat may itself hold a time-limited `caffeinate -s`, only when agreed at the start prompt, bounded by `-t` to the stop time, and logged. Deliverable 1 writes this.
  - P-20261130-d99a: a failed reassessment of the same stage counts once per stage. That is tick behaviour for its own card; this card adds only the admission check.
  - P-20261208-6124, YES, for a follow-up card: an unattended chat may place `autometta hold <repo>` to park a stage whose open fix loop it classes as a card defect, only when nothing else in the queue can move, with the hold logged, left in force for the operator and `autometta release <repo>` named at hand-back. A per-stage park verb only if the weekly review sees the case again. This card carries no hold wording, and criterion 2 fails a stage that adds it.
  - P-20261127-a9c1, as recommended: ask before queueing when the same chat queues; recompute stale time defaults on a late answer and reconfirm in the same exchange before the operator leaves; for a run already dispatched the answers apply from the next start, and nothing in flight is stopped; once the operator has gone the "Run yolo, I'm off" defaults apply, computed from the current time. The chat places no hold while answers are pending, and the description keeps "run already queued".
- No other authority change. The Hard stops "Never" list, the Deciding alone table, the Halts table and the four Standing authority bullets stay word for word; the oracle's `scope_unchanged` case hashes each of them. New Standing authority text goes in a paragraph after the bullets, not in a bullet. Deliverables 7 and 8 describe checks on something the operator set up; they must not read as permission for the chat to create a timer, a runner or any dispatch outside the tick.
- Add no row to the Deciding alone table. Card 254's frozen case `chat_amend_still_parked` requires exactly one table row matching "card defect".
- Keep steps 1 to 6 numbered as they are: "step 4" is cited from "Run yolo, I'm off" and "Hand over a long attendance". Keep "the ceiling is ten", `autometta hold <repo> --on-next-pause` and "across the gap" (frozen by 232 and 233), the passage from "A session that runs out altogether" to "With carry-over agreed:" (frozen by 259), "holds the card" (261), a reserve pause "cleared early" (260), `--lease-until`, `[AUTOMETTA_CHECKIN]` and "I'm off" (wake-lease-until), and `--on-next-pause` with `autometta release` (repo-hold).
- Do not edit `skills/autometta-learning-log/SKILL.md`. Its template carries the same `[--run <run-id>]`; that is a follow-up, not this card.
- `skills/autometta-escalations`, `skills/autometta-requeue`, `skills/autometta-card-review` and `skills/autometta-oracle` are out of scope.
- British English, no em dashes, no banned vocabulary (the repo's prose rules). Relative paths only.
- Baseline: 14 frozen contracts are red on the preparation base and excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). `escalations-and-yolo-guidance-contract-smoke.sh` reads this skill and is red on base at "233: 1: missing recovery log". Its first failure must not change.

## Checks

- red: bash scripts/yolo-start-checks-contract-smoke.sh
- green: bash scripts/yolo-amend-and-upgrade-docs-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/repo-hold-contract-smoke.sh
- green: bash scripts/honest-budget-limits-contract-smoke.sh
- green: bash scripts/limit-refusal-reset-contract-smoke.sh
- green: bash scripts/quota-hold-next-card-contract-smoke.sh
- green: bash scripts/quota-pause-clears-early-contract-smoke.sh
- green: bash scripts/wake-lease-until-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's ten cases are the whole of its coverage. Each case also runs a near-miss fixture inside the frozen block and requires it to be rejected. A "passage" is one numbered step, one bullet or one prose paragraph; the named terms must all fall in one passage.
   - `power_check`: step 4 of "Before the operator leaves" names `pmset`, `pmset -g assertions`, a lid, an idle-sleep assertion, staying awake, the stop time, the operator and `caffeinate -s`; a sentence naming `caffeinate -s` names `-t`, the start prompt and the stop time; and step 4 says it is logged. In-block fixtures with an unbounded `caffeinate -s` (no `-t`) and one not agreed at the start prompt are rejected.
   - `ask_before_queueing`: step 2 of that section names the start questions, asking before queueing, recomputing, the stop time, a default that has passed or gone stale, and confirming.
   - `failure_cap_at_admission`: one bullet of that section names `consecutive_failure_cap`, `consecutive_failures`, the run sheet, `failure-cap`, how many failures the queue can absorb, and a warning in the start report.
   - `scheduled_job_question`: one bullet of that section names a scheduled job, the session, the stop time, `autometta hold` and `--at`.
   - `proposal_template_run`: the one `proposals.sh add` template in "Recording what the run taught" keeps `--evidence` and no longer carries `--run <run-id>`; if it keeps `--run` at all, the section names the `run-YYYYMMDD-HHMMSS` form.
   - `one_shot_timer`: one passage in "Before the operator leaves" or "Session holds" names `launchctl submit`, a restart, delivering once, removal or cleanup, the fire time and the operator.
   - `temporary_runner`: one passage in "Before the operator leaves", "Standing authority" or "Deciding alone" names a runner, a harmless child, the parent exiting or ending (or the child outliving it), `AbandonProcessGroup` and the tick.
   - `evidence_index`: one prose paragraph or bullet of "Standing authority" names an evidence index, a verifier that is running, `state/uat/`, a criterion, the `evidence` route or reassessment, and an implementation attempt.
   - `steps_kept`: "Before the operator leaves" is numbered 1 to 6 with its six step leads, and step 4 still holds `wakeups.sh enable`.
   - `scope_unchanged`: the Hard stops "Never" list, the Deciding alone and Halts table rows, the four Standing authority bullets (leads and text) and the description's "with a run already queued" are unchanged from base.
2. The independent verifier reads deliverables 1 to 9 against the skill text and fails the stage when any of them grants the chat something it could not do before: holding a sleep assertion outside the three bounds in deliverable 1, placing a hold while the start answers are pending, placing a hold or taking any other step to stop or park an open fix loop, creating a timer or runner, or dispatching outside the tick. It checks deliverable 5's statement against `schemas/proposals-ledger.json`, deliverable 4's against `docs/tick-loop.md` (the `--at` cutoff form) and deliverable 9's against the verifier-only `evidence` route in `skills/autometta-escalations/SKILL.md`, and fails the stage on a false statement. It also fails the stage if the `proposals.sh add` template keeps a `--run` argument under any placeholder name without naming the `run-YYYYMMDD-HHMMSS` form beside it. It runs `bash scripts/escalations-and-yolo-guidance-contract-smoke.sh` and confirms the first failure is unchanged from base. These are the complete prose cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/yolo-start-checks-contract-smoke.sh`
- **Assertions digest:** `sha256:325d32b1cbc5665d701530a14127fd8bdbc5ba976331999f5749c94bd36192b0`
- **Oracle proof:** On dev `08131bb`, with `AUTOMETTA_HOME` exported to a temporary directory, the full run exits 1; each case run alone gives:
  - `power_check` at "step 4 power check: no single passage names /pmset/".
  - `ask_before_queueing` at "step 2: the passage naming /start questions/ lacks /before[^.]{0,40}queu/".
  - `failure_cap_at_admission` at "no single passage names /consecutive_failure_cap/".
  - `scheduled_job_question` at "no single passage names /scheduled/".
  - `proposal_template_run` at "the template still passes --run <run-id>".
  - `one_shot_timer` at "no single passage names /launchctl submit/".
  - `temporary_runner` at "no single passage names /runner/".
  - `evidence_index` at "no single passage names /evidence index/".
  - each of the eight above exits 1; `steps_kept` and `scope_unchanged` exit 0, as regression guards should.

  Each near-miss fixture was checked to be rejected for its own reason (for example `power_check`'s at "lacks /\blid\b/", the template's at "still passes --run <run-id>"), and mutants of the base skill with a renumbered step, a removed "Never" bullet, an edited table row, an edited Standing authority bullet, the power check moved to step 5, a failure-cap bullet without `consecutive_failures`, and the stand-in's `caffeinate -s` sentence with `-t` removed, with the start-prompt agreement removed, or with its logging removed were each rejected. The proposal's own wording ("while verification is running", "parent job ends") was checked to be accepted. A stand-in edit of the skill outside the repo, written to deliverables 1 to 9 (6 adding nothing), passed all ten cases and every green Check above; `escalations-and-yolo-guidance-contract-smoke.sh` stayed red at "233: 1: missing recovery log".

## Out of scope

Any change to the tick, `failure-cap` counting, `autometta hold` or a new per-stage park verb. Any authority for the attending chat beyond deliverable 1's bounded `caffeinate -s`, including the fix-loop hold the operator approved for a follow-up card. The frontmatter description. `skills/autometta-learning-log/SKILL.md`'s template. `templates/launchagent.plist.tpl` and the installer.

## Budget

- **Preparation allowance:** none set. The preparation checkpoint was removed on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and read only files in the worktree; the oracle exports its own temporary `AUTOMETTA_HOME` and `PHAT_CONTROLLER_HOME`.

## Amendment, 25 December 2026

Card 456 (P-20261224-29d2) changes three passages of `skills/yolo/SKILL.md` that this card's `scope_unchanged` case pins by hash: the Awaiting integration and Card defect rows of the table in Deciding alone, and the first bullet of the Never list in Hard stops. `DECIDING_ROWS_SHA` and `NEVER_SHA` take the hashes of the new text. The case still proves that neither the table nor the list changes unnoticed. Nothing else in the block changes.

Digest before: `sha256:06f5f7cc5758264f23c978781e7c7c1bf4a731525488e4b09d98951ea18552fc`. Digest after: `sha256:d16b594583e8fabae4c8cc4a8b7a93f21f2f612b8e229de34bd5045cbad2ef31`.

## Amendment, 25 December 2026

Card 457 (P-20261224-1ac0) changes one bullet of the Never list in Hard stops of `skills/yolo/SKILL.md`, which this card's `scope_unchanged` case pins by hash: a verifier that Landing conflicts allows, at most two per landing, is now an exception to dispatching outside the tick. `NEVER_SHA` takes the hash of the new text. The case still proves that the list does not change unnoticed. Nothing else in the block changes.

Digest before: `sha256:d16b594583e8fabae4c8cc4a8b7a93f21f2f612b8e229de34bd5045cbad2ef31`. Digest after: `sha256:402b581ec1eef2f7a98a9af2208d1d7e0e36439c0d0a1f1e21bfb6cb76e55723`.

## Amendment, 27 December 2026

Card 479 (P-20261122-abed) changes two passages of `skills/yolo/SKILL.md` that this card's `scope_unchanged` case pins by hash: the Card defect row of the table in Deciding alone and the first bullet of the Never list in Hard stops, for a card wording fix the operator allows at the start prompt. `DECIDING_ROWS_SHA` and `NEVER_SHA` take the hashes of the new text. The case still proves that neither the table nor the list changes unnoticed. Nothing else in the block changes.

Digest before: `sha256:402b581ec1eef2f7a98a9af2208d1d7e0e36439c0d0a1f1e21bfb6cb76e55723`. Digest after: `sha256:325d32b1cbc5665d701530a14127fd8bdbc5ba976331999f5749c94bd36192b0`.
