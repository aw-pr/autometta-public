# Stage card 275: Check frozen smokes across Git renames

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/275-contract-gate-renames
- **Proposal:** P-20261211-987d
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol at high effort handles index and worktree ownership across renames. Opus checks the gate independently for missed violations and false refusals.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only, 11 December. Added a committed rename with an explicit base, a stale owner path and a re-bound owner with matching new metadata. Specified one violation per refused rename.

## Surfacing concern

Both change lists in `cmd_gate` filter for `ACM`. A Git-detected rename of a frozen smoke drops out of both lists, even when its assertions changed. With no other inspected paths the gate returns 2, the no-op status (P-20261211-987d, found during card 267).

## Objective

Judge a Git-detected smoke rename using the source path at the comparison base and the destination in the selected index or worktree. Refuse an unamended change to the source's frozen assertions.

## Inputs (read these in your own context)

- `scripts/check-contract-test-gate.sh` (`cmd_gate`, content readers, marker and digest checks)
- `stage-cards/267-contract-gate-reads-the-right-digest.md` (existing gate protections)
- `scripts/contract-gate-renames-contract-smoke.sh` (frozen oracle)

## Deliverables

1. `scripts/check-contract-test-gate.sh` carries both paths of a Git-detected rename through the change gate. For a renamed frozen smoke, read the original frozen block from the old path at the comparison revision. A changed digest requires an amendment to the original owning card in the selected change set, with the new test path and matching digest. Changing the marker to a different pre-existing owner is a violation even if that other card now names the destination and has the matching digest. Refuse replacement of a frozen block with an opt-out, including while the card still names the old path.
2. Apply the existing marker and card checks to the rename destination. A pure rename exits 0 when its original owner names the destination with the same digest. Refuse even a pure move that leaves its owner pointing to the vanished path. An actual empty change set still exits 2 with the existing mode-specific message. A refused rename yields exactly one violation line naming the destination and the existing summary, exit 1. Report marker errors first, then missing or changed ownership, then digest mismatch, then stale path. Preserve the existing missing-owner message `DEST: card OWNER does not exist`. Prefer explicit Git rename detection with `-M`. Keep staged content from the index and worktree content from disk.

## Constraints

Path claims: `scripts/check-contract-test-gate.sh`.

Read the staged base from HEAD and use the comparison revision passed to the worktree gate when present. Keep the named-oracle check and combined exit handling of `--verify-card`. Preserve existing grammar, digest computation, non-rename handling, and staged mode-only filtering. Keep all existing frozen assertions and amendments intact.

## Checks

- red: bash scripts/contract-gate-renames-contract-smoke.sh
- green: bash scripts/contract-gate-digest-line-contract-smoke.sh
- green: bash scripts/contract-gate-end-marker-contract-smoke.sh
- green: bash scripts/contract-gate-reliable-contract-smoke.sh
- green: bash scripts/gate-consistency-smoke.sh
- green: bash tests/contract-gate-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The oracle runs the production gate in genuine temporary Git repositories. Each rename case confirms Git reports the old and new paths with the expected similarity class.
   - `clean` preserves exit 2 and its diagnostic in both modes. `modified` refuses an ordinary in-place assertion edit.
   - `pure` accepts the byte-identical rename with the owner path updated. `stale_path` refuses an otherwise identical move that strands the card at the old path. `missing_owner` refuses the same R100 move when its marker points to a deleted card.
   - `edited` refuses an assertion edit with the original card untouched. `rebound` also refuses when the destination marker is switched to another card updated to name the destination with the matching digest. `amended` accepts when the original card records the new path and digest.
   - `missing_end` and `opt_out` preserve the missing end-marker and mixed-marker refusals. `stripped` refuses a rename that replaces the frozen block with an otherwise valid opt-out.
   - `committed` judges a committed edited rename through `--verify-card` with a clean independent named oracle and the original full base SHA. It must report that named oracle passing and the separate rename failing.
   - `split_view` accepts the staged pure rename and refuses the worktree view containing an unstaged assertion edit.
2. The independent verifier runs `bash scripts/contract-optout-smoke.sh` and requires a pass or only the known base exit 1 at `152: smokes declaring neither a frozen block nor an opt-out: claude-usage-segments-smoke.sh`. The earlier fixture checks in that smoke must still pass. The verifier also reviews `git diff <dispatch base> -- scripts/check-contract-test-gate.sh` for old-path lookup at the comparison revision and confirms the changed-file list contains only the claimed implementation file. It confirms existing frozen files are untouched. For uncaught edge cases, record follow-up findings with reproductions.

## Contract test

- **Test file:** `scripts/contract-gate-renames-contract-smoke.sh`
- **Assertions digest:** `sha256:147ab3fdc2ae936331a20a2ef6e19170a2a5c40dc8ae17b972421124ccbff79b`
- **Oracle proof:** On `765f92e0572677ac23b04e28d62ca3e49093ae71`, the declared red Check exits 1 at `committed --worktree` because the combined check reports PASS. Running each case separately in both modes reaches the production gate. Git reports R100 for `pure`, `stale_path`, `missing_owner` and the staged `split_view`, and edited renames for the other rename views. The gate returns 2 for `stale_path`, `missing_owner`, `edited`, `missing_end`, `opt_out` and `stripped` in both modes. `clean` and `modified` pass with production exits 2 and 1 respectively. With an edited card the gate returns 0 on `pure`, `amended`, `rebound` and both views of `split_view`. The rebound case and worktree view of split_view wrongly pass. The committed case returns 0 on base. The negative rename cases distinguish that false green from an actual rename check.

- **Preparation receipt:** See `docs/reviews/2026-12-11-run-fixes-and-wave-2.md` for the shared 143/163 baseline, all 20 exclusions and rehearsal method. Reviewed consumers and lessons, reproduced the stated red and checked a disposable positive control. The Checks select regressions for the listed deliverables.

## Out of scope

Copies, deletions in their own right, paths Git does not report as renames, new marker rules, and changes to other command surfaces.

## Budget

- **Preparation allowance:** Measured separately in the shared batch receipt. No runtime cap change.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined. Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and result. The verifier records the frozen digest and confirms the diff scope at the recorded dispatch base.

## Family-specific notes

Offline. Uses Bash, Git, Python 3 and shasum. All fixture Git writes stay in temporary repositories.
