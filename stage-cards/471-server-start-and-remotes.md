# Stage card 471: Card-test reports a server that never started as a seat gap, and its replay copy knows the remotes

## Metadata

- **Authored:** 2026-12-27
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/471-server-start-and-remotes
- **Source:** Weekly review, 27 December 2026. The operator approved both proposals that day: "All as recommended (Recommended)".
- **Proposal:** P-20261226-f4c9
- **Also closes:** P-20261225-19c9
- **Capabilities:** orchestration, browser-evidence
- **Dispatch:** serial
- **Path claims:** scripts/card-test.sh, docs/dispatch-contract.md, scripts/server-start-and-remotes-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Astra 6.3 at medium effort for two narrow changes in one script. The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), which answers the frontier-tier note. Opus 5.6 checks from the other family.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 27 December 2026, at 28330b8b; findings folded in

## Surfacing concern

- In promo-flow card 130 the sandbox replay waited 300 seconds for a Next server and then recorded `PASS expected red, exit 1`. No test had run. The host had reached the real assertion. The receipts of emergence-lab cards 224, 225 and 226 hold the same false PASS, there because the sandbox refused the port.
- The replay copy has no remotes. A test in research-sweeper that reads the URL of `origin` passed in the checkout and failed in the replay on both seats. The author had to leave it out of the card's Checks.

## Objective

An expected red whose test server never started is reported as a seat gap or a warning, never as PASS. The replay copy has the name and URLs of each of the checkout's remotes, and contacts none of them.

## Inputs (read these in your own context)

- `scripts/server-start-and-remotes-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-test.sh`: `checkout`, `replay` and `run_checks`.
- `docs/dispatch-contract.md`: the passage from "Commit the card and test on the intended dispatch base" to "Read the results in order".

## Deliverables

1. `scripts/card-test.sh`: the status table and the remotes rules under Constraints.
2. `docs/dispatch-contract.md`: in the passage named under Inputs, say what becomes of a red whose `config.webServer` did not start. Say also that the clone carries the remotes' names and URLs, that card-test never fetches from them, and that the clone refuses a push. Two short additions.

## Constraints

**What counts as a server that never started.** A line of the kept output that, without its colour codes, is one of Playwright's four messages and nothing else. Playwright prints them before any test of that run. One such line is enough, whatever else the output holds, so a command that runs Playwright twice and starts only one of the two servers is not PASS.

- `Error: Timed out waiting <N>ms from config.webServer.`
- `Error: Process from config.webServer was not able to start. Exit code: <N>`
- `Error: Process from config.webServer exited early.`
- `Error: <URL> is already used, make sure that nothing is running on the port/url or set reuseExistingServer:true in config.webServer.`

**What the row says.** This applies only to a row that is red as expected.

| Row | Status |
| --- | --- |
| Sandbox Check, and the host row of the same Check is PASS | GAP |
| Sandbox Check, and the host row is anything else | WARN |
| Host Check or the frozen test | WARN |

The reason says that this is a server start-up failure, not the expected red, and quotes the message. No `Seat gap` line is needed. A row for a green Check, a criterion command or any other output keeps the status and the reason it has now. The receipt keeps both outputs, as it does now.

**Remotes.**

- Each remote in the checkout's own Git config gets the same name and the same `url` values in the clone, as they are written there. A checkout with no remote gives a clone with none.
- Card-test fetches nothing and creates no remote-tracking ref.
- A replayed command can run on the host, so a push to any of these remotes from the clone must fail without contacting any of its addresses, however many `url` and `pushurl` values the checkout has.
- The checkout's config does not change.

Nobody edits the frozen test.

## Checks

- red: bash scripts/server-start-and-remotes-contract-smoke.sh
- green: bash scripts/server-start-and-remotes-contract-smoke.sh other_reds no_remotes
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-test-dependency-baselines-contract-smoke.sh
- green: bash scripts/card-test-gap-proof-contract-smoke.sh
- green: bash scripts/card-test-group-teardown-contract-smoke.sh
- green: bash scripts/card-test-phase-and-tmux-gap-contract-smoke.sh
- green: bash scripts/card-test-replay-contract-smoke.sh
- green: bash scripts/card-test-replay-and-codex-rules-contract-smoke.sh
- green: bash scripts/card-test-replays-criterion-commands-contract-smoke.sh
- green: bash scripts/card-test-unavailable-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/claimed-optout-conflict-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/owed-prose-truth-ups-contract-smoke.sh

## Acceptance criteria

The worker and the verifier each run every Check from the checkout root. Each exits 0 after the change. Named cases belong to Check 1.

1. **A server that never started is not an expected red (P-20261226-f4c9).** `seat_gap` and `host`.
2. **Every other row stays as it was.** `other_reds`, and every Check after the second exits 0.
3. **The replay copy knows the remotes (P-20261225-19c9).** `remotes` and `no_remotes`.
4. **It contacts none of them.** `nothing_leaves`, where a stand-in `ssh` records each contact. Two remotes, one with two push URLs.
5. **The reference says both.** `docs`. The verifier reads the two additions against the script.
6. **Scope.** The verifier runs `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'` in the run worktree, new files included. Only the files under Path claims changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/server-start-and-remotes-contract-smoke.sh`
- **Assertions digest:** `sha256:85d318a70b31bc73bf5ab571cec6f04ca74ed8c85d872b0edd68fdc342e019d2`
- **Oracle proof:** Red was proved at `8aa16f45`: Check 1 exits 1. First failure, `seat_gap: sandbox-check-1: expected GAP, got {'check': 'sandbox-check-1', 'status': 'PASS', 'reason': 'expected red, exit 1'}`. `host`, `remotes`, `nothing_leaves` and `docs` are red too. `other_reds` and `no_remotes` are controls and pass (Check 2). All seven pass on a disposable stand-in. Twenty-four altered stand-ins, each breaking one rule, each turned the case that covers the rule red (`mut471.log`, `mut471b.log`). The `reported` fixture is the end of emergence-lab card 226's receipt, and the timeout is promo-flow card 130's. The logs and the stand-in are author scratch, not committed.
- **Regression list:** Every other Check exits 0 on the stand-in (`reg471.tsv`, author scratch).
- **Residual risk:** Only Playwright's own messages are read, and only in the last 1,000 bytes that card-test keeps. A message that later output pushes out of those bytes is not seen, and the row is then judged by its exit code. So is a test that starts a server by other means. A test that reads a push URL sees the refusing one. A remote URL that holds a password reaches the disposable clone, as it does a run worktree.
- **Preparation receipt:** Harness card. Seat check: no Check needs the process table, the network or a browser. This card amends no frozen test. Usage and the cold read are recorded by the parent.

## Out of scope

- Retrying a server, or giving the sandbox a port.
- What queue insertion does with a GAP or a WARN.
- Remote-tracking refs, and a test that needs to reach a remote.
- `skills/autometta-card-review/SKILL.md`, whose GAP paragraph covers the declared gaps only.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3.5M cache-inclusive tokens per worker/verifier pair, from 3,479,767 tokens measured for the worker and verifier of card 376, three changes to the same script and its neighbours. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

The worker and the verifier each run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is `stage-cards/471-server-start-and-remotes.md` inside the tree under test (the run worktree) and FILE is outside the deliverables, and repeat the same call while it exits 3. Record the revision and, for each Check, the command, exit and result line. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash, Git and Python 3. Everything runs offline. The smoke stands in for the sandbox launcher and for Playwright's output.

## Amendment, 31 December 2026

The operator's tuning change of 31 December 2026, made in chat, has card-test run a Check once where one run settles it. A green Check with no declared seat gap that passes in the Codex sandbox is no longer run on the host, so it has a `sandbox-check-N` row and no `check-N` row. A green that does not pass there runs in the sandbox, on the host and in the sandbox again. In `scripts/server-start-and-remotes-contract-smoke.sh` these expectations move:

- `remotes` and `nothing_leaves`: the `check-N` row PASS; now the `sandbox-check-N` row PASS and no `check-N` row.
- `no_remotes`: `check-1` PASS; now `sandbox-check-1` PASS and no `check-1` row.

The assertions digest moves from `sha256:5da1ef7db7753974e5f323dc125893ce3c7add08e24f4068be2cdd3ede251369` to `sha256:85d318a70b31bc73bf5ab571cec6f04ca74ed8c85d872b0edd68fdc342e019d2`.
