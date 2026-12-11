# Stage card 254: Yolo lets a referee amend land, and the upgrade check is check-build

## Metadata

- **Authored:** 2026-12-08
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/254-yolo-amend-and-upgrade-docs
- **Proposal:** P-20261207-4912, P-20261208-d166
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Batch 245 to 254 design (docs/reviews/2026-12-08-batch-245-254-design.md). A skill and doc text card keeps the same pairing; there is no reason for a frontier tier.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol (Codex, medium effort, read-only), pooled read of cards 248, 253 and 254 on 8 December 2026. Two material findings (253: a release could be undone by the next prompt; 254: what `--version` reports depends on root resolution) were folded into the cards before queueing.

## Surfacing concern

The yolo skill's Deciding alone table says a card defect is parked and never applied. On emergence-lab card 202, the tick's own referee ruled amend (`meaning_changed: true`), changed a Constraint's floor, and the stage landed unattended before the attending chat had a decision to make. The operator approved P-20261207-4912 on 8 December: "land and just flag it, the point of yolo is no wait". Separately, the `CLAUDE.md` section "Upgrading the local install" still offers `autometta --version` matching git HEAD as the stale-build check. That command prints the checkout's SHA whatever the installed keg holds. The operator approved P-20261208-d166 on 8 December to name `autometta check-build` instead.

## Objective

The yolo skill says a referee amend, meaning-changing included, is the harness's route: it lands without waiting, and the attending chat logs it and flags it for the operator. The chat's own card-defect rule (park, never apply) is unchanged. The `CLAUDE.md` upgrade section names `autometta check-build` as the stale-build check.

## Inputs (read these in your own context)

- `skills/yolo/SKILL.md` (the Deciding alone table, and the hand-back list that already names `phat-controller referee-flags`)
- `CLAUDE.md`, section "Upgrading the local install" (`AGENTS.md` is a symlink to it; edit `CLAUDE.md` only)
- `scripts/check-installed-build.sh` (what `autometta check-build` reports)
- `scripts/yolo-amend-and-upgrade-docs-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `skills/yolo/SKILL.md`: one paragraph beside the Deciding alone table. A referee amend, including one with `meaning_changed: true`, is the harness's route and not the chat's. It lands without waiting for the operator. The chat logs it in the decision log and flags it for the operator, through the referee-flags list already named in the hand-back, as something to review. Keep the "Card defect" row, which parks and never applies the chat's own amendment, as it is.
2. `CLAUDE.md` "Upgrading the local install":
   - Name `autometta check-build` as the check for a stale installed build.
   - Say what `autometta --version` reports under each root resolution in `scripts/resolve-root.sh`: an explicit environment override, then a usable controller configuration, then the launcher's own tree. It can name a checkout whatever the installed keg holds, which is why it is not the stale-build check.
   - Say which tree runs under the controller's configuration. Check `scripts/check-installed-build.sh` and the launcher's root resolution; do not guess.
   - Say what `scripts/install-homebrew-local.sh` changes and what it does not.
   - Keep the reinstall command.

## Constraints

Path claims: `skills/yolo/SKILL.md`, `CLAUDE.md`.

- Do not edit `AGENTS.md`; it must stay a symlink to `CLAUDE.md`.
- The oracle rejects any line in the upgrade section where `--version` is followed by "should match". The sentence about `--version` must say what it reports without that phrase.
- Frozen guidance smokes that read the yolo skill stay green unchanged: `loop-policy-docs-contract-smoke.sh` (fix loop, referee and conflict-rule terms), `oracle-and-card-review-guidance-contract-smoke.sh` ("the ceiling is ten"), `repo-hold-contract-smoke.sh` and `honest-budget-limits-contract-smoke.sh`.
- British English, no em dashes, no banned vocabulary (the repo's prose rules).
- Baseline: 14 frozen contracts are red on the preparation base and excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). `escalations-and-yolo-guidance-contract-smoke.sh` reads this skill and is red on base at "233: 1: missing recovery log". Its first failure must not change.

## Checks

- red: bash scripts/yolo-amend-and-upgrade-docs-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/repo-hold-contract-smoke.sh
- green: bash scripts/honest-budget-limits-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's four cases are the whole of its coverage.
   - `referee_amend_route`: one yolo paragraph names a referee amend that is meaning-changing, the harness's route, landing without waiting, a log, a flag, and the operator.
   - `chat_amend_still_parked`: exactly one "Card defect" row, which still parks and never applies.
   - `upgrade_section`: the section names `autometta check-build`, no longer says `--version` should match, and keeps `install-homebrew-local.sh`.
   - `agents_is_claude`: `AGENTS.md` is still a symlink to `CLAUDE.md`.
2. The independent verifier reads deliverable 2's statements about `--version`, the running tree and the reinstall against `scripts/check-installed-build.sh`, `scripts/resolve-root.sh` and `bin/autometta`, and fails the stage on a false statement. It runs `bash scripts/escalations-and-yolo-guidance-contract-smoke.sh` and confirms the first failure is unchanged from base. These are the complete prose cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/yolo-amend-and-upgrade-docs-contract-smoke.sh`
- **Assertions digest:** `sha256:37457ef61315ff1704a8ef35435ff53a2943b0b9c81cf1cae2db4889b2cb2f93`
- **Oracle proof:** On dev `54dc29e`, each case run alone:
  - `referee_amend_route` exits 1 at "yolo skill has no paragraph on a meaning-changing referee amend".
  - `upgrade_section` exits 1 at "the upgrade section does not name autometta check-build".
  - `chat_amend_still_parked` and `agents_is_claude` pass, as regression guards should.

  `autometta check-build` exists on this host and printed an installed-versus-checkout report, so the named command is real. No positive control was built.

## Out of scope

Changing the referee, the fix loop or `Amendment authority` semantics. Changing `check-installed-build.sh` or the installer.

## Budget

- **Preparation allowance:** 2.5M cache-inclusive tokens (design planning figure), including a share of the pooled cold read.
- **Worker wall-clock:** 25 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and read only files in the worktree.
