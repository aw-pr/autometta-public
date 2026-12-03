# Stage card 224: The contract gate refuses a frozen block that has no END marker

## Metadata

- **Authored:** 2026-12-03
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Original draft:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/224-contract-gate-end-marker
- **Proposal:** P-20261203-237e
- **Also closes:** none
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 3 December 2026 ("why dont we split model families like normal?"): cross-family pairing, Codex worker on the OpenAI subscription and Claude verifier, run from the autometta-batch clone. GPT-6.2 Sol is enough for a narrow fix to one awk function and one message, with an exact table of cases to follow. Claude Opus 5.5 verifies because this card changes harness scripts, where the run-design default is a premium Claude verifier: a cheap tier that games a harness smoke games every later run.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, read-only shared review on 3 December 2026.

## Surfacing concern

`scripts/check-contract-test-gate.sh` digests a frozen block that was never closed. `extract_block` switches `inblk` on at the BEGIN marker and off at the END marker, and prints every line while it is on; when the file has no END marker the block simply runs to the end of the file, and `digest_block` hashes that. `print` therefore exits 0 on a test file whose BEGIN has no matching END, and a file whose last line is the END marker gives the same digest with or without it, so deleting that one line is invisible to the digest (P-20261203-237e, reproduced on dev f92d43f in a disposable copy; evidence `state/verifiers/185-shared-card-preflight.json#additional_findings`). `--verify-card` already refuses the shape (`named_oracle` requires exactly one BEGIN and one END with BEGIN first), so the strictest path and the most used one disagree: `print` is what an orchestrator pastes into a card's `Assertions digest`, what `scripts/card-lint.sh` recomputes and what `scripts/lib/referee.py` records, and the staged and `--worktree` gates digest every changed `scripts/*-smoke.sh` the same way.

The operator approved the change on 3 December 2026 ("okay ill take your recomendations card it up", weekly review).

## Objective

`print` and every digesting path in `scripts/check-contract-test-gate.sh` refuse a test file whose BEGIN marker has no END marker after it: exit 1, a message on stderr that names `AUTOMETTA-CONTRACT-END`, and no digest on stdout.

Definitions this card fixes, so no seat has to infer them:

- **Open block.** A block is open when, after the last line of the file, the most recent marker seen is a BEGIN: a BEGIN line was read and no END line followed it. A marker is a line containing the marker text, as `extract_block` matches today (`index($0, marker)`).
- **Grammar of `extract_block` after the change.** One row per file shape; the oracle asserts one case per row.

| Row | File shape | `print` exit | `print` stdout | `print` stderr |
|---|---|---|---|---|
| G1 | No BEGIN marker | 1 | empty | `contract-gate: no AUTOMETTA-CONTRACT-BEGIN marker found` (unchanged) |
| G2 | One BEGIN, then an END after it | 0 | `sha256:` of the lines strictly between them (unchanged) | empty |
| G3 | One BEGIN, no END anywhere | 1 | empty | a `contract-gate:` line naming `AUTOMETTA-CONTRACT-END` |
| G4 | One BEGIN, with an END only before it | 1 | empty | as G3 (the block is open at the end of the file) |
| G5 | Two or more BEGIN markers, whatever the ENDs | 1 | empty | `contract-gate: more than one frozen block in file; one block per test` (unchanged; it takes precedence over G3) |
| G6 | One BEGIN, an END, then a further END | 0 | the same digest as G2 for the same block (a stray later END is ignored, as today) | empty |
| G7 | G2 with the END as the last line, with and without a final newline | 0 | one digest for both (unchanged) | empty |

- **Digesting paths.** The paths in `scripts/check-contract-test-gate.sh` that digest a block: `cmd_print`, and `cmd_gate` in `staged` and `worktree` modes (through `digest_block`). The gate counts a refused block as one violation, as it does for G1 and G5 today, and names the file: the warning for that file contains the file path and `AUTOMETTA-CONTRACT-END`.
- **Callers and what each sees after the change.** The worker records this table in its envelope with the line it checked.

| Caller | Today | After |
|---|---|---|
| `check-contract-test-gate.sh print <file>` (operators, smokes, `scripts/lib/referee.py` `digest`) | exit 0 and a digest to end of file | exit 1 for G3 and G4; G1, G2, G5, G6 and G7 as in the table. `referee.py` raises `CalledProcessError` from `check_output`, which its ruling handler already catches (line 416), so a ruling that names such a file is refused, not applied |
| `check-contract-test-gate.sh` (staged) and `--worktree` | digest to end of file; no violation | one violation for the file, naming it; exit 1. For a `scripts/*-smoke.sh` candidate that is not the card's named oracle this is new behaviour |
| `check-contract-test-gate.sh --verify-card <card>` (`scripts/tick.sh` through the verifier preflight and `scripts/verify-sdk.py`, `scripts/phat-controller.sh` reassessment, `scripts/card-test.sh`) | `named_oracle` already refuses a named oracle without exactly one BEGIN and one END, BEGIN first; the worktree gate then digested other changed files to end of file | the named oracle is refused exactly as before; other changed candidates with an open block are refused by the worktree gate. The checker still writes only `contract-gate:` lines to stderr, so `verify-sdk.py` still classifies the exit as a refusal, not a fault |
| `scripts/card-lint.sh` `contract_test_finding` | on non-zero `print` it sets the recomputed digest to empty and reports "replace Assertions digest with the output of ... print", advice that cannot work for G3 and G4 | reports the gate's own stderr line as the `contract-test` finding when `print` exits non-zero |
| `scripts/add-stage.sh` `validate_contract_test` | checks only that the card's digest has the form `sha256:` and 64 hex digits; never runs `print` | unchanged |
| `scripts/*-contract-smoke.sh` and other smokes that call `print` on a fixture | fixtures all carry an END marker | unchanged; criterion 2 proves it |

- **No digest changes.** For every test file in the repository that a stage card names in a `Test file:` line, the output of `print` after the change is identical to its output before, including the files it refuses or cannot find today. Criterion 3 is the command.

## Inputs (read these in your own context)

- `scripts/check-contract-test-gate.sh` (`extract_block`, `digest_block`, `cmd_print`, `cmd_gate`, `named_oracle`)
- `scripts/card-lint.sh` (`contract_test_finding`, about lines 195 to 222)
- `scripts/lib/referee.py` (`digest`, and the handler near line 416)
- `scripts/verify-sdk.py` (`_run_contract_checker`, `_checker_verdict`)
- `scripts/gate-smoke.sh`, `scripts/gate-consistency-smoke.sh`, `scripts/contract-optout-smoke.sh`, `scripts/card-lint-smoke.sh` (existing gate and lint regressions; read for fixture style only)
- `docs/dispatch-contract.md` (Contract tests, the gate verbs, about lines 248 to 272)
- `scripts/contract-gate-end-marker-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/check-contract-test-gate.sh`: `extract_block` exits with a new status when the block is open at the end of the input, after the existing 3 and 4 checks so G5 keeps precedence; `digest_block` turns that status into a `die` that names `AUTOMETTA-CONTRACT-END`; `cmd_gate` names the file when `digest_block` refuses it. Header comment of `extract_block` lists the new exit status. No change to `named_oracle`, the markers or any other verb.
2. `scripts/card-lint.sh`: `contract_test_finding` returns the gate's stderr line when `print` exits non-zero, instead of the "replace Assertions digest" advice. Nothing else in the file changes (card 225 edits it next).
3. `docs/dispatch-contract.md`: one sentence in the Contract tests section saying `print` and the gates refuse a frozen block with no END marker.
4. `scripts/contract-gate-end-marker-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

## Constraints

No new dependency and no new verb or option. G1, G2, G5, G6 and G7 behave as on the base, byte for byte on stdout and stderr. The checker keeps writing only `contract-gate:` lines to stderr. No marker text, `named_oracle` rule, exit code of `--verify-card` or `--read-declaration` output changes. Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Paths in committed material are repo-relative.

## Checks

- red: bash scripts/contract-gate-end-marker-contract-smoke.sh
- green: bash scripts/gate-smoke.sh
- green: bash scripts/gate-consistency-smoke.sh
- green: bash scripts/contract-optout-smoke.sh
- green: bash scripts/card-lint-smoke.sh

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/contract-gate-end-marker-contract-smoke.sh` and it exits 0. Baseline: red on the dispatch base (to be recorded at oracle authoring; expected failures on G3, G4, the staged and worktree gate cases and the card-lint message case, with G1, G2, G5, G6 and G7 green as controls). The test runs the real `scripts/check-contract-test-gate.sh` and `scripts/card-lint.sh` against fixture files and a fixture Git repository in temporary directories and asserts one case per grammar row: (g1) through (g7) as in the table above, each on `print`; (gate-staged) a staged `scripts/*-smoke.sh` fixture with an open block exits 1 with a warning naming the file and `AUTOMETTA-CONTRACT-END`, and the same fixture with its END restored exits 0; (gate-worktree) the same two outcomes under `--worktree`; (verify-card) `--verify-card` on a card whose named oracle has an open block exits 1 and the card with the END restored exits 0; (lint-message) `card-lint.sh` on a card whose test has an open block reports a `contract-test` finding that contains the gate's `AUTOMETTA-CONTRACT-END` message and not the text "replace Assertions digest"; (digest-stable) the frozen block of a fixture with its END as the last line digests the same as the base script computed for it. The list is the whole of this criterion.
2. Both seats run each listed regression offline and require exit 0: `bash scripts/gate-smoke.sh`, `bash scripts/gate-consistency-smoke.sh`, `bash scripts/contract-optout-smoke.sh`, `bash scripts/card-lint-smoke.sh`, `bash scripts/card-check-contract-smoke.sh`, `bash scripts/card-test-contract-smoke.sh`, `bash scripts/referee-contract-smoke.sh`, `bash scripts/reassessment-smoke.sh`, `bash scripts/fix-collect-contract-smoke.sh`, `bash scripts/fix-loop-contract-smoke.sh`, `bash scripts/fix-loop-follow-ups-contract-smoke.sh`, `bash scripts/fixer-role-follow-ups-contract-smoke.sh`, `bash scripts/contract-gate-reliable-contract-smoke.sh`, `bash scripts/stacked-start-contract-smoke.sh`. For each command, use a fresh temporary user home and controller directory, set `PHAT_CONTROLLER_HOME` to that directory, unset `AUTOMETTA_HOME`, and set `AUTOMETTA_CLAUDE_LIVE_READ=0` and `AUTOMETTA_CODEX_LIVE_READ=0`. Keep fixture temporary directories outside the checkout. Preparation baseline on `584e397` in the offline Codex workspace-write seat: thirteen green. The only red was card-check-contract, case `11-prefixed`, where strict lint accepted a prefixed digest. This is unchanged-from-base and is judged only on its exit being no worse.
3. Both seats prove that no recorded digest moves. From the repository root, with `BASE=$(git merge-base HEAD dev)` and the base script written to a temporary file with `git show "$BASE:scripts/check-contract-test-gate.sh"`, run the following loop once with each script and require the two outputs to be byte-identical. The loop prints, for every stage card under `stage-cards/` with a `Test file:` line other than `None`, one tab-separated line of card, test path and either the output of `print`, `MISSING` (no such file) or `REFUSED` (non-zero exit):

```sh
for card in stage-cards/*.md; do
  t="$(sed -n 's/^- \*\*Test file:\*\* *`\{0,1\}\([^` ]*\)`\{0,1\}.*/\1/p' "$card" | head -n 1)"
  case "$t" in ""|None) continue ;; esac
  [ -f "$t" ] || { printf '%s\t%s\tMISSING\n' "$card" "$t"; continue; }
  printf '%s\t%s\t%s\n' "$card" "$t" "$(bash "$GATE" print "$t" 2>/dev/null || echo REFUSED)"
done
```

   Baseline: green by construction (the two scripts are the same on the base). On the dispatch base the output has one line per card that names a test, with 14 `MISSING` or `REFUSED` lines (nine missing paths, five files with no BEGIN marker) that must stay `MISSING` or `REFUSED`; no line may change from a digest to `REFUSED`. Every frozen test under `scripts/` that carries a BEGIN marker already carries an END marker, so no digest may move.
4. Verifier judgement, from the Claude verifier seat. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) Reading the diff: `named_oracle` and every other verb are unchanged, and the new exit status of `extract_block` is checked after the existing 3 and 4 (G5 keeps precedence). (b) The caller table in the Objective is true of the diff: the worker's envelope cites, for `referee.py`, `verify-sdk.py`, `phat-controller.sh`, `card-test.sh`, `tick.sh` and `add-stage.sh`, the line it read and what the caller does with exit 1. (c) The `docs/dispatch-contract.md` sentence says no more than the Objective says. (d) The diff edits no file outside Deliverables 1 to 4 and adds no em dash, banned word or absolute path. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

After the stage 228 amendment, the card 201 regression is red on this preparation base in a-pass and b-default: the old implementation still emits a ceiling of 10. Card 200a also changes to red for its c-cap case. Compare with the same base and require no additional regression.

## Contract test

- **Test file:** `scripts/contract-gate-end-marker-contract-smoke.sh`
- **Assertions digest:** `sha256:fe55469a142770e574a0384d4e958a984f89fc7258f68ed3ec977d7b04f08385`
- **Oracle proof:** Base `584e397` returned exit 1. G3 and G4 emitted a digest and exit 0. Staged and worktree gates accepted an open block; --verify-card accepted an open additional candidate. Lint omitted the expected diagnostic. The closed-block and digest controls passed. The same oracle passed with a minimal correction in a disposable checkout. The whole-corpus comparison covered 147 declarations (nine missing, five refused); base and current gate output were byte-identical.

**Cold-read disposition.** Only the new open-block gate diagnostic needs a path and END marker on one line. G5 print output retains the base bytes. The corpus check was run for 147 declarations, including nine missing and five refused. The standalone digest reference is pinned.

## Out of scope

- A second END marker, an END before the BEGIN with a complete block after it, or any new marker grammar beyond the table.
- Changing `named_oracle`, `--read-declaration`, the NONE marker rules or what the staged and worktree gates select as candidates.
- Re-recording any card's digest; none moves.
- Any change to `scripts/add-stage.sh`, `scripts/lib/referee.py`, `scripts/verify-sdk.py`, `scripts/phat-controller.sh`, `scripts/card-test.sh` or `scripts/tick.sh`; the caller table says why none needs one.

## Budget

- **Preparation allowance:** 10% of the combined one-attempt estimate, including the shared cold read.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2M cache-inclusive tokens for one worker and verifier attempt: one awk status and one message in the gate, one message change in the lint, one doc sentence; the verifier runs the frozen test, fourteen regressions and the digest loop.

## Dispatch envelope

Worker writes `state/envelopes/224-contract-gate-end-marker.json`. Verifier writes `state/verifiers/224-contract-gate-end-marker.json`. The worker cites the frozen test red before the change and green after it, each regression in criterion 2, and the two outputs of the criterion 3 loop with their `cmp` result, and fills the caller table in criterion 4 (b). The verifier cites the line of each caller it read.

## Family-specific notes

The Sol worker uses Codex workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`); the Claude verifier runs through `claude -p` outside the worker sandbox, and judges with the same offline commands. The frozen test runs offline without a GUI: temporary directories and fixture Git repositories only, and no assumption about a `claude -p` or `codex exec` ancestor.
