# Stage card 212: The contract gate refuses only what is wrong

## Metadata

- **Authored:** 2026-12-01
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/212-contract-gate-reliable
- **Proposal:** P-20261130-ebe5
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 1 December 2026: this batch runs on the OpenAI subscription in a separate clone of the repo while the Claude session is short, so this is a same-family pairing. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work. GPT-6.1 Sol verifies, because GPT-6.2 Sol verdicts ran 27 FAIL to 1 PASS in this repo (P-20261130-4abc). The cost is a verifier that shares the worker's blind spots; the compensating control is one Claude Opus review of the whole batch diff before the clone's dev is merged into the main checkout.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, independent read-only session on 1 December 2026. Added an ordinary-refusal case for reassessed stages through both verifier routes, checking the candidate receives its base and the base tree never runs.

## Surfacing concern

`scripts/check-contract-test-gate.sh` refuses a correct tree at random. It runs under `set -euo pipefail` and tests markers with `"$content" "$f" | grep -q MARKER`. `grep -q` leaves at its first match; when the file is larger than the pipe buffer the writer is still writing, takes SIGPIPE, and `pipefail` turns the match into a miss. The gate then reports a marked file as unmarked. The same exposure sits in `card_path_from_marker` (an `awk` that exits at the first match, assigned without a guard).

The cost has been paid twice:

- Card 207a, attempt 2 (30 November 2026). The tick refused `scripts/tui-smoke.sh` (37,850 bytes, `AUTOMETTA-CONTRACT-NONE` on line 2) with "no AUTOMETTA-CONTRACT-BEGIN marker found", classed the refusal as `implementation`, and spent a recovery attempt on a candidate that was sound. The verifier then measured 6 of 60 serial `--base` runs refused on that file, with two different false messages, against 40 of 40 passes from a copy of the checker that reads all its input. The orchestrator's own count was 2 false of 200 concurrent bare pipelines and 0 of 300 serial ones. Evidence: `state/uat/207a-attempts-display/reassess-2-evidence.md`, `state/verifiers/207a-attempts-display.json` (the `HARNESS:` lines).
- Emergence-lab card 157 (10 November 2026): the same pipeline returned 141 once a file passed the pipe buffer. That repo patched its vendored copy; P-20261110-019f asked for the upstream fix and is merged into P-20261130-ebe5.

Two further defects made the first one expensive (P-20261130-3ad5, same review):

- The classifier in `scripts/verify-sdk.py` (`contract_check_context`) attributes a refusal to the candidate on one failing candidate run and one passing run of the dispatch base. With a checker that failed about one run in ten, one run each cannot tell a bad candidate from a flaky checker.
- The command handed to the verifier in the "Required contract check (dispatch override)" receipt carries no `--base` for a stage that has a `reassessment` record, because `dispatch_base_tip_for_stage` in `scripts/spawn-verifier.sh` returns nothing for it. On a candidate the worker committed, `--verify-card` without `--base` diffs the tree against HEAD, finds no changed file, and checks only the named oracle's digest. The tick and the verifier were not checking the same thing.

The operator approved all three proposals at the weekly review on 1 December 2026: "Yes approve those and the policy ones".

## Objective

The gate gives the same verdict on the same tree on every run, whatever the size of the file; a refusal is repeated before it is recorded against a candidate; and the verifier's required-check command carries the stage's dispatch base wherever the tick has one.

Definitions this card fixes, so no seat has to infer them:

- **Early-exit reader.** A command in a pipeline that can stop reading before its writer has finished: `grep -q`, `grep -m`, `awk` with `exit`, `head`, `sed -n ...q`. Under `set -o pipefail` a pipeline whose early-exit reader leaves first can report the writer's SIGPIPE status (141) instead of the reader's.
- **Steady refusal.** The candidate tree's checker run is a `refusal` (`_checker_verdict` in `scripts/verify-sdk.py`) on each of three consecutive runs. The number is the constant `CONTRACT_REFUSAL_RUNS = 3`: the first run and two repeats.
- **Repeat.** After a first `refusal`, the candidate's checker is run again up to twice. A repeat that is a `pass` ends the repeating and the result is that run's pass, with one line in the receipt saying that earlier runs refused and a later one passed, so the receipt records the flake. A repeat that is a `fault` is a fault as before. The dispatch base tree is run once, and only after a steady refusal.
- **Carries the base.** The `- Command:` line of the receipt that `--contract-context` prints ends `--base <full dispatch_base_tip>` for every stage that records a `dispatch_base_tip`, a stage with a `reassessment` record included. For a reassessed stage the base is used to widen what the checker inspects and nothing else: no base-tree run, no status 65, a refusal halts as the documents say today.

## Inputs (read these in your own context)

- `scripts/check-contract-test-gate.sh` (`extract_block`, `card_path_from_marker`, `declared_digest`, `cmd_gate`)
- `scripts/verify-sdk.py` (`_checker_verdict`, `_base_tree_run`, `contract_check_context`, the `--contract-context` entry at the foot of the file)
- `scripts/spawn-verifier.sh` (`dispatch_base_tip_for_stage`, `render_prompt`, the `--base-tip` plumbing in `main`) and `scripts/spawn-verifier-panel.sh` (the `--base-tip` argument and the `verify-sdk.py --contract-context` call)
- `docs/tick-loop.md` (the paragraph beginning "A verifier spawn that stops at the required contract check") and `docs/dispatch-contract.md` ("The gate")
- `scripts/contract-gate-reliable-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/check-contract-test-gate.sh`: no early-exit reader remains whose writer is file content or a list of paths. This covers the three marker tests in `cmd_gate` (`$MARKER_NONE`, `$MARKER_BEGIN`, and the `reason=` test), `card_path_from_marker`, `declared_digest` where it is used, and the `printf ... | grep -qx` and `printf ... | awk ... exit` pipelines. Read each content into a variable first, or let the reader consume all its input; either is acceptable, and the verdicts, messages, exit statuses and `print` output do not change. Before editing, list every pipeline in the file that matches the definition above; the list goes in the envelope notes with what was done to each.
2. `scripts/verify-sdk.py`: `contract_check_context` repeats a refusal as defined (`CONTRACT_REFUSAL_RUNS = 3`), runs the base tree once after a steady refusal, and prints the repeat line when a later run passed. The `--contract-context` entry and its exit statuses are otherwise unchanged. The receipt and `Command:` line carry the base for a reassessed stage as defined; the way a reassessed stage's base reaches `contract_check_context` without enabling the classification is the worker's choice (for example one more optional argument), and the same argument is accepted by the panel's call.
3. `scripts/spawn-verifier.sh` and `scripts/spawn-verifier-panel.sh`: pass the base for a reassessed stage as in Deliverable 2, and keep every status rule as it is (65 only on a classified refusal, and never for a reassessed stage).
4. `docs/tick-loop.md`: the contract-check paragraph says that a refusal is repeated up to three runs in all before it is recorded, that a later pass is recorded in the receipt instead, and that a reassessed stage's command carries `--base` although it is not classified. `docs/dispatch-contract.md`: the sentence "Under the tick the command also carries `--base <dispatch_base_tip>`" no longer implies the base is withheld from a reassessed stage, and the gate section says the verdict does not depend on file size.
5. `scripts/contract-gate-reliable-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

## Constraints

The gate's verdicts, messages and exit statuses for every input it judged correctly before do not change; only the false ones go. No new dependency. The gate stays one bash script that a subscriber can vendor (`scripts/vendor-set.sh`). `build_variable_block` in `scripts/verify-sdk.py` (the SDK route, which has no stage state) is not changed. `scripts/tick.sh` is not changed: it already treats exit 65 plus the classifier's line as the refusal, and a refusal that has passed on a repeat reaches it as a pass. The existing smokes keep passing without edits. Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Paths in committed material are repo-relative, and no committed text describes where or how any credential is stored.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/contract-gate-reliable-contract-smoke.sh` and it exits 0. Baseline: red on 1 December 2026 at d1a8545, six of seven cases failing for the card's reason and one green holding what must not move. First failing lines: `none-marker-large-file: run 1 exited 1 for a regression smoke that carries its marker on line 2: contract-gate: scripts/fixture-regression-smoke.sh: no AUTOMETTA-CONTRACT-BEGIN marker found`, and likewise for `begin-marker-large-file` and `verify-card-with-base`; `refusals-keep-their-reasons` fails because a large smoke whose NONE marker lacks a reason is refused as "no marker" instead; `refusal-repeats` fails with `one flaky refusal exit: got [65], want [0]`; `base-tip-in-command` fails with `reassessed stage: the command carries no --base`. Green on the base: `small-files-hold`. The test asserts, in temporary repositories built around the real scripts: (none-marker-large-file) a megabyte regression smoke with its NONE marker on line 2 passes the gate five times in worktree mode and once in staged mode; (begin-marker-large-file) a megabyte named oracle with its block on lines 2 to 4 passes the same way; (verify-card-with-base) a committed candidate with both kinds of large file passes `--verify-card <card> --base <sha>` three times; (refusals-keep-their-reasons) a large unmarked smoke, a large NONE marker without a reason, a large file carrying both markers and a large oracle with a moved block are each refused with their own message; (small-files-hold) the same verdicts for small files; (refusal-repeats) with a stand-in checker that refuses the first one or two candidate runs the context builder returns 0, and with one that refuses all of them it returns 65 after exactly three candidate runs with the classifier's line in the receipt; (base-tip-in-command) the dry-run prompt of `scripts/spawn-verifier.sh` carries `--base <tip>` for a plain stage and for a reassessed one. The whole test is expected to take well under a minute.
2. Both seats run the regressions and each exits 0, each with `AUTOMETTA_HOME="$(mktemp -d)"`: `bash scripts/gate-consistency-smoke.sh`, `bash scripts/contract-optout-smoke.sh`, `bash scripts/vendor-staleness-smoke.sh`, `bash scripts/contract-check-fails-attempt-contract-smoke.sh`, `bash scripts/reassessment-smoke.sh`, `bash scripts/named-verifier-contract-smoke.sh`, `bash scripts/referee-contract-smoke.sh`. Baseline: all seven exit 0 on 1 December 2026 at d1a8545 (`gate-consistency-smoke.sh` 2 s, `contract-optout-smoke.sh` 2 s, `vendor-staleness-smoke.sh` 6 s, `contract-check-fails-attempt-contract-smoke.sh` 38 s, `reassessment-smoke.sh` 33 s, `named-verifier-contract-smoke.sh` 3 s, `referee-contract-smoke.sh` 70 s).
3. Independent verifier judgement. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) Sweep: over `scripts/check-contract-test-gate.sh` the verifier lists every pipeline with an early-exit reader (`grep -nE '\| *(grep -[A-Za-z]*[qm]|head|awk[^|]*exit|sed[^|]*q)'`) and finds none whose writer is file content or a list of paths; each remaining hit is a writer of one short literal and is named in the evidence. The worker's list in the envelope notes matches. (b) Classifier: reading the diff of `contract_check_context`, the base tree is run at most once, only after a steady refusal; a `fault` on any run is still a fault; a pass after a refusal returns that run's pass and says so in the receipt; and `contract-check-fails-attempt-contract-smoke.sh` still shows exit 65 only with the classifier's line. (c) Panel: `scripts/spawn-verifier-panel.sh` passes the reassessed stage's base to `--contract-context` as the single route does (read the diff; the verifier does not start a panel). (d) The two documents say what Deliverable 4 asks, the frozen test is byte-for-byte unchanged (`git diff` of it is empty and `check-contract-test-gate.sh print` gives the digest below), and the diff edits no file outside Deliverables 1 to 5, adds no em dash, banned word, absolute path or credential-location detail. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/contract-gate-reliable-contract-smoke.sh`
- **Assertions digest:** `sha256:2628916e52d605c6284ef9b06daaf3e5ac17ff724faae19c2c7508d8264262db`
- **Oracle proof:** Seven cases, each runnable alone with `bash scripts/contract-gate-reliable-contract-smoke.sh <case>`. Red on 1 December 2026 at d1a8545 for the card's reasons: the four gate cases fail because the marker tests read a megabyte file through `grep -q` and the writer dies of SIGPIPE every time (the file is far larger than any pipe buffer and its marker sits near the top, so the failure is deterministic and the test needs no load); `refusal-repeats` fails because one failing candidate run plus one passing base run is classed as a refusal; `base-tip-in-command` fails for the reassessed shape only (the plain shape is green on the base, which proves the fixture reaches the render). `small-files-hold` is green on the base and holds the verdicts that must not move. No reference implementation of the classifier or the plumbing was built. The one risk that only a reference could retire was that the gate fixtures might stay red after a correct fix because they trip another rule; a throwaway copy of the gate with the four pipelines rewritten to read the content into a variable passed the five gate cases, and was deleted.

## Out of scope

- The SDK route's context builder (`build_variable_block`), which has no stage state and so no base to pass. Recorded by the orchestrator as a possible follow-up if a verifier meets it.
- Copies of the gate in subscriber repositories: the operator pushes the fix out with `autometta refresh-all-repos` after this lands.
- Any other script with the same pattern. The worker lists any it sees in the envelope notes and does not edit it.
- A change to the freeze rules, the digest, the markers, `tick.sh`, or the hold, admission and recovery rules.

## Budget

- **Worker wall-clock:** 40 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 5M cache-inclusive tokens for one worker and verifier attempt: a mechanical sweep of one bash script, one Python function gaining a loop, a plumbing argument through two spawn scripts and two document paragraphs; the verifier runs a frozen test of under a minute, seven regressions and reads the diff.

## Dispatch envelope

Worker writes `state/envelopes/212-contract-gate-reliable.json`. Verifier writes `state/verifiers/212-contract-gate-reliable.json`. The worker cites the frozen test red before the change and green after it, each regression in criterion 2, and the list of Deliverable 1. The verifier cites the sweep of criterion 3 (a).

## Family-specific notes

The Codex worker needs no network and no GUI. The frozen test builds its repositories under a temporary directory with `GIT_CONFIG_GLOBAL` and `GIT_CONFIG_SYSTEM` pointed at `/dev/null`, so it runs the same in either seat. The Codex verifier runs under workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`); nothing here needs the network, and the test starts no `claude` or `codex` process.

## Amendment, 25 December 2026

Card 463 records the approval. The operator, 2026-12-25T01:34:58Z, in the carding chat: "yep go with the recomendatons theh lets call it a day". This answered a list that named this card as waiting, with a recommended yes.

In `scripts/contract-gate-reliable-contract-smoke.sh`, the `base-tip-in-command` case now reads the prompt with a here-string. When `grep -m1` exited at its first match, the pipe writer could die of SIGPIPE, so under `pipefail` the smoke missed a command line that was present. The case still proves that both the plain and reassessed prompts carry a command line with `--base <dispatch base tip>` and that a refusal of a reassessed stage never runs the base checker.

The digest changed from `sha256:f605c39d00387a15b168b7e31847e8b742c86beacce00cbab19d126404f547e1` to `sha256:2628916e52d605c6284ef9b06daaf3e5ac17ff724faae19c2c7508d8264262db`.
