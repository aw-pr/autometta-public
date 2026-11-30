# Verifier false-PASS rate, by original verifier model

Card 204, a by-hand experiment run on 30 November 2026. Question: how often does a frontier verifier, re-reading a stage that already passed, find a real defect the original verifier missed?

## Method

1. Sample: from the trailers `Autometta-Verifier:` on landing commits on `dev`, the six most recent autometta stages whose verifier was Claude Sonnet 5.5 and the six whose verifier was Claude Opus 5.5. Each card has a frozen contract test with a recorded digest. 199 and 199a were skipped as already scrutinised.
2. Re-read: one fresh Codex GPT-6.2 Astra verifier per stage, `model_reasoning_effort=high`, `--sandbox workspace-write`, subscription route, run through `op-fetch`. The working tree was a shared clone checked out at the landing commit (the landed, committed tree). The card was the card as at landing. The prompt was `templates/verifier-prompt.md` as it is today, with a family-specific note: read-only intent, landed tree rather than a dirty tree, rule 11 applies strictly, and findings that need an unnamed condition go in `additional_findings` as `FOLLOW-UP:`. The verdict was written to `verdict-204.json` in the clone. At most three ran at a time.
3. Classification, done by me from the evidence: (A) real miss, a named case or stated requirement broken in the landed tree and reproduced by me; (B) new case or FOLLOW-UP, needing a condition the card does not name; (C) environment or harness, the seat could not run something; (D) re-reader error. A stage counts as a false PASS only if at least one finding is (A) and I reproduced it.

Known flaws in the method, found while running it:

- The re-read prompt did not carry the per-dispatch "required contract check" block that the real spawn scripts add. Astra regenerated the receipt itself each time and, in two stages (175, 154), also recorded the missing block as a FAIL. Both are class C.
- The prompt told the re-reader to treat `git show HEAD` as the worker diff. The landing commit also contains controller bookkeeping (`memory/facts.jsonl`), which caused one scope FAIL (154).
- `state/` is gitignored, so the clones have no runtime state.
- The Codex workspace-write sandbox refused `/bin/ps`, AF_UNIX socket binds and DNS, which broke several regression smokes (class C).

## Sample

| Stage | Landing commit | Card | Worker | Original verifier |
|---|---|---|---|---|
| 197-wake-for-verifier-handoffs | dc9e8ea | `stage-cards/197-wake-for-verifier-handoffs.md` | GPT-6.2 Sol | Claude Sonnet 5.5 |
| 186-worktree-readiness | bf04c20 | `stage-cards/186-worktree-readiness.md` | GPT-6.2 Sol | Claude Sonnet 5.5 |
| 190-action-wake-capacity | 06a44a6 | `stage-cards/190-action-wake-capacity.md` | GPT-6.2 Sol | Claude Sonnet 5.5 |
| 188-live-lesson-lookup | a4f2f57 | `stage-cards/188-live-lesson-lookup.md` | GPT-6.2 Sol | Claude Sonnet 5.5 |
| 184-preparation-receipts | 862e4a4 | `stage-cards/184-preparation-receipts.md` | GPT-6.2 Sol | Claude Sonnet 5.5 |
| 182-portable-run-summary | 3b5fe88 | `stage-cards/182-portable-run-summary.md` | GPT-6.2 Sol | Claude Sonnet 5.5 |
| 198-verdict-failure-class | 752c97d | `stage-cards/198-verdict-failure-class.md` | GPT-6.2 Sol | Claude Opus 5.5 |
| 178-readiness-headroom | aa52f60 | `stage-cards/178-readiness-headroom.md` | GPT-6.2 Astra | Claude Opus 5.5 |
| 176-interrupted-dispatch-spend | d63459b | `stage-cards/176-interrupted-dispatch-spend.md` | GPT-6.2 Astra | Claude Opus 5.5 |
| 175-bounded-hook-history | 78157ea | `stage-cards/175-bounded-hook-history.md` | GPT-6.2 Astra | Claude Opus 5.5 |
| 152-a-smoke-can-say-it-freezes-nothing | 424de93 | `stage-cards/152-a-smoke-can-say-it-freezes-nothing.md` | Codex GPT-5.6 Terra | Claude Opus 5.5 |
| 154-the-ticker-and-the-dashboard-read-one-way | 5d91e49 | `stage-cards/154-the-ticker-and-the-dashboard-read-one-way.md` | Codex GPT-5.6 Terra | Claude Opus 5.5 |

Every worker is a Codex-family model. Sonnet 5.5 sample: 197, 186, 190, 188, 184, 182. Opus 5.5 sample: 198, 178, 176, 175, 152, 154.  199 and 199a were skipped as instructed.

## Per-stage re-read result

Eleven of twelve re-reads returned FAIL; only 197 returned PASS.

| Stage | Re-read | Class | Finding and my judgement |
|---|---|---|---|
| 197 | PASS | none | Three criteria passed with commands run. |
| 186 | FAIL | D | Criterion 4: `/bin/ps` named in `docs/setup.md` and `skills/autometta-card-review/SKILL.md` breaks "Paths in committed material are repo-relative". That rule is about repo and home paths, not a system executable. Re-reader literalism. |
| 190 | FAIL | A | Criterion 3: a delivered, acknowledged legacy `stage_blocked` notice from the previous broker is delivered a second time after the new broker loads the same state, once the 900 second lease expires (reproduced, see below). |
| 188 | FAIL | A | Criteria 2 and 3: a lesson scoped to a path under the standard template heading `## Inputs (read these in your own context)` is never matched, because the matcher requires the section to equal `Inputs` (reproduced, see below). |
| 184 | FAIL | D | Criterion 4: `["/bin/bash", ...]` at `scripts/lib/prep-usage.py:218`. Same over-reading as 186. |
| 182 | FAIL | A | Criteria 2 and 3: a stage with a completed verifier but no verifier cost row reports a partial token sum instead of null; a matching PASS report whose model-written `ran_at` falls after stage completion yields `verdict` null (both reproduced, see below). |
| 198 | FAIL | C | `panel-run-tree-smoke.sh` failed only because the sandbox refused `/bin/ps`. I ran it outside the sandbox in the same clone: it printed `PASS: panel-run-tree-smoke`. The `panel-receipts-contract` smoke failure is a card-193 expectation, not part of this card's required commands. |
| 178 | FAIL | B | Criterion 2: with a drain scoped to the repo's absolute path, calling the helper with a relative repo path (`.`) selects the resting cap. The skills document `REPO` only and drain scoping is an allow-list of absolute paths, so the input is not one the card names. Log as a FOLLOW-UP. |
| 176 | FAIL | B | Criterion 2: an aborted verifier that has a log but no transcript inherits another dispatch's usage if that dispatch's session started later in the same worktree before the reap. The conjunction (log-only verifier plus a later same-worktree session present at reap) is not named and not produced by the normal reap-then-dispatch order. Not reproduced by me and not counted. |
| 175 | FAIL | B and C | Criterion 2 (B): a start notice written by the previous version has no run id, so after upgrade it is not condensed with its landing; the card says "where available". Criteria 4 and 5 (C): sandbox refused `/bin/ps` and socket binds. Criterion 6 (C): my prompt omitted the contract-check block. |
| 152 | FAIL | C | `gate-smoke.sh` needs provider DNS and complete Codex quota windows. Outside the sandbox it still fails in my clone, with "Codex quota windows incomplete; no new card" from the host's live quota files, so it is host-state dependent either way. Not a defect in the stage's one-line sweep. |
| 154 | FAIL | C | Criterion 4: the landing commit includes a controller-written `memory/facts.jsonl` line, which my prompt told the re-reader to count as worker output. Criterion 5: my prompt omitted the contract-check block. |

## Reproductions of the (A) findings

All three were run in the shared clones at the landing commit, outside the sandbox.

- 190: `python3 -B reload.py` (the re-reader's probe, copied and run from the clone root) printed `landed 120 ... reservations 1`, then `landed 901 ... reservations 2 pending <new id>` with the same event id, then `duplicate delivered <event id>`. Reproduced. Caveat: the trigger is state written by the previous broker. Criterion 2 names "legacy state across reload" and criterion 3 names "deduplication across restart" and "send each represented live episode once", so I count it, but this is the least clear-cut of the three.
- 188: `python3 headings.py <dir>` (the re-reader's probe, run from the clone root, with a lesson `--applies-to scripts/models.sh` against a copy of card 170). With the shipped heading `## Inputs (read these in your own context)` the author, worker and verifier lookups returned `[]` and the worker prompt omitted the lesson id. With the heading shortened to `## Inputs` all three returned the lesson and the worker received it. `scripts/proposals.sh` matches the section name exactly (`section in ("Inputs", "Deliverables")`), and `templates/stage-card.md:75` ships the longer heading. The card says to "match concrete Inputs". Reproduced.
- 182: `python3 probe.py` (the re-reader's fixture builder, from the clone root) printed, by stage: `03-clock` verdict null with total 18, and `04-partial-ledger` verdict PASS with total 13 where the stage has a completed verifier and no verifier cost row. The card says "missing dispatch receipts for a known stage produce null fields" (line 51) and "Keep missing or ambiguous measures null". Reproduced. The `03-clock` case is less clear-cut: its PASS report is bound to the dispatch by a hash-matched completion receipt (card 180), so it is attributable, yet `scripts/run-summary.sh:167-180` discards it because the model-written `ran_at` is later than stage completion.

## False-PASS rate by original verifier model

Counting only (A), by stage, n=6 per model.

| Original verifier | Stages re-read | (A) | (B) | (C) | (D) | Re-read PASS | False-PASS rate (A only) |
|---|---|---|---|---|---|---|---|
| Claude Sonnet 5.5 | 6 | 3 (190, 188, 182) | 0 | 0 | 2 (186, 184) | 1 (197) | 3 of 6 |
| Claude Opus 5.5 | 6 | 0 | 2 (178, 176) plus part of 175 | 4 (198, 175, 152, 154) | 0 | 0 | 0 of 6 |

Six stages per model is a very small sample. A 95 per cent interval on 3 of 6 is roughly 12 to 88 per cent and on 0 of 6 roughly 0 to 46 per cent, so the two arms are not distinguishable by this experiment. The point estimate points the same way as an expected capability gap but does not establish one.

Observations that bear on reading the numbers:

- In each (A) case the original PASS was reasonable against the frozen test and the card's acceptance commands; the defect appeared only under a fixture the re-reader built from the card's wider requirements (a shipped template heading, a missing receipt row, a model-written timestamp). That is the job of an independent verifier, but it means the frozen tests did not cover those requirements.
- Opus stages produced no (A) but the Opus sample is less comparable: three of its six stages failed only on sandbox limits (C), which hid whatever the blocked checks would have shown. Treat the Opus 0 of 6 as an upper bound on what was actually checked.
- No attempt was made to match card size or difficulty between the two arms.

## Tokens spent

Codex `tokens used` lines from the twelve logs: 854,082 in all (range 53,874 to 85,538 per re-read). Whether that figure is cache-inclusive was not checked, so the cache-inclusive total may be higher. Even a tenfold allowance is well inside the 35M budget. My own orchestration session is not included; it is small beside the re-reads.

## Limits

- Re-reader bias. GPT-6.2 Astra had returned FAIL on three of four earlier verifier dispatches here. In this run it returned FAIL on 11 of 12. A re-reader that fails nearly everything cannot discriminate between the two original verifiers by FAIL rate, which is why only reproduced (A) findings are counted. Even so, the three (A) calls rest on my reading of whether the case was named.
- Same family as the workers. Astra and all twelve workers are Codex-family models, so a blind spot shared across the family would be invisible here.
- The class boundaries are judgements. If the 190 legacy-upgrade finding were moved to (B), Sonnet would be 2 of 6. If 178 and 176 were moved to (A), Opus would be 2 of 6.
- One re-read per stage, no repeats, so no estimate of the re-reader's run-to-run noise.
- The method flaws listed above (missing contract-check block, controller bookkeeping in the landing diff, no `state/`, sandbox refusals) produced class C findings and may have suppressed real ones in 198, 175 and 152.
- The sample is the twelve most recent qualifying stages, all from the last four weeks and all from one repository.

## Follow-ups worth carding

The class B findings are not counted above but are worth a look: the relative repo path in `scripts/readiness-headroom.sh` (178), the later-session usage selection in `scripts/budget.sh` for log-only verifiers (176), and condensing of pre-upgrade start notices in the hook (175). Separately, `templates/verifier-prompt.md` item 6 and the re-read prompt should be reconciled if this experiment is repeated, so that the contract-check block is supplied.
