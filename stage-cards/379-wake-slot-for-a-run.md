# Stage card 379: A chat can hold a wake slot for one run

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/379-wake-slot-for-a-run
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261220-7193
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 368-wake-delivery-gaps
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** One routing rule in the wake broker and the fleet picture's reading of it, with every rule settled below, so Sol 6.2 works at high effort and Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at 57e2db6; findings folded in at 47b89f62: only action notices fall back from a stuck run chat, `held_routine` lists every slot in `scopes`, and frozen cases for the key, refusals, clean-up, lease verbs, reported scopes and the rendered table.
- **Scope:** scripts/lib/wakeups.py, scripts/lib/fleet_watch.py, skills/watch-the-watchers/SKILL.md, scripts/wake-run-owner-contract-smoke.sh

## Surfacing concern

On 20 December 2026 one chat queued and attended a run while another held the repo's wake slot (P-20261220-7193). About ten wakes in three hours went to the chat with nothing to do. The broker routes by repo and ignores the event's `run_id`.

Routing by run alone would mislead the fleet watcher. `scripts/lib/fleet_watch.py` looks up the repo's slot only, so a repo attended by a run's chat would read `no-live-owner`, and the watcher skill says of that signal that the repo is the watcher's and its events now route there. A question the run's chat is showing would not be seen either. The three have to change together.

## Objective

A chat can hold a wake slot for one run beside the repo's own. That run's events reach it, and the fleet picture and the watcher skill count it as the owner of that run's work.

## Inputs (read these in your own context)

- `scripts/lib/wakeups.py`
- `scripts/lib/fleet_watch.py`
- `scripts/wake-run-owner-contract-smoke.sh`, the frozen test
- `skills/watch-the-watchers/SKILL.md`, "Reading the picture" and "Standing authority"
- `docs/tick-loop.md`, "Bounded native idle wake-ups"

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. **The slot.** In `scripts/lib/wakeups.py`, `enable <family> --session ID [--repo PATH] --run RUN_ID` registers the chat for one run beside the repo's own slot, and leaves that slot as it is. The slot's scope is the repo's resolved path, `#`, then the run id. Give `--run` a help string.

| Rule | Detail |
| --- | --- |
| Routing | An event goes to the live owner of its run, else the repo owner, else the fleet owner, by the rules those slots already follow. |
| Stuck chat | A chat that is live but latched, or holds a wake nobody claimed, keeps its run's notices. As today, only an action notice then falls back, and only to the fleet owner. A routine notice waits for the chat or ages out. Neither goes to the repo owner instead |
| `decisions` | A row's `scope` is the slot the notice is routed to, so a run's notice, its halt included, names the run slot |
| `held_routine` | Still one row per chat, because its caps and its count of distinct events are per chat. Each row gains `scopes`, every slot of that chat with a notice counted in the row, in the order the state holds them. `scope` stays the first of them |
| Halts | A `run_blocked` notice carries no run id. Route it as the run of the last row in the repo's `state.yaml` |
| Refused as a usage error (exit 2), state unchanged | `--run` with `--fleet`, with any command but `enable`, without a family and session, or naming a run that no stage in that repo's queue has |
| Repo slot | Holding only run slots does not stop a chat taking a repo slot that has no live owner at its next human prompt. It never takes a live one |
| Clean-up | `enable --run` drops that repo's other run slots that are lapsed or closed, unless they have a pending wake. It touches no live slot and no other repo's |
| Unchanged | One outstanding wake per chat across all its slots, every cap and cooldown, and `renew`, `release`, `acknowledge` and `--lease-until`, which treat a run slot as any other |

2. **The picture.** In `scripts/lib/fleet_watch.py`:

| Element | Rule |
| --- | --- |
| Row `run_owners` | The live run slots of the repo, as `{RUN_ID: view}` with the same view as `owner`. `owner` stays the repo's own slot. The owner cell adds ` +N run` when there are any |
| `no-live-owner` | Raised when the repo slot has no live owner and some work belongs to a run with no live chat of its own. Work is every stage in flight or pending and every unsettled escalation. An escalation belongs to its stage's run, or to the last row's run when it names no stage. A stage that is not in the queue, or has no run id, belongs to no run |
| `chat-waiting-on-operator` | Also read for each run's chat, by card 367's rules, with the question on that chat's view. One signal per chat, whatever number of slots it holds |
| `routine-wake-held` | A held wake whose `scope` is a run slot is filed under its repo's name, as the text line is. Its subject stays the session |
| `lease-ending`, `delivery-latched`, `wake-unclaimed` | Also raised for each run's chat, with the run id as the subject. The repo slot's keep their empty subject |

3. **The skill.** In `skills/watch-the-watchers/SKILL.md`, the `no-live-owner` row says that only work with neither a live chat for its run nor a live repo chat is the watcher's, and that a run with its own live chat is not. The Standing authority row on working a repo's escalations says the same. One sentence before the signal table says that a chat registered for a run is the repo chat for that run, and what ` +N run` means. Change nothing else.
4. `scripts/wake-run-owner-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- Only the Scope paths may change. Every existing smoke, the frozen tests of cards 367 and 368 included, stays unedited and green.
- With no run slot registered, routing, the picture and its digest are exactly as before, apart from the new JSON fields `run_owners` and `scopes`.
- No cap, cooldown, debounce, lease length or freshness rule changes. The state file version stays 1. The picture never writes.
- The documentation line for `--run` belongs to the card that owns `docs/tick-loop.md`. Do not edit that file.
- Never run `scripts/wakeups.sh` against the real controller home. Set `AUTOMETTA_HOME` to a temporary directory for every command, as the smokes do.
- Prose is British English with no em dashes and none of the words the repo bans.

## Checks

- red: bash scripts/wake-run-owner-contract-smoke.sh
- green: bash scripts/fleet-watch-smoke.sh
- green: bash scripts/wakeups-smoke.sh
- green: bash scripts/action-wake-policy-contract-smoke.sh
- green: bash scripts/per-chat-wake-share-contract-smoke.sh
- green: bash scripts/fleet-escalation-wake-contract-smoke.sh
- green: bash scripts/fleet-slot-explicit-contract-smoke.sh
- green: bash scripts/lease-until-bounds-the-wake-lease-contract-smoke.sh
- green: bash scripts/wake-owner-handoff-contract-smoke.sh
- green: bash scripts/orchestration-lessons-contract-smoke.sh

## Acceptance criteria

1. (P-20261220-7193) Both seats run `bash scripts/wake-run-owner-contract-smoke.sh` and it exits 0 with a `PASS` line for `run-owner`, `reports`, `picture` and `skill`. Baseline: red at `run-owner`, and each other case is red when run alone.
2. Both seats run the other nine Checks and each exits 0. Baseline: all green.
3. Both seats run `bash scripts/fleet-watch-sees-parked-and-waiting-contract-smoke.sh` and `bash scripts/wake-delivery-gaps-contract-smoke.sh`, and each exits 0. They are the frozen tests of cards 367 and 368. Both files are already on the base this card was drafted at and are red there, because the changes they test are not. They turn green when those cards land, which this card depends on, so they are named here and not among the Checks.
4. The verifier reads `git diff <dispatch-base-sha> -- scripts/lib/wakeups.py scripts/lib/fleet_watch.py` with the recorded SHA and confirms these cases, which are the whole of the criterion: (a) `enable codex --run` takes the same path as `enable claude --run`, with the live socket Codex registration already demands (the frozen case sets the family on a registered slot, because a sandbox cannot bind a socket); (b) with no run slot in the state, routing never reads a queue it did not read before.
5. The verifier reads the diff of `skills/watch-the-watchers/SKILL.md` against deliverable 3. The frozen case checks only that the three places mention a run's chat. Read for the meaning: reject wording that lets the watcher take a run whose own chat is live, or that leaves a run with no live chat to nobody.
6. The verifier runs `git diff --name-only <dispatch-base-sha>` and finds only Scope paths.

Anything else the verifier finds goes in `additional_findings` with its reproduction and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/wake-run-owner-contract-smoke.sh`
- **Assertions digest:** `sha256:fa4903660d603a3ed6afbcf8df072c9c7f892a01d75c1e8eb6eecc91a2838bf7`
- **Oracle proof:** At `bd5202a` the smoke exits 1 at `run-owner`, because `--run` is not recognised. Run alone, `reports` is red because no decision names the run slot, `picture` because a repo whose only queued run has its own live chat reads `no-live-owner`, and `skill` because the row does not mention runs. On a stand-in for card 368, which is what this card is dispatched on, all four are red as well. On a stand-in (`wakeups.py`, `fleet_watch.py`, `SKILL.md`) built on cards 367 and 368's, all four pass, on the host and in the Codex sandbox. Forty-nine single changes (`mut379b.py`, results in `mut379-r2.txt` and `mut379c.txt`) were tried: 47 were caught and two are equivalent, because the check that the run is in the queue already refuses the same input. Those files are author scratch, not committed.
- **Residual risk:** Registration is opt-in: until something runs `enable --run` when a run is queued, wakes keep going to the repo's chat. `scripts/fleet-spinup.sh` still looks at the repo slot only, so it offers to start a chat for a repo that a run's chat attends.
- **Preparation receipt:** Harness card, split from 368 at its cold read. Base red, stand-in, mutants and regression rehearsal ran at `bd5202a`. Usage is recorded by the parent.

## Out of scope

- Registering the queueing chat automatically from `scripts/add-stage.sh`, and `scripts/fleet-spinup.sh`.
- The other skills' wording on wake slots.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker and verifier pair: about 100 lines across two Python files, three skill edits and Checks that take about three minutes together. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base; require exit 0 on the candidate. Record revision, command, exit status and observations. The verifier also confirms the frozen digest. Missing evidence, an altered frozen block or a change outside the Scope paths fails acceptance.

## Family-specific notes

The frozen test and the hook wrapper replace the headless-ancestor lookup, so they run the same way under `codex exec` and `claude -p`. `scripts/wakeups-smoke.sh` falls back to a fixture inode where the sandbox denies a socket bind. In the run worktree `state` is a symlink to the subscriber's state; leave it alone.
