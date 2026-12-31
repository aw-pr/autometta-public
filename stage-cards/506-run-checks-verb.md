# Stage card 506: A card's Checks have a runner in every checkout

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/506-run-checks-verb
- **Source:** P-20261231-a780, approved on 31 December 2026 under the operator's standing yes (P-20261229-6bf5). Operator, 31 December 2026, on the batch plan: "Yes to all please and take your recomednations".
- **Proposal:** P-20261231-a780
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** bin/autometta, MANUAL.md, skills/autometta-run-design/SKILL.md, skills/autometta-card-review/SKILL.md, scripts/run-checks-verb-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 at medium effort for one pass-through verb and two passages of guidance. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026, read-only at 1a8435e1, one blocker and one gap, both fixed

## Surfacing concern

Run design tells every card to have its Checks run with `scripts/run-checks.sh`. That file exists only in the Autometta checkout. The verifiers of emergence-lab 227 and 235 and cat-herdr 96 each reported it missing. Two found the canonical copy by its absolute path, and one ran the Checks by hand.

`autometta` is what a seat does have. The tick's launchd job puts Homebrew's directory on `PATH`, the spawn scripts start every role through `op-fetch`, and that keeps `PATH` and `HOME`. Probed on 31 December 2026 with the launchd `PATH`, through `op-fetch` and inside the Codex sandbox: `autometta --version` ran and named the configured root.

## Objective

`autometta run-checks --out FILE CARD` runs a card's Checks from any checkout, and the guidance names that command.

## Inputs (read these in your own context)

- `scripts/run-checks-verb-contract-smoke.sh` (frozen). Read it first.
- `bin/autometta`: `usage`, `run_script` and the `card-test` entry.
- `scripts/run-checks.sh`: only `main`, for its options and exits.
- `MANUAL.md`: the table row for `autometta card-test`.
- `skills/autometta-run-design/SKILL.md`: the paragraph that begins "In each card's `Dispatch envelope`".
- `skills/autometta-card-review/SKILL.md`: section 1, item 3.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `bin/autometta`: the verb `run-checks`, which runs `run-checks.sh` from the effective root like the other verbs, with every argument, the caller's directory and the exit status passed through. A usage line beginning `autometta run-checks --out FILE` that names CARD, and one line saying to repeat the call while it exits 3.
2. `MANUAL.md`: one row beside `card-test`, with what each exit means (0, 1, 2 and 3) and that CARD is the copy inside the tree under test, such as the run worktree.
3. `skills/autometta-run-design/SKILL.md`, that paragraph: name `autometta run-checks --out FILE CARD` first, and say that CARD is the card's copy inside the run worktree. Then one sentence keeps `scripts/run-checks.sh --out FILE CARD` as the fallback: use it only in a checkout that holds the script, such as this repo, or where the installed launcher does not have the verb yet. The rest of the paragraph stays, in one paragraph, because card 424's frozen `case_skill` (Check 2) reads it there.
4. `skills/autometta-card-review/SKILL.md`, section 1, item 3: one or two sentences. When a card names the verb, confirm before queueing that `autometta run-checks --help` exits 0, because an installed launcher older than the verb refuses it until the package is reinstalled.
5. `scripts/run-checks-verb-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- `scripts/run-checks.sh` does not change, and a direct call to it still works. Cards already written name it.
- Leave `templates/worker-prompt.md` and `templates/verifier-prompt.md` alone. Card 511 carries their wording.
- In both skills the verb comes first. `scripts/run-checks.sh` appears only as the fallback in deliverable 3, and card-review need not name it.
- Do not change `scripts/run-checks-contract-smoke.sh` or card 424.
- Use plain `rm` with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/run-checks-verb-contract-smoke.sh
- green: bash scripts/run-checks-contract-smoke.sh
- green: bash scripts/checks-name-their-checkout-contract-smoke.sh
- green: bash scripts/schedule-a-start-contract-smoke.sh
- green: bash scripts/cap-and-hold-verbs-contract-smoke.sh
- green: bash scripts/run-design-batch-preparation-contract-smoke.sh
- green: bash scripts/strong-seating-contract-smoke.sh
- green: bash scripts/guidance-where-the-reader-meets-it-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **It works from a subscriber's run worktree.** `from_a_subscriber`: a checkout with no `scripts/`, an installed launcher on `PATH` and no `AUTOMETTA_*` name in the environment.
2. **It works from an installed package alone.** `own_tree`: no configured root.
3. **Every exit comes through.** `every_exit`: 0, 1, 2 and 3, a second call that carries on, and the refusal of the base's copy of the card.
4. **It can be found.** `discoverable`, and the verifier reads the usage lines and the `MANUAL.md` row against `main` in `scripts/run-checks.sh`.
5. **The guidance names it.** `guidance`, and the verifier reads both passages against deliverables 3 and 4.
6. **Nothing else moves.** Checks 2 to 9.
7. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/run-checks-verb-contract-smoke.sh`
- **Assertions digest:** `sha256:7d1ae94566635735db9aa1a77dc94154e9cd5dac5092b6c22c8153efd591fe1f`
- **Oracle proof:** At `a0b780d3` Check 1 exits 1 with all five cases red. First failure, `from_a_subscriber: a green card in the run worktree: exit 1, expected 0`, where the launcher prints its usage because it has no such verb. All five pass on a disposable stand-in, and Checks 1 to 9 each exit 0 there, run one at a time. The configured root and the installed package have runners that write down which one ran. Altered stand-ins of this version of the test: pending, recorded by the parent. Author scratch, not committed.
- **Residual risk:** The launcher on `PATH` is the Homebrew package, so subscribers have the verb only after `scripts/install-homebrew-local.sh` has run on a checkout that holds this card. Until then a card for a subscriber keeps naming the script.
- **Preparation receipt:** Harness card. Base red and stand-in recorded, altered stand-ins pending. Regression rehearsal beyond the Checks: the parent runs it on the merged result. card-test: run by the parent on the admission commit.

## Out of scope

The prompt templates. Cards already written. An exported root variable for dispatched seats. Any change to what the runner does.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker/verifier pair. 495-review-standing-yes, which also paired a small script change with guidance, took 1.4M. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, jq, yq and Python 3. Every checkout, package and home in the test is disposable. No network or live credentials.

## Recovery log

- Fixer round 1, dispatched 2026-12-31T17:29:17Z on base 17f2c94f25f6daada3e651f064350167995ce5e3. Fixed from 60054b1385a22dce22edceecacecb0f20eefb087 (wip/506-run-checks-verb-attempt-1) in 5f685ffddae2890e9b917bd229320adc3cf5aef1. Guidance makes separate permitted fallback conditions cumulative.. Evidence in state/uat/506-run-checks-verb/fix/1/evidence.md.
