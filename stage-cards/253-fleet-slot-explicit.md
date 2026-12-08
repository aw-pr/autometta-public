# Stage card 253: Only an explicit enable claims the fleet wake-up slot

## Metadata

- **Authored:** 2026-12-08
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/253-fleet-slot-explicit
- **Proposal:** P-20261208-ea36
- **Capabilities:** wake-ups
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Batch 245 to 254 design (docs/reviews/2026-12-08-batch-245-254-design.md), following the batch 236 to 244 pattern. Sol implements a bounded change to the wake-up registry; Opus, in the other family, checks the registration paths and the docs.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol (Codex, medium effort, read-only), pooled read of cards 248, 253 and 254 on 8 December 2026. Two material findings (253: a release could be undone by the next prompt; 254: what `--version` reports depends on root resolution) were folded into the cards before queueing.

## Surfacing concern

On 8 December at 12:00 a Claude chat opened in the home directory (a keyboard troubleshooting session) took the fleet wake-up owner slot. A human prompt arrived after the previous fleet owner's lease had lapsed. `observe()` registers any unowned human-started chat under `scope_for(cwd)`, and `scope_for()` falls back to `fleet` for any directory outside a subscriber repo. Fleet wakes and notices went to an unrelated chat, and there is no command to give a slot up short of ending the chat. The operator approved P-20261208-ea36 on 8 December: "auto-register only into a repo scope, claim fleet only through explicit enable --fleet, add a release verb".

## Objective

Automatic registration claims only a subscriber repo's scope. `fleet` is claimed only by `wakeups.sh enable <family> --session <id> --fleet`. `enable` with neither `--repo` nor `--fleet` outside a subscriber repo is refused. A new `release` verb closes every owner slot a session holds.

## Inputs (read these in your own context)

- `scripts/lib/wakeups.py` (`scope_for`, `observe`, `register`, `live`, `main`), `scripts/wakeups.sh`
- `scripts/lib/test_wakeups.py` (run by `scripts/wakeups-smoke.sh`)
- `docs/tick-loop.md` (the wake-ups paragraph starting "Wake-ups are optional"), `docs/setup.md` (the `wakeups.sh enable` paragraph), `skills/autometta-setup/SKILL.md` (the `--fleet` sentence)
- `scripts/fleet-slot-explicit-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `scripts/lib/wakeups.py` `observe()`: a human-started chat registers only when `scope_for(cwd)` names a subscriber repo. Outside one it registers nowhere and never takes the `fleet` slot, live or lapsed. Owners already held by that chat keep today's renewal, pending and close handling, except that a released owner is not reopened (deliverable 3).
2. `scripts/lib/wakeups.py` `scope_for()` and `main()` `enable`: with neither `--repo` nor `--fleet`, `enable` uses the subscriber repo containing the working directory. Outside one it exits non-zero, changes nothing, and prints a final error line naming `--repo` and `--fleet`. `enable` with no chat session (host enable only) is unchanged.
3. `scripts/lib/wakeups.py`: a `release <family> --session <id>` command. It sets `closed` on every owner slot that the (family, session) pair holds and leaves other sessions' slots alone. It exits non-zero and changes nothing when the session holds no slot, or when any of its slots has an outstanding wake (`pending`). The final error line then points at `acknowledge`. A released slot stays closed: `observe()` must not reopen it on that session's next prompt or startup (today it reopens any closed owner it matches, which is right after `SessionEnd` but would undo a release). Record the release on the owner, for example `released: true`, and reopen only through `enable`. Another chat in the repo may claim a released repo slot automatically, and a released fleet slot only through `enable --fleet`. `scripts/wakeups.sh` passes the verb through unchanged.
4. `scripts/lib/test_wakeups.py`: adjust any unfrozen test that relied on the fleet fallback. Add none that weakens this card's cases.
5. Docs: in `docs/tick-loop.md` and `docs/setup.md`, automatic registration is repo-only, `--fleet` is the only way to claim the fleet slot, and `release` exists. In `skills/autometta-setup/SKILL.md`, replace "Use `--fleet` for a fleet fallback." with wording that `--fleet` explicitly claims the fleet slot.

## Constraints

Path claims: `scripts/lib/wakeups.py`, `scripts/wakeups.sh`, `scripts/lib/test_wakeups.py`, `docs/tick-loop.md`, `docs/setup.md`, `skills/autometta-setup/SKILL.md`.

- Frozen wake smokes stay green unchanged: `wake-lease-until-contract-smoke.sh`, `action-wake-policy-contract-smoke.sh`, `per-chat-wake-share-contract-smoke.sh`, `repair-role-exit-wake-contract-smoke.sh` and `verifier-tick-wake-smoke.sh`. So does `wakeups-smoke.sh`.
- Delivery, routing, broadcast, caps, leases and `renew` are unchanged. A repo owner still takes precedence over a fleet owner for repo events.
- Tests and fixtures never touch the live `~/.autometta/wakeups/state.json`. Use an isolated `AUTOMETTA_HOME`, as the oracle does.
- Baseline: 14 frozen contracts are red on the preparation base and excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). None of them exercises the wake-up registry.

## Checks

- red: bash scripts/fleet-slot-explicit-contract-smoke.sh
- green: bash scripts/wakeups-smoke.sh
- green: bash scripts/wake-lease-until-contract-smoke.sh
- green: bash scripts/action-wake-policy-contract-smoke.sh
- green: bash scripts/per-chat-wake-share-contract-smoke.sh
- green: bash scripts/repair-role-exit-wake-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's ten cases are the whole of its coverage. They run against the real `wakeups.py`, with an isolated home and the subscriber lookup and interactivity patched.
   - `observe_outside_repo`: a prompt and a startup outside any subscriber register nothing.
   - `observe_inside_repo`: a repo chat claims its repo and not fleet.
   - `lapsed_fleet_not_taken`: a lapsed fleet owner is not replaced by a stray chat.
   - `enable_fleet_explicit` and `enable_repo_explicit`: the CLI claims the named scope.
   - `enable_no_scope_outside`: the CLI refuses, changes nothing and names `--repo` and `--fleet`.
   - `release`: closes both of chat-a's slots, leaves chat-b's alone, and the fleet slot can then be claimed with `enable --fleet`.
   - `release_sticks`: after `enable --repo` and `release`, the same session's next prompt and startup leave the slot closed, and another chat's prompt then claims it.
   - `release_unknown` and `release_pending`: refused by `release` itself, not as an unknown command, with nothing changed; the pending refusal points at `acknowledge`.
2. The green Checks pass, `wakeups-smoke.sh` among them, after any deliverable 4 adjustment.
3. The independent verifier reads deliverable 5. It also confirms from the diff that delivery, routing and lease code is untouched apart from the registration path. These are the complete prose cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/fleet-slot-explicit-contract-smoke.sh`
- **Assertions digest:** `sha256:66503fa8acb38e668191a2d2b779c00dfeb744cf0cbacea9a005c34cf3bce506`
- **Oracle proof:** On dev `3664814`, each case run alone:
  - `observe_outside_repo` exits 1 because the stray chat claimed `fleet`.
  - `lapsed_fleet_not_taken` exits 1 at "a stray chat took over a lapsed fleet slot".
  - `enable_no_scope_outside` exits 1 at "enable with no --repo or --fleet outside a subscriber repo succeeded".
  - `release`, `release_unknown` and `release_pending` exit 1 because argparse rejects `release` as an invalid choice. The two refusal cases check for that, because argparse's usage text alone once let them pass vacuously.
  - `release_sticks`, added after the cold read on dev `1959374`, exits 1 at "release failed: usage: wakeups.py", because `release` does not exist yet.
  - `observe_inside_repo`, `enable_fleet_explicit` and `enable_repo_explicit` pass on the base, as regression guards should.

  The live `~/.autometta/wakeups/state.json` checksum was identical before and after the runs. No positive control was built.

## Out of scope

Fleet-run and watch-the-watchers skill changes (they already pass `--fleet`), `fleet_spinup.py` (it already passes `--repo`), delivery policy, and Codex socket discovery.

## Budget

- **Preparation allowance:** 2.5M cache-inclusive tokens (design planning figure), including a share of the pooled cold read.
- **Worker wall-clock:** 40 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline. The oracle and `wakeups-smoke.sh` use temporary homes. The CLI cases run `scripts/wakeups.sh` with `CLAUDECODE` and `CODEX_THREAD_ID` removed from the environment.

## Recovery log

- Attempt 1, dispatched 2026-12-08T17:49:43Z from `63c190b`, failed criteria 1, 2 and 4 (class `card`) only because card 221's frozen `wake-lease-until-contract-smoke.sh` sub-case `scheduled-prompt-no-renew-fresh` relied on the fleet fallback this card removes. Referee round 1 parked the stage with a prepared fixture correction. On 8 December the operator approved it ("Amend, then deploy all 10"), and it was committed to `dev` as `c39d62d` (card 221 digest `sha256:ad8ef274...` to `sha256:e9b5994e...`). The work is preserved unchanged at `edc0810` (`wip` ref). It is re-verified on the evidence route. The `wake-lease-until` Check row and the constraint that the frozen wake smokes stay green unchanged are judged against the amended file at `c39d62d`, run over the candidate tree with the command in the reassessment evidence. Next attempt stays 1.
