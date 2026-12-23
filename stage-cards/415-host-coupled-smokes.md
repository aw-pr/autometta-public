# Stage card 415: Four regression smokes stop reading the caller's quota and credential references

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/415-host-coupled-smokes
- **Source:** Weekly backlog, 23 December 2026. Approved on 22 December 2026 in the operator's words, "Approve non-policy, report after (Recommended)".
- **Proposal:** P-20261211-cccc
- **Capabilities:** orchestration
- **Path claims:** scripts/effort-flags-smoke.sh, scripts/state-writable-smoke.sh, scripts/local-route-smoke.sh, scripts/verifier-route-matrix-smoke.sh, scripts/host-coupled-smokes-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium for a few fixture lines in four smokes. Opus 5.6 independently checks that no assertion was lost and no quota gate was switched off to get there.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

Four regression smokes start real spawn scripts, which read the caller's quota snapshot and credential references. `autometta card-test` gives a Check a fresh home with neither, so the smokes are red there and green from a plain seat, and a card cannot list them. The same smokes also go red on the operator's own seat whenever the Codex window is used up. At `7c1cc006`:

- `scripts/effort-flags-smoke.sh`, `scripts/state-writable-smoke.sh` and `scripts/local-route-smoke.sh` start a Codex worker that is refused with `Codex quota reading unavailable`. Card 292 gave the first two a private controller home and left their quota to its own test harness.
- `scripts/verifier-route-matrix-smoke.sh` needs a Claude subscription reference to be declared. Without the operator's own reference file no credential pair is resolved, so the route guard has nothing to refuse and the smoke reads `sdk (manifest)`.

## Objective

The four smokes give the same result whatever quota reading and credential references their caller has.

## Inputs (read these in your own context)

- `scripts/host-coupled-smokes-contract-smoke.sh` (frozen). Read it first.
- The four smokes in Path claims.
- `scripts/claude-chrome-smoke.sh`: the private quota snapshot that card 292 gave it. Follow it.
- `op-refs.sh`: how `AUTOMETTA_LOCAL_REFS` is chosen before the operator's own file.

## Deliverables

1. `scripts/effort-flags-smoke.sh`: before the first spawn, a private `AI_QUOTA_DIR` under the smoke's existing temporary tree with a current low-use snapshot for `claude` and `codex`, and `AUTOMETTA_CODEX_LIVE_READ=0` and `AUTOMETTA_CLAUDE_LIVE_READ=0`, all exported.
2. `scripts/state-writable-smoke.sh`: the same.
3. `scripts/local-route-smoke.sh`: the same.
4. `scripts/verifier-route-matrix-smoke.sh`: a fixture reference file under its existing temporary directory that declares a made-up Claude subscription reference, named by an exported `AUTOMETTA_LOCAL_REFS` before the first transport probe.

## Constraints

- Admission runs as normal. No smoke gains a quota, pace or reserve override. The `AUTOMETTA_IGNORE_RESERVE=1` already in the panel helper of `scripts/effort-flags-smoke.sh` stays where it is.
- Snapshot times are relative to the run, never a fixed date.
- Every existing assertion, stub and `AUTOMETTA-CONTRACT-NONE` line stays. The frozen block in `scripts/effort-flags-smoke.sh` belongs to card 101 and does not change; card 301's test pins its digest.
- Everything a smoke adds lies in the temporary tree its existing EXIT trap removes.
- No change to the spawn scripts, the quota reader, the route guard, `op-refs.sh` or `scripts/card-test.sh`.

## Checks

- red: bash scripts/host-coupled-smokes-contract-smoke.sh
- red: bash scripts/effort-flags-smoke.sh
- red: bash scripts/state-writable-smoke.sh
- red: bash scripts/local-route-smoke.sh
- red: bash scripts/verifier-route-matrix-smoke.sh
- green: bash scripts/smoke-isolation-contract-smoke.sh
- green: bash scripts/smokes-isolate-controller-home-contract-smoke.sh static
- green: bash scripts/owner-digest-preflight-contract-smoke.sh owner

## Acceptance criteria

The worker and the verifier run all eight Checks from the checkout root, one at a time. Each exits 0 after the change. Checks 2 to 5 are red in card-test's fresh home, which is the defect; on a seat with a current quota reading and the operator's references they may already be green.

1. **The caller's state does not decide the result (P-20261211-cccc).** Check 1. `fresh`: all four smokes exit 0 in the environment card-test gives, with an empty quota directory and no reference file. `exhausted`: the three quota smokes exit 0 while the caller's snapshots read 100% used. `refs`: the route matrix exits 0 while the caller's reference file holds the unfilled placeholder.
2. **Nothing was given up for it.** Check 1 also requires that each smoke makes the same assertions as at the base, that its workers were really started, and that no spawn sees the caller's quota directory, a live read or a new gate override. Checks 6 to 8 stay green.
3. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only claimed paths changed. It reads the diff and confirms the Constraints. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/host-coupled-smokes-contract-smoke.sh`
- **Assertions digest:** `sha256:4f693a3dc06e0b4df50454562bc4e3d67b72f5a5e9b1d5ddcfd48395a9c50afd`
- **Oracle proof:** At `7c1cc006` Check 1 exits 1: `fresh: effort-flags-smoke.sh exits 1: FAIL: codex worker passes -c and model_reasoning_effort=high separately`. `exhausted` fails at the same smoke and `refs` at the route matrix's `a manifest sdk plus subscription resolves to cli (got sdk (manifest))`. All three cases pass on a disposable stand-in, on the host in 72 seconds and in the Codex sandbox. Thirteen altered stand-ins each turned their named case red: in each quota smoke the caller's directory, a gate override and a live read; the caller's reference file, twice; a dropped assertion; a reserve override (`mut415.log`). Checks 6 to 8 exit 0 on the base and on the stand-in (`reg415.log`). Both logs are author scratch, not committed.
- **Residual risk:** The test holds a count and a hash of each smoke's PASS lines, so a later card that adds an assertion to one of the four must amend it. The line about `agent-whoami` is left out because that tool lives outside the repo. Other smokes that read the caller's state were not searched for: the proposal names these four.
- **Preparation receipt:** Harness card. Seats checked, consumers of the four smokes searched for, base red and stand-in green recorded, mutants run, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

Labelling a host-coupled Check in `scripts/card-test.sh`, the other option the proposal gave. Any other smoke.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker/verifier pair, for fixture lines in four smokes. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen block or a change outside Path claims fails acceptance.

## Family-specific notes

Everything runs offline against stub agents. Check 1 takes about a minute. No Check needs the process table or live credentials.
