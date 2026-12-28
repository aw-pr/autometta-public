# Stage card 474: Every smoke that is red on the base is repaired or has an owner

## Metadata

- **Authored:** 2026-12-27
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/474-red-smokes-have-an-owner
- **Source:** Weekly review, 27 December 2026.
- **Approval:** the operator, 27 December 2026, asked which weekly-review decisions they approve: "All as recommended (Recommended)". The scope recorded for this proposal: "give every red smoke an owner or recorded reason". For the two amendments, the operator the same day: "yes you can change any frozen tests as you see fir in this run."
- **Proposal:** P-20261225-f61b
- **Also closes:** P-20261222-98b9
- **Capabilities:** testing
- **Dispatch:** serial
- **Depends on:** 469-slow-usage-read-retries-soon
- **Scope:** scripts/batch-baseline.sh, scripts/known-red-smokes.tsv, scripts/run-totals-smoke.sh, scripts/dependency-graph-smoke.sh, stage-cards/142-dependency-readiness-has-evidence.md, stage-cards/143-stage-cards-declare-all-their-prerequisites.md, stage-cards/144-the-operator-can-inspect-the-dependency-graph.md, stage-cards/151-the-run-totals-tick-above-the-table.md, scripts/red-smokes-have-an-owner-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Astra 6.3 at medium effort for an addition to one script, a five-row list and three amended lines. The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8). Opus 5.6 checks from the other family that no real fault is excused. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 27 December 2026, at 927f8023; findings folded in

## Surfacing concern

Later cards leave a smoke out of their Checks because it is "already red", and nobody owns the red. Card after card did this for five smokes before batch 447 repaired or retired them, and seven more are red now. Each was diagnosed on `8aa16f45`:

| Smoke | Why it is red | What happens |
| --- | --- | --- |
| `run-totals` | Overtaken. It looks for the literal `<h2>Per stage</h2>`, and commit `158d2af0` gave that heading a title. | Repaired here |
| `dependency-graph` | Two causes. Overtaken: card 236 (`b3aa7424`) made the tick check each role's route before it starts a worker, and the fixture's "Fixture worker" has none. Host gap: one case imports `jsonschema`, which the `python3` on `PATH` lacks. | First cause repaired here, second listed |
| `claude-usage-segments` | A real fault: commit `68aa76cc` made the reader accept a `/usage` reply whose session line cannot be read. | Repaired by card 469, which lands first |
| `superseded-status` | It allows no script but `scripts/alert-statuses.sh` to name the failed statuses together, and 15 later files do, as state logic and not as display. It also imports `jsonschema`. | Listed, owner the operator: narrowing the check is a decision |
| `sdk-pin` | Host gap: that `python3` has no `claude-agent-sdk`. | Listed, owner the operator |
| `sdk-cache` | It makes two paid API calls and needs a key. | Listed, owner the operator |
| `cwd-independence` | It reads `state/state.yaml`, which a clean clone does not have. | Listed, owner card 122 |

## Objective

`scripts/batch-baseline.sh` says of every red smoke whether somebody owns it, from one short committed list.

## Inputs (read these in your own context)

- `scripts/red-smokes-have-an-owner-contract-smoke.sh` (frozen). Read it first.
- `scripts/batch-baseline.sh`
- `scripts/run-totals-smoke.sh` and `scripts/dependency-graph-smoke.sh`
- `scripts/tick.sh`: `worker_admission_routes_ok`, read only.
- `stage-cards/465-budget-smoke-names-its-seats.md`: how an earlier card recorded an amendment of this kind.

## Deliverables

1. `scripts/known-red-smokes.tsv` (new): a comment that says what reads it and what the columns are, then these five rows, in this order. Fields are separated by one tab. A blank line and a line that begins with `#` are skipped.

   | Smoke | Need | Owner | Reason |
   | --- | --- | --- | --- |
   | `scripts/cwd-independence-smoke.sh` | `ledger` | `card 122` | Its dry run reads state/state.yaml, which is never committed. It passes in a subscriber checkout and in a run worktree. |
   | `scripts/dependency-graph-smoke.sh` | `python:jsonschema` | `operator` | One schema case imports jsonschema. Install scripts/requirements-core.txt for the python3 on PATH. |
   | `scripts/sdk-cache-smoke.sh` | `env:ANTHROPIC_API_KEY` | `operator` | It makes two paid API calls, so it runs only by hand with a key. |
   | `scripts/sdk-pin-smoke.sh` | `python:claude_agent_sdk` | `operator` | It checks that this host has the pinned SDK. Install scripts/requirements-sdk.txt for the python3 on PATH. |
   | `scripts/superseded-status-smoke.sh` | `none` | `operator` | It allows no script but alert-statuses.sh to name the failed statuses, and later state logic does. Whether to narrow that check is undecided. It also imports jsonschema. |

2. `scripts/batch-baseline.sh`: read that list from the base commit of REPO, never from the working copy, and after the table print one line that begins with `- ` and the smoke's path in backticks for each of these:

   | Smoke | The line says |
   | --- | --- |
   | Red, not listed | `NOT RECORDED` |
   | Red, listed, and its need is met on this host | `NOT RECORDED`, and names the need: the recorded reason does not explain this red |
   | Red, listed, and its need is not met | `recorded`, the owner and the reason |
   | Green, listed | `ready to remove` from the list |
   | Listed, not selected by this baseline | `not run` and the owner |

   | Need | Met when |
   | --- | --- |
   | `none` | Never: a repair is owed on every host |
   | `ledger` | Never: a throwaway clone holds no `state/state.yaml` |
   | `python:MODULE` | `python3` on `PATH`, in isolated mode, finds the module |
   | `env:NAME` | The variable is set and not empty |

   A list with a bad line is refused before any smoke runs: exit 2, nothing on standard output, and the list's path, the line number and the fault on standard error. A line is bad when it does not have exactly four fields, none empty, names a smoke the base does not have or one already listed, has a need outside the table (MODULE and NAME are each one plain identifier: letters, digits and underscores, not beginning with a digit), or an owner other than `operator` or `card N`.
3. Two amendments to frozen blocks. The digests are exact, so copy the text exactly.

   - `scripts/run-totals-smoke.sh`: `page.find("<h2>Per stage</h2>")` becomes `page.find(">Per stage</h2>")`.
   - `scripts/dependency-graph-smoke.sh`: the line `worker_admission_routes_ok() { return 0; }` is added twice, each time directly after the line that defines `network_preflight_ok`.

   | Owning cards | Smoke | Digest before | Digest after |
   | --- | --- | --- | --- |
   | 151 | `scripts/run-totals-smoke.sh` | `sha256:3813413029943ee682629e2ce52716b253a73c701c987469562f2014246aa203` | `sha256:5f0db75b47b729298072c119f259231d5060bb1b5b6a155e9586b7bbee8dbd11` |
   | 142, 143 and 144 | `scripts/dependency-graph-smoke.sh` | `sha256:f540c3557c277689089b7ee01e2baada0731df83fe88fb906b241a4588209098` | `sha256:5d9494165a26ef4948d7279a9202fb7fb34e2fb505ab472e48e8da901027d14b` |

   `run-totals`, old expectation: an `h2` with no attributes reading "Per stage", then the strip, then the table. New: a heading that ends the same way, with or without attributes, in the same order. It still proves that the strip stands between that heading and the table.

   `dependency-graph`: no assertion moves. The fixture already answers for the budget, quota and network gates, and now answers for the route gate card 236 added beside them. The four affected tests still prove that a graph member never enters a pipeline pair, that a join waits for both parents, that a restart does not dispatch twice and that a refused gate dispatches nothing. Card 236's own test covers the route gate.
4. The four owning cards named in Scope: the `Assertions digest` line takes the digest after. At the end of each add a blank line, `## Amendment, <day> <month> <year>` with the date of the change, a blank line and a note that ends the card. The note names card 474, the commit that overtook the smoke (`158d2af0` for card 151, `b3aa7424` of card 236 for the other three), both digests, the operator's words on the two amendments from the Approval line, exactly as they stand there, what changed and what the smoke still proves.

## Constraints

- The baseline is a report. A red, recorded or not, does not change its exit status.
- The table of exits stays as it is, listed smokes included. A repository without the list gets exactly today's report.
- Which smokes the baseline selects does not change.
- No product file changes, `dashboard/`, `scripts/tick.sh` and `scripts/quota-window.py` included. No package is installed.
- Card 206 records the old `dependency-graph` digest as dated evidence. It stays as it is.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/red-smokes-have-an-owner-contract-smoke.sh
- red: bash scripts/run-totals-smoke.sh
- red: bash scripts/dependency-graph-smoke.sh lifecycle
- green: bash scripts/red-smokes-have-an-owner-contract-smoke.sh table_stays
- green: bash scripts/batch-preparation-scripts-contract-smoke.sh
- green: bash scripts/dashboard-empty-run-and-order-help-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the root of the run worktree, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **A red smoke has an owner or is called out (P-20261225-f61b).** `accounts_for_reds`: one smoke for each row of the two tables in Deliverable 2.
2. **The seven known reds are settled (P-20261222-98b9).** Checks 2 and 3 for the repairs, and `real_list` for the exact five rows. `claude-usage-segments` is card 469's, and no Check here needs it. The verifier also runs `bash scripts/dependency-graph-smoke.sh dispatch`: on a host without `jsonschema` the only test that does not pass is `test_queue_parsing_and_schema`, with `ModuleNotFoundError`; on a host with it, all pass.
3. **A bad list is refused.** `refuses_a_bad_list`, twelve kinds, and `committed_list`.
4. **The report is otherwise as it was.** `table_stays` and Check 5.
5. **Only the named lines moved, and that is recorded.** `owners`. `owners` does not judge what a note says the smoke still proves: that is the verifier's reading duty. The verifier reads the diff of both smokes and the four notes against Deliverables 3 and 4, and runs `bash scripts/check-contract-test-gate.sh --verify-card CARD` for cards 142 and 151, which exits 0. The gate refuses cards 143 and 144 by design, since the block names card 142; `owners` covers their digests.
6. **Scope.** A scope criterion measures the working tree against the run worktree's `HEAD`, new files included: `git diff --name-only HEAD` with `git status --short --untracked-files=all`. Only files under Scope changed, leaving out the harness's own `state` link and records. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/red-smokes-have-an-owner-contract-smoke.sh`
- **Assertions digest:** `sha256:9ea6ffa18bf7f07b85aa6d5c1098ba795aa4e276ca6e99686c042f342190a8b3`
- **Oracle proof:** red on `8aa16f45`, exit 1, first `FAIL: 474-red-smokes-have-an-owner: accounts_for_reds: unlisted: [], expected one line with ('NOT RECORDED',)`; `table_stays` alone is green there, as Check 4 expects. `run-totals` and `dependency-graph lifecycle` are red there too. A minimal stand-in (author scratch, not committed) passes all six cases, on the host and in the Codex `workspace` sandbox, and both amended smokes. All 31 single-rule mutants are red, two of them faults put into the dashboard page, which the amended `run-totals` still catches.
- **Residual risk:** the list records why a smoke is red, not that it is red for that reason: a second fault behind `none` or `ledger` would go unseen. `sdk-cache` has no frozen block, so this baseline never runs it and its row only says who owns it.
- **Preparation receipt:** 27 and 28 December 2026. Every red in the first table was seen again alone at a load below 10. With a `python3` that has `jsonschema` and `claude-agent-sdk`, `sdk-pin` passes, `superseded-status` stays red, the amended `dependency-graph` passes all 15 tests and the old one still fails four. On the stand-in, ten more smokes that read the baseline, the amended smokes or every smoke pass.

## Out of scope

- Repairing `scripts/quota-window.py`, and `claude-usage-segments` with it: card 469. That smoke has no frozen block, so this baseline does not run it.
- Narrowing the check in `superseded-status`, and giving `cwd-independence` a ledger of its own, which would amend card 122's frozen test.
- Installing the missing packages on the host, which is the operator's.
- `skills/autometta-run-design/SKILL.md`. Its step already tells the parent to run this baseline, and the new lines appear in that report.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair. Comparable: 466-cost-smoke-switches-sharing-off, an amended smoke with a note on the owning card, measured 2.6M; this adds a small change to one script. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

The worker and the verifier each run the Checks with `scripts/run-checks.sh --out FILE stage-cards/474-red-smokes-have-an-owner.md` from the root of the run worktree, so that the card is the copy in the tree under test, and repeat the same call while it exits 3. FILE stays outside the deliverables: the worker's in its temporary directory, the verifier's in its evidence directory.

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, a frozen block changed beyond Deliverable 3 or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, Node, yq and Python 3. Everything runs offline in temporary repositories, and no Check needs the process table, the network or a browser. A Codex role's directory for FILE is `$TMPDIR`. Do not run the full baseline: it takes the host for a long time and no criterion asks for it.
