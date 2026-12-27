# Stage card 417: A verifier lets a busy host settle before its one timeout retry

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/417-retry-waits-for-load
- **Source:** Weekly backlog, 23 December 2026. Carded on the operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261223-08bd
- **Capabilities:** orchestration
- **Path claims:** templates/verifier-prompt.md, scripts/retry-waits-for-load-contract-smoke.sh
- **Worker effort:** low
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at low effort for three sentences in one template. Opus 5.6 independently judges that they grant no second retry and no new excuse.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `4fa6693f`. Findings folded in at the commit titled `card(417): fold in the cold read`.

## Surfacing concern

Item 6 of `templates/verifier-prompt.md` lets a verifier repeat a regression test once when it hit its own time limit, and says nothing about when. On 22 and 23 December 2026 the verifiers of stages 380 and 381 spent repeats while the load average was still far above the host's 12 cores: about 72 for 380, whose second repeat failed the same way, and 19 to 51 for 381, whose only repeat did too. Both verdicts record it. Each cost a verifier dispatch, a referee round and a reassessment. The referee's `environment` ruling was right both times: this is a cost, not a wrong verdict. The limits involved are still fixed at `7c1cc006`, for example the one second in `scripts/tui-smoke.sh`. That smoke raises its limit as an `AssertionError` which names the second, and the verifier of 381 treated it as a timeout. This card leaves that judgement, and every condition for a retry, as it is.

## Objective

The one timeout retry a verifier already has is spent after the host has had up to ten minutes to settle.

## Inputs (read these in your own context)

- `scripts/retry-waits-for-load-contract-smoke.sh` (frozen). Read it first.
- `templates/verifier-prompt.md`: the bullet under item 6 that begins "You may retry a regression test once".
- `scripts/prompt-scratch-and-scope-contract-smoke.sh`, to run but not to edit: the template may not pass 16,000 bytes or 100 lines.

## Deliverables

1. `templates/verifier-prompt.md`: in that bullet, just before "Report both runs in `additional_findings`", add three short sentences. Before the retry, run `uptime`. If the one-minute load exceeds the logical core count, wait until it no longer does, for at most ten minutes, keeping budget for the retry, then retry either way. Report the first and last load, meaning before and after the wait. How often to look is the verifier's choice.

## Constraints

- Only add. No existing sentence of the template changes or moves.
- The template has 258 bytes left under its frozen limit and the stand-in uses 227 of them. The last sentence of Deliverable 1 explains the wording and is not added to the template.
- The conditions for a retry stay as they are: once, only for a declared timeout, with the same command, candidate and limit, inside the remaining verifier budget. Load alone still qualifies nothing.
- The wait changes no verdict. A retry that fails is still recorded as FAIL under item 9.
- No dispatch is held for load, and no smoke's own limit changes.

## Checks

- red: bash scripts/retry-waits-for-load-contract-smoke.sh
- green: bash scripts/retry-waits-for-load-contract-smoke.sh once elsewhere
- green: bash scripts/timeout-retry-contract-smoke.sh
- green: bash scripts/prompt-scratch-and-scope-contract-smoke.sh
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh
- green: bash scripts/verifier-evidence-writes-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all six Checks from the checkout root, one at a time. Each exits 0 after the change.

1. **The retry waits (P-20261223-08bd).** Check 1, inside the retry rule of item 6: `reads_load`, `waits` (until the load is down to the logical core count, at most ten minutes, budget kept for the retry, then the retry either way) and `reports`.
2. **It is still one retry.** Check 2: `once` keeps the rule's existing limits and the template's size, and `elsewhere` finds no load rule outside it. Checks 3 to 6 stay green.
3. **It reads as meant.** The verifier quotes the added sentences and confirms that they contradict nothing else in item 6 or item 11, and that `git diff <dispatch-base-sha> -- templates/verifier-prompt.md` with the recorded base shows additions only within that one line.
4. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only claimed paths changed.

Criteria 3 and 4 are the whole of the verifier's own judgement. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/retry-waits-for-load-contract-smoke.sh`
- **Assertions digest:** `sha256:55e0cad265bb001359885733c05fb4b07b6714779084f4aff63e368ba6825251`
- **Oracle proof:** At `7c1cc006` Check 1 exits 1: `reads_load: no sentence reads the load before the retry: 0 sentences, want 1`. `waits` and `reports` are red too. `once` and `elsewhere` are controls and pass on the base. All five pass on a disposable stand-in of 15,969 bytes, on the host and in the Codex worker sandbox. Fourteen altered stand-ins each turned their named case red, among them a second retry, no time limit, an arbitrary short wait and the wording in a comment (`mut417.log`, `mut417b.log`). 24 existing smokes that name the verifier prompt have the same exit on the base and on the stand-in (`reg417.log`): all 0 except `scripts/cwd-independence-smoke.sh` and `scripts/panel-receipts-contract-smoke.sh`, which exit 1 on both and are not Checks. The logs and the stand-in are author scratch, not committed.
- **Residual risk:** The test finds the instruction in its place, not whether a verifier obeys it. Ten minutes will not outlast every busy spell, and then the retry behaves as it does today. An SDK verifier has no shell and never had a retry to spend.
- **Preparation receipt:** Harness card. Seats checked, every smoke that reads the template run on base and stand-in, base red and mutants recorded. Usage recorded by the parent.

## Out of scope

Two other options from the proposal. Holding a verifier dispatch while the load is high would be a new gate in `scripts/tick.sh`, with a threshold for the operator to set. Scaling the known limits by load would change what other cards' frozen tests accept.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1M cache-inclusive tokens per worker/verifier pair, for three sentences in one file. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Path claims fails acceptance.

## Family-specific notes

Everything runs offline. No Check needs the process table.
