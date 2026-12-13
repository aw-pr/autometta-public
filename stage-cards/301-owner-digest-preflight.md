# Stage card 301: Catch annotated owner digests before dispatch

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/301-owner-digest-preflight
- **Proposal:** P-20261213-416d
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Opus traces the owner declaration through lint and the freeze gate. Sol independently checks the refusal cases and historical provenance. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only (reviewB, 301). No execution claimed. Replaced live 292 and 120 fixtures with synthetic pairs, added escape and execution checks, clarified file selection and named-oracle scope, and made the 101 correction mandatory. Proposal evidence checked separately in the live ledger.
- **Path claims:** scripts/card-lint.sh, stage-cards/101-the-verifier-passes-its-flags-the-way-the-worker-does.md

## Surfacing concern

Stage 292 spent 808,293 worker tokens before the combined gate refused the effort smoke. Its assertion bytes matched on `7e2ac418` and `51b9e9cc`. The owner put a historical note after the hash. A clean replay saw no changed smoke, so the defect surfaced only after an edit outside the block.

This separate clone is pinned at `7e2ac418`. Card 101 still needs its note moved here. Live 292 claims four smoke scripts, neither of the two deliverables below. Its recovery remains separate.

## Objective

Surface a bad owner declaration in strict preparation lint even when the claimed smoke has no diff. Preserve the exact freeze comparison at dispatch and landing.

## Inputs (read these in your own context)

- `scripts/card-lint.sh` and `scripts/card-test.sh`, strict JSON plan and replay.
- `scripts/check-contract-test-gate.sh`, declaration reader, block printer and worktree gate.
- `scripts/effort-flags-smoke.sh` and `stage-cards/101-the-verifier-passes-its-flags-the-way-the-worker-does.md`, frozen owner pair.
- `scripts/owner-digest-preflight-contract-smoke.sh`, isolated preparation cases.

## Deliverables

1. `scripts/card-lint.sh` checks existing frozen smokes explicitly claimed by the card, using the gate's declaration and digest facilities. Report the offending smoke and owner in a single actionable finding per bad pair.
2. `stage-cards/101-the-verifier-passes-its-flags-the-way-the-worker-does.md` must retain the existing digest alone on its field line. Move the historical explanation onto separate lines, preserving the hash, test path, attribution, date and scope. Use the following history bullet immediately after the bare digest to keep the two build clones consistent.

~~~text
- **Digest history:** effort-flags-smoke.sh, frozen 2026-09-19 by card 137
  when the smoke first needed an edit; the block covers the dispatched-argv
  assertions.
~~~

## Constraints

| Surface | Rule |
| --- | --- |
| Path claims | Use the existing comma-separated field, trimming horizontal padding. Inspect exact existing regular files with basenames ending in `-smoke.sh`. Skip other names, missing future files, directories and files without a frozen opening marker. Do not scan unclaimed paths. |
| Owner | Follow the single card named by the frozen opening marker. Reject a claimed smoke or owner resolving outside the repository before reading it. Name the claimed path alone if the smoke itself escapes. An absent or ambiguous owner fails. Regression-only NONE files need no owner. |
| Owner metadata | Use the gate's Contract test section reader, including its plural form, Markdown decoration and whitespace rules. No new fence syntax or prose fallback. Require one matching Test file and one Assertions digest. Missing or duplicate declarations fail. |
| Digest | After field decoration the complete value must equal the printed sha256 digest. No prefix, inline suffix or substring extraction. A separate note is fine. |

Apply whole-value matching to claimed owners only. Keep the existing check for the reviewed card’s own named oracle, including its substring behaviour, and preserve the JSON plan. Do not execute claimed files, lint historical cards wholesale, change gate behaviour, edit a smoke or update a digest. Leave tick classification and recovery to their owners.

## Checks

- red: bash scripts/owner-digest-preflight-contract-smoke.sh
- red: bash scripts/owner-digest-preflight-contract-smoke.sh owner
- green: bash scripts/owner-digest-preflight-contract-smoke.sh controls
- green: bash scripts/card-lint-smoke.sh

## Acceptance criteria

1. Both seats run the Checks. Strict JSON lint rejects the annotated owner, wrong hash, duplicate or missing field, wrong path, missing or ambiguous owner and altered block before dispatch. Reject both a claimed smoke symlink and an owner symlink pointing outside the repository. Each isolated fault yields one finding naming the pair, or just the smoke for an escaping smoke. The executable smoke must leave no execution marker. Keep the named oracle in the plan. The valid mixed claims, outside-block edit and unrelated bad owner remain clean.
2. The real owner passes the unchanged gate's declaration and block comparison with its historical note intact. The independent verifier reviews the full dispatch-base diff and `nl -ba scripts/card-lint.sh` against the table. Confirm repository containment, no execution or recursive lint, unchanged plan consumers and only the permitted note movement. Record line evidence and fail on a missing witness.

## Contract test

- **Test file:** `scripts/owner-digest-preflight-contract-smoke.sh`
- **Assertions digest:** `sha256:027bc7f66f88a7a9b91e1283446a1bea9270c29a60f1262109e0f08bd74e80d4`
- **Oracle proof:** At `7e2ac418` on the host the default Check exited 1 at the inline annotation. Strict lint returned 0 with no findings. The owner Check exited 1 after confirming the unchanged effort block because the declaration included prose. Controls and the existing lint regression both exited 0.
- **Residual risk:** The fixture exercises preparation only. Independent diff review must confirm the unchanged dispatch and landing gates and preservation of card 101's explanation.

- **Preparation receipt:** Harness class. Claims traced, focused base Checks rehearsed and independent read-only review addressed. Shared baseline on `7e2ac418` with 163/190 green. See `docs/reviews/2026-12-13-batch-300-308-baseline.md` for the full comparison and exclusions. Admission records the exact replay revision, seat results and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair as a planning estimate. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The independent verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Fail on missing evidence, skipped Checks, changed oracle or edits outside Path claims. The listed cases are exhaustive. Record unrelated findings in `additional_findings`.

## Family-specific notes

Use the offline fixture only. The lint cases use synthetic cards and scripts in a disposable directory. Only the owner Check reads the real 101 pair and pins the original block digest. No live controller, provider calls, GUI or network required.
