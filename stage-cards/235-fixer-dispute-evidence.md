# Stage card 235: Keep a fixer's disputed evidence and identify the original scope baseline

## Metadata

- **Authored:** 2026-12-04
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/235-fixer-dispute-evidence
- **Proposal:** P-20261202-9f51
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** medium
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** A bounded schema and prompt change. Codex implements it and Claude independently verifies the collector through the CLI, both on their existing subscriptions.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, read-only, 4 December 2026.

## Surfacing concern

In emergence-lab stage 184 round 3 the fixer disputed criterion 2 and supplied evidence of a repair to criterion 5. The original envelope declares dispute. Running the real collector against it at the batch base reports missing. The tick recorded no-envelope. The subscriber's frozen scope test uses HEAD: the original dispatch base b877e1f had a dash on essay line 45, the preserved worker commit bd2616d had a comma and the fixer changed that comma to a colon. HEAD-to-working-tree therefore showed a changed line with no original dash. The dispatch-base diff correctly includes the original line. Card 234 already gives the reassessment verifier its committed scope diff. This card covers the fixer's working tree and its receipt; leave historical subscriber files and verdicts alone.

## Objective

A valid dispute stays a dispute when its author also documents successful repairs. Both valid kinds of evidence remain available for diagnosis. A fixer assessing overall change scope includes uncommitted repairs and uses the original dispatch base. A different observation against the preserved starting commit is recorded as such.

## Inputs

- `schemas/fix-envelope.json` and `scripts/lib/reassessment.py` (fix-envelope reader).
- `scripts/phat-controller.sh` (fix-collect), `scripts/tick.sh` (dispute routing) and `scripts/spawn-worker.sh` (the two revisions supplied to the fixer).
- `templates/fixer-prompt.md` and `docs/dispatch-contract.md`.
- `scripts/fixer-dispute-evidence-contract-smoke.sh`, `scripts/fix-collect-contract-smoke.sh` and `scripts/fixer-role-contract-smoke.sh`.

## Deliverables

1. `schemas/fix-envelope.json`: a dispute still requires non-empty valid disputes. It may also carry a non-empty criteria array validated by the same existing criterion schema and limits as a fixed result. Drop only the prohibition on criteria from the dispute variant; retain its existing 1 to 20 entry bounds. Its status and handling remain dispute. The fixed and blocked variants keep their restrictions.
2. `templates/fixer-prompt.md`: explain this mixed case and the scope diagnostic. For overall scope use git diff from the supplied dispatch-base revision to the current working tree (including uncommitted tracked changes). Use the supplied starting commit for the repair-only delta. If a frozen command uses HEAD and disagrees with the original baseline, run it as written, retain its actual failure and report both comparisons, the revisions and the reason as dispute evidence. Never edit the oracle or move HEAD to make it pass.
3. `docs/dispatch-contract.md`: document the mixed dispute, how the two diff baselines are used and the collector's disposition. No new dispatch route or automatic acceptance.
4. `scripts/fixer-dispute-evidence-contract-smoke.sh`: already frozen by the orchestrator. The worker leaves it unchanged.

## Constraints

Only the schema, fixer prompt and contract document may be edited by the worker. The existing collection path already validates the schema, checks stage, round, preserved commit and freshness and routes by the explicit status. Keep the original receipt. Do not change existing frozen tests, the live controller, any subscriber checkout, the verifier prompt or git history. All regression tests use disposable fixtures. British English, no em dashes in new prose.

## Checks

- red: bash scripts/fixer-dispute-evidence-contract-smoke.sh
- green: bash scripts/fix-collect-contract-smoke.sh e-dispute
- green: bash scripts/fixer-role-contract-smoke.sh s-schemas

## Acceptance criteria

1. Both seats run the three Checks on the candidate. All exit 0. The first exercises the production envelope reader including malformed, stale and misbound cases; the other two cover real collector disposition and prior schema guarantees. The reader must return the full mixed receipt, including its supporting criteria, with the original dispute status.
2. Independent verifier: use a disposable Git repository with one tracked line containing a dash at dispatch base, a committed comma at the starting commit and an uncommitted colon in the working tree. Follow the fixer's edited instructions. The scope diff removes the original dash and adds the colon; the repair-only diff removes the comma and adds the colon. Check that the existing fixer template placeholders for both revisions still render through the base and start substitutions in scripts/spawn-worker.sh. Check the instructions retain the frozen command's red result and ask for evidence of the mismatch. Review the contract document for the same scope and dispute disposition.
3. Independent verifier: read the candidate diff against the dispatch base. Only deliverables 1 to 3 may change. Confirm the collector's existing dispute branch still holds the candidate and reports the claim, and a mixed dispute cannot become a successful repair or an automatic reassessment. Check a blocked envelope carrying criteria still fails schema validation. This is the complete list of additional cases. Record other observations as follow-ups.

## Contract test

- **Test file:** `scripts/fixer-dispute-evidence-contract-smoke.sh`
- **Assertions digest:** `sha256:46788d2f55f6c1dc55402392897cc4e267f25edd51ef4bed54231abc53814ddd`
- **Oracle proof:** On batch dev 68c702f the frozen case exits 1 with “mixed dispute read as missing”. A separate read of the archived stage 184 round-3 receipt returned missing on that same base. The historical comparison was confirmed by reading line 45 from the original and preserved Git objects.

**Positive control and review.** The unchanged frozen smoke passed with a disposable copy of the schema permitting validated supporting criteria on dispute. The existing e-dispute case checks the held path, not rejection of mixed evidence. Both historical checks passed at the base. The independent review questioned whether the two revision placeholders are supplied: scripts/spawn-worker.sh substitutes both, and criterion 2 covers them. Historical line 45 reproduced both different removals in a disposable Git fixture.

## Out of scope

Changing or rerunning emergence-lab stage 184, accepting mixed fixed or blocked receipts, changing who may approve a repair, altering any live Autometta installation, or merging the batch into canonical dev.

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker and verifier attempt combined. The change uses three existing files and local fixtures. Preparation checkpoint: 200k cache-inclusive tokens.

## Dispatch envelope

Record the before and after results, both baseline comparisons, regression results and the paths changed. A final PASS requires independent verification.

## Family-specific notes

Codex and Claude run from the batch worktree. The smokes run offline. Use the host-provided jsonschema CLI or Python module. No provider or network calls are part of acceptance.
