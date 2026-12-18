# Stage card 336: Record a recurrence against an open proposal

## Metadata

- **Authored:** 2026-12-18
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/336-ledger-recurrence-event
- **Source:** Weekly review, 18 December 2026.
- **Proposal:** P-20261117-c530
- **Also closes:** P-20261211-cdcd
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 implements a bounded change to one shell script with an embedded Python reader, its schema and three prose surfaces. Opus 5.5 verifies from the other family, tracing the status rule through every reader. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 18 December 2026, pool-c.review, read-only without execution. Resolved: this card now owns the weekly-review column sentence, the frozen cases are named as coverage rather than the whole contract, empty evidence and a recurrence on an approved item are frozen, and the two remaining boundaries go to the verifier by name.
- **Path claims:** scripts/proposals.sh, schemas/proposals-ledger.json, skills/autometta-learning-log/SKILL.md, docs/learning-log.md, MANUAL.md, bin/autometta, scripts/ledger-recurrence-event-contract-smoke.sh, skills/autometta-weekly-review/SKILL.md

## Surfacing concern

The proposals ledger accepts evidence only on `proposed` and `dismissed`
events (`schemas/proposals-ledger.json` event enum; `scripts/proposals.sh`,
`EVIDENCE_EVENTS` and `LEGAL`). A chat that meets a known cause again has
to open a duplicate for the weekly review to merge, or writes the
recurrence in prose that no list shows (P-20261117-c530 cites the
contract-crawler incident and three such duplicates). Recurrence is what
the review ranks by, so it should be countable.

Status is "the newest event" in four places at the base, and each would
take a recurrence for a status unless changed: `latest[pid] = rec` in
`load_proposals` (it feeds the transition check and `match`), `.[-1].event`
in `list`, the stage column in `list` (the last `stage_id` of any event),
and `current_status` in the shell (`tail -1`, used only to test that an id
exists).

Separately, the learning-log skill's add template passes
`[--run <run-id>]`, and the schema accepts only `run-YYYYMMDD-HHMMSS` there,
the same defect card 271 fixed in the yolo skill (P-20261211-cdcd).

## Objective

A chat records a recurrence against an open proposal with one verb. The
event adds evidence, is counted in `list` and shown by `show`, is accepted
by `lint`, and never changes any proposal's status: it cannot reopen,
approve, card or close anything.

## Inputs (read these in your own context)

- `scripts/proposals.sh` (header usage, `NEEDS`, `EVIDENCE_EVENTS`, `LEGAL`, `validate`, `load_proposals`, `list_unlifted`, `current_status`, `transition`, the verb dispatch, the `list` jq filter)
- `schemas/proposals-ledger.json`
- `scripts/proposals-smoke.sh`
- `scripts/ledger-recurrence-event-contract-smoke.sh`
- `skills/autometta-learning-log/SKILL.md` (How to write it; Duplicates and recurrence)
- `docs/learning-log.md` (The record; One ledger, written from the tree that owns it)
- `MANUAL.md` (the `autometta proposals <verb> [args]` row)
- `bin/autometta` (the `autometta proposals` usage line)
- `skills/autometta-weekly-review/SKILL.md` (procedure step 1, the sentence on what `scripts/proposals.sh list` prints)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/proposals.sh`: a write verb
   `recur <id> --evidence REF[,REF] [--repo NAME] [--stage ID] [--run ID] [--note TEXT]`
   that appends one `recurred` event under the existing lock and lint, prints
   `<id> recurred`, needs the agent identity like every other write verb, and
   sits behind `guard_ledger_write` with the other write verbs. Add it to the
   header usage block. Implement the grammar table below in the embedded
   reader, in `list` and in `list_unlifted`. Bring the header sentence
   ("the newest event is the proposal's status") and the comment above
   `list_unlifted` (citations from proposed or dismissed events) into line
   with the table.
2. `schemas/proposals-ledger.json`: add `recurred` to the event enum and
   bring every description the table changes into line with it: the
   top-level description and the event description (newest event is the
   status), `evidence` (which events carry it and which cite an artefact as
   lifted), `stage_id`, `run_id`, `repo` and `note` (where they may appear).
3. `skills/autometta-learning-log/SKILL.md`:
   - In "Duplicates and recurrence", drop the sentence saying the ledger has
     no event that adds evidence. For a cause that is still open, show
     `autometta proposals recur` with its arguments, and say it adds
     evidence, is counted and never changes the status. Say that evidence
     citing a verifier artefact lifts its `HARNESS:` lines only when
     `--repo` names the repo the artefact came from; without `--repo` the
     citation is filed under the Autometta root's own name. Keep the guidance
     for a landed or rejected cause (record it again) and for the same thing
     twice in one session.
   - For P-20261211-cdcd, in "How to write it", the add template shows
     `--run run-YYYYMMDD-HHMMSS` in place of `--run <run-id>`. The bullet
     that describes `--run` says that a yolo log id is not a run id and
     belongs in `--evidence`.
   - Keep the "Which ledger." bullet's statement that a writer refuses, and
     keep `--capability orchestration`.
4. `docs/learning-log.md`: add a `recurred` row to the event table in "The
   record" (written by an orchestration chat with `recur`, carries evidence,
   legal from proposed, approved and carded, never changes the status). In
   the paragraph after the table, a line is lifted once a `proposed`,
   `dismissed` or `recurred` event under the same repo cites its artefact.
   Add `recur`, in backticks, to the list of write verbs that are refused
   outside the owning tree. Keep `--role orchestrator`.
5. `MANUAL.md` and `bin/autometta`: name `recur`, in backticks, in the
   `autometta proposals <verb> [args]` row of `MANUAL.md`. In the launcher's
   usage line `autometta proposals <add|...|lint>`, add `recur` between two
   other verbs, never first or last.
6. `skills/autometta-weekly-review/SKILL.md`: in procedure step 1, the
   sentence that says what `scripts/proposals.sh list` prints ("one per
   line: id, status, kind, stage and title") also names the recurrence
   count, as the last field after the title. Nothing else in that skill
   changes. Card 335 edits a different paragraph of the same step (it
   replaces the escalations census snippet and the sentence describing its
   output). Leave that census paragraph exactly as you find it, whichever
   card lands first.

## Constraints

Ledger grammar. A row is one rule, and every row binds the candidate. The frozen smoke covers each row; criterion 3 names the boundaries the verifier exercises by hand.

| Element | Rule |
|---|---|
| Event name | `recurred`. Verb name `recur`. |
| Required fields | `id`, `event`, `agent`, `recorded_at`, `evidence` (a non-empty list of non-empty strings). |
| Optional fields | `repo`, `stage_id`, `run_id`, `note`, written only when given. Their schema patterns apply. The fields that belong on `proposed` only stay refused. |
| Status | A proposal's status is the event of its newest line that is not `recurred`. Every reader uses this: the transition check, `list`, `match` and the existence test. |
| Legal from | proposed, approved, carded. Refused from rejected, merged, landed, dismissed and an unknown id, by the verb (exit 1, ledger byte-identical) and by `lint` on a hand-written line. |
| Next transition | Judged against the status, as if the recurrence were absent. Proposed, then recurred, then approved is legal. Proposed, then recurred, then carded is not. |
| `list` | Every line has six tab-separated fields: id, status, kind, stage, title, recurrence count. The first five keep their meaning. The count is the number of `recurred` events for the id, `0` when none. The stage field ignores a `stage_id` on a `recurred` event. |
| `show` | Prints every event for the id, recurrences included, oldest first. |
| `lint` | Accepts the event. The proposal count in its PASS line is unchanged by recurrences. |
| `unlifted` | Evidence on a `recurred` event cites a verifier artefact the same way evidence on `proposed` and `dismissed` does, under the event's `repo` (or the ledger root's own name when absent). |
| Write guard | `recur` is refused outside the owning tree exactly as `add` is, unless `PROPOSALS_LEDGER_PATH` is set. |

- Nothing under `scripts/lib/` and nothing in `scripts/tick.sh` changes.
  Claims closure at the base: every reader of the ledger goes through
  `scripts/proposals.sh` (`list`, `show`, `lint`, `match`, `unlifted`). The
  lifecycle hook (`scripts/hooks/escalation-context.py`) and the spawn
  scripts call `proposals.sh match`. No file under `scripts/lib/` reads the
  ledger.
- Do not edit `scripts/proposals-smoke.sh`; it must stay green as it is.
  In `skills/autometta-weekly-review/SKILL.md` change only the sentence
  named in deliverable 6.
- Never write `memory/proposals.jsonl`. Every test run sets
  `PROPOSALS_LEDGER_PATH` to a temporary file. Never rewrite or reorder an
  existing ledger line.
- Older builds. Measured at `69c2a725` on a temporary ledger holding one
  hand-written `recurred` line: `lint` fails on the event enum; `list` shows
  the status as `recurred` and drops the item from the open list; `match`
  exits 0 and returns no lessons at all (`[]`), so advice silently vanishes;
  and every write verb is refused, because `append_line` lints the whole
  ledger. Cutover order, after this card lands on canonical `dev` and before
  any chat records the first recurrence: refresh the Homebrew build
  (`scripts/install-homebrew-local.sh`, then `autometta check-build`) and
  bring any batch clone or linked worktree whose scripts read the canonical
  ledger up to the landed `dev`. This is an orchestrator step at landing,
  not a worker deliverable.

## Checks

- red: bash scripts/ledger-recurrence-event-contract-smoke.sh
- green: bash scripts/proposals-smoke.sh
- green: bash scripts/lesson-lookup-and-ledger-guard-contract-smoke.sh
- green: bash scripts/canonical-ledger-contract-smoke.sh
- green: bash scripts/orchestration-lessons-contract-smoke.sh
- green: bash scripts/live-lesson-lookup-contract-smoke.sh

## Acceptance criteria

The verifier checks each criterion except those declared in `Operator criteria`. Failure of any criterion assigned to the verifier is a failure of the stage.

1. Both seats run Check 1 from the checkout root. It must exit 0 on the
   candidate and print `PASS: 336-ledger-recurrence-event`. Its sixteen cases
   are the frozen coverage of deliverables 1 to 6, not the whole contract:
   the verb records on proposed, approved and carded items with exactly the
   given fields; it is refused on rejected, merged, landed, dismissed and
   unknown ids, without evidence or an agent, and with an empty or
   comma-only `--evidence` value, writing nothing; status, stage and the
   next transition are unchanged by a recurrence; `lint` accepts and refuses
   hand-written lines per the table, and a hand-written recurrence on an
   approved item lints and leaves it `approved`; `list` shows six fields and the count;
   `show` prints each recurrence; `match` keeps a lesson after a recurrence;
   `unlifted` treats recurrence evidence as a citation; a packaged copy
   refuses `recur`; usage, launcher, manual, doc table and schema name the
   event; the learning-log skill's two passages are updated; the
   weekly-review step 1 sentence names the recurrence count after the title
   and the step's other fixed text is still there; the checkout's ledger is
   unchanged.
2. Both seats run Checks 2 to 6. Each must exit 0 on the candidate, as it
   does on the base.
3. The verifier runs `git diff <dispatch-base-sha> --stat` and
   `git diff <dispatch-base-sha> -- scripts/proposals.sh schemas/proposals-ledger.json`
   with the recorded dispatch base. Only the Path claims may change, and the
   frozen block of Check 1 must match its digest. The verifier traces each
   grammar row to the changed lines. It fails the stage on any path that
   lets a `recurred` event set, reopen or close a status, on a reader that
   still takes the newest line as the status, or on an edit under
   `scripts/lib/` or to `scripts/tick.sh`. A Deliverables or grammar row the
   candidate violates fails the stage when the verifier shows it with a
   reproducing command, frozen case or not. The verifier exercises two rows
   by hand on a temporary ledger (`PROPOSALS_LEDGER_PATH` set, never the real
   one) and records the commands: `recur` with a malformed `--stage` (for
   example `Bad Stage`) or `--run` (for example `20261201-0900`) is refused
   and writes nothing (Optional fields row); and a hand-written `recurred`
   line carrying a field only a `proposed` event may carry (for example
   `title`) fails `lint` (Optional fields row).
4. The verifier reads the diff of `skills/autometta-learning-log/SKILL.md`,
   `docs/learning-log.md`, `MANUAL.md`, `bin/autometta` and
   `skills/autometta-weekly-review/SKILL.md` against deliverables 3 to 6,
   and fails the stage on any weekly-review change beyond the one sentence
   in deliverable 6. It also reads the two schema descriptions against
   the grammar table. It fails the stage on a statement the code
   contradicts, for example that a recurrence changes a status or may be
   recorded on a closed item, or that `--run` takes a yolo log id.

The frozen cases and the rows named in criterion 3 are the listed cases.
Anything else the verifier finds goes in `additional_findings` as a proposed
follow-up with its reproduction. It fails the stage only when it breaks a
listed case, a Deliverables or grammar row (shown with a reproducing
command) or another criterion.

## Contract test

- **Test file:** `scripts/ledger-recurrence-event-contract-smoke.sh`
- **Assertions digest:** `sha256:e09706c4a33e00fe1636232b342e8821aed52d80b1fe9f0215fa9357a584cb6b`
- **Oracle proof:** At `69c2a725`, `bash scripts/ledger-recurrence-event-contract-smoke.sh` exits 1 at `records_on_open: recur on P-... failed: proposals: unknown verb: recur`. Each case run alone at the base is red for its own reason: the verb cases at `unknown verb: recur`; `hand_lines` at the schema enum refusing `recurred`; `match_reader` at `match lost the lesson after a recurrence: []` after its control returned the lesson; `keg_guard` at its PROPOSALS_LEDGER_PATH control; `usage_and_docs` at the usage line; `skill_recurrence` at the old sentence; `skill_run_template` at `--run <run-id>`; `weekly_review_columns` at the five-field sentence. `empty_evidence` and `hand_approved` are red on the base at their controls (`unknown verb: recur`; the enum), so each was also shown red against a single-gate mutant of the stand-in: the reader accepting empty evidence strings fails `empty_evidence` at `--evidence [,]` accepted; `list` taking the newest line as status fails `hand_approved` at `changed approved to [recurred]`. The empty `--evidence ''` value has two gates (the verb's check and the reader's non-empty list), so removing only the verb check leaves the case green by design. `live_ledger_untouched` passes. A scratch stand-in of deliverables 1 to 6 passed every case. Removing the weekly-review sentence change or the step's final sentence fails `weekly_review_columns`. Each of 17 earlier mutants of it failed its targeted case, including: recurrence taken as the newest status; a permissive `recurred` status; stage taken from a recurrence; recurrence legal from closed items; no count column; a count of all events; unlifted ignoring recurrences; the guard skipping `recur`; stage and run dropped; evidence optional; recur writing `approved`; and each prose deliverable reverted.
- **Residual risk:** The older-build behaviour is documented, not tested. The cutover in Constraints is an orchestrator step. Only `--role orchestrator` is exercised for `match`; the worker, verifier and author roles share the same loader.
- **Preparation receipt:** Harness card. Shared exit-status baseline at `69c2a725`: 200 of 218 smokes exit 0, Checks 3 to 6 among them. Check 2 is not in that baseline; it exits 0 on the base when run alone and in the card-test replay. Seat check, claims closure, base red per case, stand-in green, mutant controls and regression rehearsal done in the lane. Rehearsal against the stand-in: `proposals-smoke.sh`, `lesson-lookup-and-ledger-guard`, `canonical-ledger`, `orchestration-lessons`, `live-lesson-lookup`, `claims-lessons`, `wake-owner-handoff`, `lesson-outcomes` and `lesson-receipts-core` all exit 0, as on the base. The parent records the cold read, both seat replays and preparation usage before queueing.

## Out of scope

- Every part of `skills/autometta-weekly-review/SKILL.md` other than deliverable 6, in particular the census paragraph of step 1, which card 335 edits.
- Converting existing duplicate proposals into recurrences, or rewriting any ledger line.
- Ranking `match` lessons or `list` order by recurrence count, a `list --status recurred` filter, and carrying recurrences across a `merge`.
- `scripts/proposals-smoke.sh`, the yolo and escalations skills, and anything under `scripts/lib/`.

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs under existing caps. Default fix rounds and loop allowance.

## Dispatch envelope

Run every Check from the checkout root and record the revision, command, exit status and last line of each. Record the dispatch base SHA. Confirm the frozen block of Check 1 is unchanged. Missing evidence, skipped criteria, an altered frozen block or a change outside the Path claims fails acceptance. Put unrelated findings in `additional_findings`.

## Family-specific notes

None. The smokes are offline and give themselves disposable `HOME`, `AUTOMETTA_HOME` and `PHAT_CONTROLLER_HOME` directories and temporary ledgers. No network or provider access is needed.
