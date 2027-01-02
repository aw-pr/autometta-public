# Stage card 513: The fleet watcher can reach the operator and keeps reservations true

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/513-fleet-guidance
- **Source:** Harness reviews of 29 and 31 December 2026. Operator, 29 December 2026: "yes to all as recommended, card the trigger and standing yes". Operator, 31 December 2026, on the batch plan: "Yes to all please and take your recomednations". P-20261229-682c was approved on 31 December under the standing yes (P-20261229-6bf5).
- **Proposal:** P-20261229-3077
- **Also closes:** P-20261229-682c
- **Capabilities:** orchestration
- **Depends on:** 510-verifier-waits-for-evidence
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** skills/watch-the-watchers/SKILL.md, templates/stage-card.md, scripts/fleet-guidance-contract-smoke.sh
- **Pairing rationale:** Bounded wording against a frozen test, by Sol 6.2 at medium effort. Opus 5.6 reads it for meaning from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026, read-only at f7215c07, no blockers and no gaps

## Surfacing concern

- **P-20261229-3077.** On 28 December the laptop's battery fell to 7 per cent with the operator away. The fleet watcher had asked at the start whether to send push notifications and never tried one. Nothing could reach the operator, and nobody had said so.
- **P-20261229-682c.** On 29 December the operator moved one repo's run behind two others. The watcher told the three chats and left a shared handoff saying that the first repo had the GPU from 22:00. A worker and a verifier in emergence-lab read that line and left their browser suites unrun, which cost card 227 an attempt.
- Card 512 adds two signals to the fleet picture, `fleet-owner-silent` and `chat-held-at-prompt`. The skill's table is where a chat learns what to do about a signal.

## Objective

The watcher learns before the operator leaves whether anything can reach them, corrects every shared reservation when the order changes, and knows the two new signals. A worker takes a reservation only from its card or live state.

## Inputs (read these in your own context)

- `scripts/fleet-guidance-contract-smoke.sh` (frozen). Read it first; it names the words each rule must carry.
- `skills/watch-the-watchers/SKILL.md`: "Before the operator leaves", step 3; "Reading the picture"; "Talking to the repo chats"; "Hard stops".
- `templates/stage-card.md`: "Constraints".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `skills/watch-the-watchers/SKILL.md`:
   - "Before the operator leaves", step 3, "Reaching the operator": test the push route once. If it is off or the test does not arrive, say plainly before the operator leaves that nothing can reach them, and name what will wait for their return.
   - "Talking to the repo chats": when the running order changes, correct every shared file that states a host or GPU reservation in the same step as relaying the order. A file that belongs to a live chat's repo is that chat's to correct, so the message names the file and the line. This keeps the hard stop on acting in a repo whose chat is alive.
   - "Reading the picture": the two rows below.
2. `templates/stage-card.md`, Constraints: a visible list item after the placeholder, so that every new card carries it. Take a host or GPU reservation from this card or from live state, never from another repo's handoff.
3. `scripts/fleet-guidance-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

| Signal | First owner | What the row says |
| --- | --- | --- |
| `chat-held-at-prompt` | the operator | A tool call has waited 15 minutes to start, probably for permission, and the chat hears nothing meanwhile. Tell the operator which chat and tool. Never answer the prompt for them |
| `fleet-owner-silent` | the operator | The fleet chat has taken no turn for two check-ins. A repo chat that sees it tells the operator. A fleet chat resting until a window reset shows it too. If you are the fleet chat, find what held you and log it |

## Constraints

- Add at most 25 lines across the two files.
- The watcher gains no authority: no new nudge, no write in a repo whose chat is alive.
- Do not change `scripts/`, apart from the frozen test. The rows stand whether or not card 512 has landed.
- Add no heading, renumber nothing and change no existing sentence.
- No proposal ids, card numbers or project names in the added prose.
- Use plain `rm` with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/fleet-guidance-contract-smoke.sh
- green: bash scripts/fleet-guidance-contract-smoke.sh kept
- green: bash scripts/fleet-watch-sees-parked-and-waiting-contract-smoke.sh skill
- green: bash scripts/questions-go-up-to-the-fleet-chat-contract-smoke.sh
- green: bash scripts/unwatched-fleet-escalates-contract-smoke.sh
- green: bash scripts/paused-tick-is-announced-contract-smoke.sh
- green: bash scripts/wake-lease-until-contract-smoke.sh
- green: bash scripts/guidance-where-the-reader-meets-it-contract-smoke.sh
- green: bash scripts/card-template-smoke.sh
- green: bash scripts/card-template-fields-smoke.sh
- green: bash scripts/card-lint-checks-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1. The verifier also reads each rule against its deliverable, since the cases find elements and not meaning.

1. **The push route (P-20261229-3077).** `push_route`, read against deliverable 1.
2. **Reservations (P-20261229-682c).** `running_order` and `reservation_in_the_card`, read against deliverables 1 and 2. Reject wording that lets the watcher edit a file in a repo whose chat is alive.
3. **The two signals.** `new_signals`, read against the table.
4. **Nothing else moved.** `kept` and Checks 3 to 11. The verifier confirms the Constraints from the diff.
5. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed.

Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/fleet-guidance-contract-smoke.sh`
- **Assertions digest:** `sha256:5acf6e9f66a108305727b12401a2f29ef8623c7daa6660f91388f2feb9168c75`
- **Oracle proof:** At `a0b780d3` Check 1 exits 1. First failure, `push_route: skills/watch-the-watchers/SKILL.md, step 3: no single list item or paragraph carries the rule`. The other three rule cases are red too, and `kept` passes there as the control. A disposable stand-in passes all five. Twelve single changes to it each turned a case red, among them each rule weakened or left out, a row with the wrong owner and a kept line removed. Author scratch, not committed.
- **Residual risk:** The test finds elements in the right place, not meaning, so the verifier reads the diff.
- **Preparation receipt:** Harness card. Base red, stand-in and altered stand-ins recorded. Regression rehearsal, on the merged stand-ins of cards 506, 507, 508 and 513: stopped at 70 of 118 smokes, all exit 0, Checks 3, 4, 6 and 8 to 11 among them. Checks 5 and 7 and the other smokes were not run on a stand-in, and none was merged with card 510's; the parent runs the full suite on the merged result. card-test: run by the parent on the admission commit.

## Out of scope

`scripts/lib/fleet_watch.py` (card 512). A push route of our own. `templates/worker-prompt.md` and `templates/verifier-prompt.md`. Cards already written.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.3M cache-inclusive tokens per worker/verifier pair. 495-review-standing-yes, guidance in a skill and one document, took 1.4M, and 493-guidance-where-the-reader-meets-it, the same shape as this card, took 0.8M. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

None. The test reads repository files. It needs no network, provider or process table.
