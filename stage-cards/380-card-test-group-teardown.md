# Stage card 380: Card-test treats a vanished process group as gone

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/380-card-test-group-teardown
- **Source:** Found while preparing card 354, 22 December 2026.
- **Proposal:** P-20261222-f5d4
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Path claims:** scripts/card-test.sh, scripts/card-test-group-teardown-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 makes one small change to a Python function. Opus 5.6 verifies from the other family and judges whether a live process can still be hidden. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at bc2f860; findings folded in at the commit that adds this line: the time limit and pause given as numbers and frozen, a refusal in the sandbox seat frozen, each fault case made to fail when its stand-in is bypassed, the seat stand-in distinguished from the real Codex sandbox, and the same catch in the classifier named as a residual risk.

## Surfacing concern

After each command, `run()` in `scripts/card-test.sh` sends SIGKILL to the command's process group and expects `ProcessLookupError` when the group is gone. On macOS a group that holds only zombies raises `PermissionError` instead, until their parent reaps them. The row then fails with `[Errno 1] Operation not permitted`, although the command passed.

It happens at random and more often on a busy machine. Measured on macOS 27.4 on 22 December 2026: once in 300 bare calls at a load average of 157. The card 353 smoke failed 3 of 4 runs on the landed script, and 0 of 4 on a scratch copy that also caught `PermissionError`. Card-test replays every Check of every card, so a correct card can be reported red.

In the sandbox seat the effect is quieter. `replay` takes any `PermissionError` there for a missing launcher, so card-test records one `sandbox` WARN and drops every later `sandbox-check-N` row. The card 287 smoke failed that way on the base.

## Objective

A replayed command keeps its own result when its process group has just gone. A live process that card-test cannot stop is still reported.

## Inputs (read these in your own context)

- `scripts/card-test.sh` (`replay_phase`, `run`, `replay`)
- `scripts/card-test-group-teardown-contract-smoke.sh`

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/card-test.sh`: the teardown in `run()`, per the table.

`scripts/card-test-group-teardown-contract-smoke.sh` is the frozen contract test. It is in Path claims only so that it lands with the card. Do not edit it.

## Constraints

| `os.killpg` in the teardown | Behaviour |
|---|---|
| Succeeds | As now: one call, then collect the leader |
| `ProcessLookupError` | As now: the group is gone. Do not call it again. |
| `PermissionError` | Collect the leader if it has exited, without blocking. Pause for 10 to 100 milliseconds, then send SIGKILL to the group again. |
| `PermissionError`, then success or `ProcessLookupError` | The row keeps the command's own result: its exit code, or `timed out after N seconds` |
| `PermissionError` still, 5 seconds after the first one | Make no further call and stop trying and raise it, without waiting for the leader. What follows stays as now: on the host, a FAIL row that carries `Operation not permitted`, and the remaining Checks still run; in the sandbox seat, the `sandbox` WARN with the same text. |

On an idle machine card-test gives up between 5 and 5.5 seconds after the first refusal. The frozen test accepts 4.5 to 10 seconds and 10 to 600 calls, which leaves room for a busy machine but not for a 30-second limit, a single retry, a one-second pause or no pause.

Retrying tells the two causes apart: a zombie goes when it is reaped, and a live process that refuses the signal stays. Do not use `ps` or `pgrep` for this, because the Codex sandbox denies both. Do not simply ignore `PermissionError`, because that would hide a live process.

Change nothing else in `card-test.sh`: no other row, phase name, time-out or exit status. Use standard library Python only. Only the Path claims may change.

## Checks

- red: bash scripts/card-test-group-teardown-contract-smoke.sh
- green: bash scripts/card-test-replays-criterion-commands-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-test-unavailable-contract-smoke.sh
- green: bash scripts/card-test-phase-and-tmux-gap-contract-smoke.sh
- green: bash scripts/card-test-dependency-baselines-contract-smoke.sh

## Acceptance criteria

The verifier checks each criterion. Failure of any criterion is a failure of the stage.

1. Both seats run Check 1 and observe exit 0 and `PASS: 380-card-test-group-teardown` on the candidate (red on the base). Its eight cases are the whole of this criterion:
   - `gone`: a real group that holds only a zombie for 1.5 seconds; the command's exit 0 is a PASS on the host and in the sandbox seat, and the next sandbox row is still there.
   - `failing`: the same group after exit 3 is a FAIL as green and a PASS as red, each naming exit 3, and a plain failing command still fails.
   - `brief`: two refusals and then success; the row says it timed out and the command is dead.
   - `late`: a timed-out leader that dies before the signal arrives; the row says it timed out.
   - `held`: a live member, and separately a live leader, that always refuse; both rows FAIL with the refusal, the next Check passes, and card-test gives up within the stated bounds.
   - `held_seat`: the same refusal in the sandbox seat is the `sandbox` WARN that carries its text.
   - `absent`: `ProcessLookupError` is accepted on one call.
   - `sent`: a successful signal is sent once and kills the process left behind.
2. Both seats run Checks 2 to 6 on the candidate and observe exit 0 on each. The fault this card repairs makes them fail at random on the base, so one green base run each is all that is claimed. On the candidate a failure that carries `Operation not permitted`, or a missing sandbox row, fails this criterion; do not re-run it away.
3. The verifier reads `git diff <dispatch-base-sha> --` for the Path claims with the recorded SHA and confirms that the change is confined to the teardown in `run()` and any constant it needs, that the limit is 5 seconds and the pause between 10 and 100 milliseconds, and that every retry sends SIGKILL and not a probe. Anything else the verifier finds goes in `additional_findings` and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/card-test-group-teardown-contract-smoke.sh`
- **Assertions digest:** `sha256:71d820011be14f9e53a0a91c7f77ee2bbb69edf6d7e5b1b65ff92cbbc44ad0b8`
- **Oracle proof:** At `6d9fa90d` the smoke exits 1 at `FAIL: 380-card-test-group-teardown: gone: check-1: wanted PASS`, with the row `teardown phase, executable bash: [Errno 1] Operation not permitted`. Run alone, `failing`, `brief` and `late` are red for the same row. `held_seat`, `absent` and `sent` are controls and pass on the base. `held` is red because the base makes one call and gives up at once.
- **Residual risk:** `gone` and `failing` use the real macOS behaviour. The other cases wrap `os.killpg` through a `python3` stand-in on `PATH`, because a process that refuses the operator's signal needs another user. That stand-in recognises card-test's present launch, `python3 -I -`. Each case that needs the fault checks that the stand-in ran, so another launch fails those cases; `gone` and `failing` do not need it. The "sandbox" rows in this test come from stage 248's offline seat stand-in, which confines nothing. That the whole smoke also passes inside the real Codex sandbox is separate author evidence, in the receipt below. A zombie that nobody reaps for 5 seconds is still reported as a refusal. `run_classify_with_timeout` in `scripts/spawn-verifier.sh` has the same catch and keeps the fault; it is out of scope here. On a system where a zombie accepts the signal, `gone` would pass without the repair.
- **Preparation receipt:** Harness card. A scratch stand-in (not committed) passed the smoke on the host and under `codex sandbox -P :workspace`, and each of 26 mutants of it failed the case that covers it. The five green Checks ran one at a time, at load averages between 37 and 110. In two runs of each at `581ad996`, the stand-in passed all 10. The base passed 8: `card-test-unavailable-contract-smoke.sh` failed both, once on a host row and once on lost sandbox rows. Its base green comes from three earlier runs the same day on `b7153139`, whose `card-test.sh` is identical. At `6d9fa90d`, with a load average below 16, both trees passed all five once. No preparation usage meter ran.

## Out of scope

The same pattern in `run_classify_with_timeout` in `scripts/spawn-verifier.sh`. The separate `printf: write error: Broken pipe` failure of `scripts/card-lint-smoke.sh` under load. Host access for a Codex verifier (P-20261222-0f4c).

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit and the last output line. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, skipped criteria, an altered frozen block or changes outside Path claims fail acceptance. Record unrelated findings in `additional_findings`.

## Family-specific notes

The Codex worker runs the Checks under workspace-write. They need no network, tmux or process table.
