# Stage card 452: Three smokes judge the whole of what a dispatch passed

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/452-three-smokes-read-the-whole-capture
- **Source:** Backlog after the 24 December cutover. The operator chose this scope on 24 December 2026, "Owed work + 1ac0". The work is owed after cards 415 and 438.
- **Capabilities:** testing
- **Path claims:** scripts/effort-flags-smoke.sh, scripts/state-writable-smoke.sh, scripts/local-route-smoke.sh, scripts/three-smokes-read-the-whole-capture-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium effort for a known repair in three smokes. Opus 5.6 independently checks that no assertion was weakened.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

Card 438 repaired two dispatch smokes and left the same faults in three that card 415 then claimed for another purpose. At `f0ee1f6e`:

- **A match read as a miss, and a miss read as a pass.** `scripts/effort-flags-smoke.sh`, `scripts/state-writable-smoke.sh` and `scripts/local-route-smoke.sh` run `printf ... \"$argv\" | grep -q` under `pipefail`, where `$argv` holds the whole prompt. `grep -q` stops at its match, `printf` can then die of SIGPIPE and the pipeline returns 141. Where the check wants a match it fails. Where it wants none it passes although the argument is there. Card 438's author measured 867 misses in 12,000 on the same line shape at a load of about 74.
- **A capture read before it is written.** The stubs write their capture one argument or one line at a time, and the reader takes the file as soon as it is not empty. `dispatch_route` in `scripts/local-route-smoke.sh` does not wait at all, and `dispatch_local` there gives up after 3 seconds.
- **An empty capture satisfies an assertion of absence.** \"no route drops the sandbox to silence the prompt\", \"claude worker passes no --add-dir\" and the no-effort checks all pass when nothing was captured. On the host, with a stub that is one process slower, the sandbox check passes at the base although every dispatch carries `--dangerously-bypass-approvals-and-sandbox`.

The fourth smoke card 415 claimed, `scripts/verifier-route-matrix-smoke.sh`, has no stub and pipes one short line. It needs nothing.

## Objective

The three smokes read the whole of a capture, however large, from a stub that finishes within their wait of 100 polls of 0.1 seconds, which is at least 10 seconds. A capture that has not arrived by then fails the smoke with its `FAIL:` lines. No check passes on a partial capture, and no check that reads an argument, present or absent, passes on an empty one. The fail-closed checks of `local-route` still expect an empty capture, and each sits beside a check of the recorded process id, which does not depend on the wait.

## Inputs (read these in your own context)

- `scripts/three-smokes-read-the-whole-capture-contract-smoke.sh` (frozen). Read it first.
- The other three smokes in Path claims.
- `scripts/mcp-isolation-smoke.sh` and `scripts/claude-chrome-smoke.sh`: the repair card 438 made. Follow it.

## Deliverables

1. In all three smokes the main `op-fetch` stub writes its capture whole or not at all: it writes to `$AUTOMETTA_SMOKE_CAPTURE.part` with `printf` and then `mv`s it into place, as card 438 did. In `scripts/local-route-smoke.sh` the `CODEX_HOME=` line stays first in the capture.
2. No `grep -q` in the three smokes reads from a pipe, with one comment in each file that says why. Captured argv reaches it as a here-string or from a variable that already holds the output of the first command. This includes the adjacent-pair helpers: a first `grep -A1` that still has output to write when `grep -q` stops dies of SIGPIPE like any other writer.
3. Every assertion that an argument is absent also requires a non-empty capture. This covers `argv_lacks` in two smokes and the inline checks of `scripts/local-route-smoke.sh`.
4. In `scripts/local-route-smoke.sh`, `dispatch_route` waits for the capture as `dispatch_local` does, and both wait up to 100 polls of 0.1 seconds, as the other two smokes do.

## Constraints

- Each smoke prints the same PASS lines as at the base. No assertion, expected value or message is removed or renamed.
- The frozen block in `scripts/effort-flags-smoke.sh` belongs to card 101 and does not change. Its helpers lie outside the block. Card 101's test is that smoke, and no case of it changes result: at the base and on a stand-in it printed the same 26 PASS lines. Its absence cases now also fail when nothing was captured, which their own wording, "still dispatches", already requires, so this is a repair and not an amendment.
- Each smoke keeps its stub at `$stub_dir/op-fetch` and keeps exactly one line `chmod +x \"$stub_dir/op-fetch\"`. The frozen test wraps the stub there.
- The quota snapshot and reference fixtures of card 415 and the one reserve override in `capture_dispatch` stay as they are.
- No product script, template or other smoke changes. British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/three-smokes-read-the-whole-capture-contract-smoke.sh pipe
- red: bash scripts/three-smokes-read-the-whole-capture-contract-smoke.sh flood
- red: bash scripts/three-smokes-read-the-whole-capture-contract-smoke.sh half
- red: bash scripts/three-smokes-read-the-whole-capture-contract-smoke.sh late
- red: bash scripts/three-smokes-read-the-whole-capture-contract-smoke.sh hidden
- green: bash scripts/three-smokes-read-the-whole-capture-contract-smoke.sh bites
- red: bash scripts/three-smokes-read-the-whole-capture-contract-smoke.sh silent
- green: bash scripts/host-coupled-smokes-contract-smoke.sh
- green: bash scripts/smoke-isolation-contract-smoke.sh
- green: bash scripts/owner-digest-preflight-contract-smoke.sh owner
- green: bash scripts/smokes-isolate-controller-home-contract-smoke.sh static

## Acceptance criteria

The default limit of 600 seconds for one Check is enough: the longest case took about 3 minutes on a host at a load above 90.

The worker and the verifier run all eleven Checks from the checkout root, one at a time. Each exits 0 after the change.

1. **Size does not decide.** Checks 1 and 2: all three smokes pass with a prompt larger than a pipe, and with thousands of matching lines after the pair a check wants.
2. **A capture is read whole.** Check 3: all three pass when the stub waits before each line it writes.
3. **A late stub within the wait does not decide.** Check 4: all three pass when the stub starts four seconds late.
4. **A forbidden argument is still seen.** Check 5: with a large prompt each smoke fails at the named assertions when every dispatch carries the argument. Check 6 is a control with the ordinary prompt and stays green.
5. **Nothing captured is not absence.** Check 7: each smoke fails at the named assertions when the stub records nothing.
6. **Nothing was given up.** Check 8 holds the PASS lines of each smoke to their count and hash at card 415's base, and Checks 9 to 11 stay green. The verifier also reads `git diff <dispatch-base-sha>` over the three smokes and confirms that every check still tests the same argument against the same value, including the panel stub and the negative `! grep` terms, which no frozen case isolates, that no `grep -q` reads from a pipe, and that both waits in `local-route` are 100 polls of 0.1 seconds.
7. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only files under Path claims changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/three-smokes-read-the-whole-capture-contract-smoke.sh`
- **Assertions digest:** `sha256:2b4f37d183477c790c9f9d41a6bbe972ab327df8bf7b061935643a1214365927`
- **Oracle proof:** At `f0ee1f6e` six cases exit 1, and `bites` is a control that passes there; card-test replays each on the host and in the Codex sandbox. `pipe`: `local-route-smoke.sh exits 1 with a prompt larger than a pipe: FAIL: local worker argv carries --oss`. `flood` and `half`: `effort-flags-smoke.sh exits 1`, at `FAIL: claude worker passes --effort and high as separate arguments`. `late`: `local-route-smoke.sh exits 1 when the stub starts four seconds late`. `hidden`: `effort-flags-smoke.sh although every dispatch carries --effort: no FAIL at: claude worker with no effort field still dispatches`. `silent`: no FAIL at `claude CLI verifier with no effort field still dispatches unchanged`. All seven pass on a disposable stand-in. Mutants of the stand-in each turned their named case red: a capture not written whole in each of the three stubs; no wait in `dispatch_route`; 30 polls in `dispatch_local`; a piped absence check in each smoke; a piped `--oss` check; `grep -A1 | grep -q` restored in each of the four adjacent-pair places, under `flood`; and an absence check that takes an empty capture, once in each of two smokes and twice in `local-route`. Base and stand-in both exit 0 for `host-coupled-smokes`, `smoke-isolation`, `owner-digest-preflight owner`, `mcp-isolation`, `verifier-bake-off-route` and `smokes-isolate-controller-home static`. The contract gate accepts a candidate that changes all three claimed smokes. Logs are author scratch, not committed (`standin.log`, `reg.log`, `round2.log`, `eff-base.log`, `eff-stand.log`).
- **Residual risk:** A stub that needs more than the wait fails the smoke; the card does not promise more. `silent` shortens the smokes' own polls through the names of their three waiting functions; a renamed one only makes the case slower. `half` slows only a capture written with `printf`, and says so if the stub stops using it. `bites` leaves out the sandbox assertion, which at the base reads without waiting and so depends on timing. `silent` cannot empty the panel's captures without emptying the main stub's in the same run, so its panel assertions share that one wrapper. Other smokes that pipe captured text into `grep -q` were not surveyed.
- **Preparation receipt:** Harness card. Base red and stand-in green recorded, mutants run, callers of the three smokes searched for and run on both trees, gate rehearsed on a candidate. Usage recorded by the parent.

## Out of scope

`scripts/verifier-route-matrix-smoke.sh`, the two smokes card 438 repaired, the fail-closed checks that want an empty capture, and every product script the smokes test.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, for a known repair in three smokes. Comparable: card 415, whose first worker attempt used 2.85M tokens. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE stage-cards/452-three-smokes-read-the-whole-capture.md`, FILE outside the deliverables, and repeat the same call while it exits 3. Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, a changed frozen block or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, jq, yq and Python 3. Every home and repo is disposable, and no agent or network is used. The frozen test takes about seven minutes in all, and Check 3 about two. No Check needs the process table or live credentials.
