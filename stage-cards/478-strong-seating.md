# Stage card 478: One host setting lets frontier workers and xhigh effort through strict lint

## Metadata

- **Authored:** 2026-12-27
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/478-strong-seating
- **Source:** Weekly review, 27 December 2026. The operator approved the proposal that day: "All as recommended (Recommended)", with the scope "policy yes: a reversible host setting for stronger models and effort by default".
- **Proposal:** P-20261222-7aa8
- **Capabilities:** orchestration, card-authoring
- **Dispatch:** serial
- **Depends on:** 470-worker-commit-and-state-link, 471-server-start-and-remotes
- **Scope:** scripts/card-lint.sh, scripts/card-test.sh, scripts/card-lint-smoke.sh, scripts/tier-checks-contract-smoke.sh, docs/dispatch-contract.md, skills/autometta-run-design/SKILL.md, skills/autometta-card-review/SKILL.md, scripts/strong-seating-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Astra 6.3 at high effort, because the setting must loosen two rules and nothing beside them. The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), which answers the frontier-tier note. Opus 5.6 checks from the other family.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 27 December 2026, at 28330b8b; findings folded in

## Surfacing concern

On 22 December 2026 the operator said: "be more generous on seats and carding, I have a lot of tokens now so we want to seat the best models and thinking". Strict lint still refuses `xhigh` effort without a quoted approval on each card, and prints a `frontier-tier` note for each Fable or Astra worker, verifier or fixer. Every card in a batch then repeats the same answer. The operator wants one switch, and wants to be able to turn it off when the plan gets smaller.

## Objective

While the controller home's `config.yaml` says `seating: strong`, strict lint accepts `xhigh` effort without an approval line and prints no `frontier-tier` note. Without it, lint behaves as it does today.

## Inputs (read these in your own context)

- `scripts/strong-seating-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-lint.sh`: the effort finding and the `frontier-tier` note in `lint_card`.
- `scripts/resolve-root.sh`: `autometta_controller_home`.
- `scripts/card-test.sh`: `checkout` and `tool_result`. The replay gives lint an empty controller home.
- `docs/dispatch-contract.md`: the metadata table and the paragraphs after it.
- `skills/autometta-run-design/SKILL.md` section 2, and `skills/autometta-card-review/SKILL.md`, "Preparation must earn its cost" and section 4.

## Deliverables

1. `scripts/card-lint.sh`: read the setting and apply it, by the tables under Constraints.
2. `scripts/card-test.sh`: its lint step uses the host's own setting. Copy only that line into the disposable controller home of the lint step.
3. `docs/dispatch-contract.md`: a `### Strong seating` section after the metadata table that defines the setting, how to turn it on and off, what it changes and what it does not. The `Effort approved` row links to it.
4. `skills/autometta-run-design/SKILL.md`: a paragraph in section 2 that starts `**Strong seating.**`. While the setting is on, an author may choose frontier workers and `xhigh` effort without an approval line, and may use the stronger tier for card authoring and cold reads. It keeps what does not change, and the rule that a frontier verifier needs a reason. It links to deliverable 3. The two rules in that section that strong seating relaxes, on effort above `high` and on the `frontier-tier` note, each say that they are the rule under standard seating, the default.
5. `skills/autometta-card-review/SKILL.md`: the bullet on the model for readiness work and the lint paragraph in section 4 each say what changes under strong seating. The bullet links to deliverable 3.
6. `scripts/card-lint-smoke.sh` and `scripts/tier-checks-contract-smoke.sh`: point `AUTOMETTA_HOME` and `PHAT_CONTROLLER_HOME` at the smoke's own temporary directory, before the frozen block. Both assert the default, so on a host with strong seating they would fail. Their frozen blocks do not change.

## Constraints

**The value.** The first line of `config.yaml` that starts with `seating:` in the first column. Quotes and a trailing comment after white space are allowed.

| Line | Lint uses |
| --- | --- |
| `seating: strong` | strong |
| `seating: standard`, no such line, no file or a file that cannot be read | the default |
| Anything else, a blank value and `Strong` included | the default, with a `seating` finding that names both values |

There is no environment variable and no per-repo or per-card form. The controller home is the one that `autometta_controller_home` finds.

**What it changes.**

| Rule | Default | Strong |
| --- | --- | --- |
| `effort` finding, `xhigh` for the worker, verifier, fixer or referee | needs `Effort approved` | passes |
| `effort` finding, `max` for any of them | needs `Effort approved` | needs `Effort approved` |
| `frontier-tier` note | printed | not printed |
| Every other finding and note: pairing, the Sol 6.1 verifier pin, `astra-version`, `fable-version`, `worker-tier` and the rest | as now | as now |

Also:

- Only lint reads the setting. The tick, the budget, the quota gates and the spawn scripts do not. No cap, reserve or allowance changes.
- An agent never turns the setting on or off. The docs say that the operator does.
- The Checks and the frozen test that card-test replays still see an empty controller home.
- Nobody edits a frozen block. No existing advice is removed from either skill. The two qualified rules keep their full text.

## Checks

- red: bash scripts/strong-seating-contract-smoke.sh
- green: bash scripts/strong-seating-contract-smoke.sh off isolated
- red/green after 470-worker-commit-and-state-link: bash scripts/worker-commit-and-state-link-contract-smoke.sh
- red/green after 471-server-start-and-remotes: bash scripts/server-start-and-remotes-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/tier-checks-contract-smoke.sh
- green: bash scripts/fable-default-contract-smoke.sh
- green: bash scripts/card-lint-checks-contract-smoke.sh
- green: bash scripts/card-lint-gaps-contract-smoke.sh
- green: bash scripts/neighbour-checks-contract-smoke.sh
- green: bash scripts/measured-basis-contract-smoke.sh
- green: bash scripts/digest-pins-contract-smoke.sh
- green: bash scripts/owner-digest-preflight-contract-smoke.sh
- green: bash scripts/run-checks-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-test-replay-contract-smoke.sh
- green: bash scripts/card-test-replay-and-codex-rules-contract-smoke.sh
- green: bash scripts/card-time-check-updates-contract-smoke.sh
- green: bash scripts/run-design-modes-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/preparation-tiers-contract-smoke.sh

## Acceptance criteria

The worker and the verifier each run every Check from the checkout root. Each exits 0 after the change. Named cases belong to Check 1.

1. **On, the two rules give way.** `strong`, `values` and `homes`.
2. **Off, nothing changed.** `off` and `values`. A wrong value is reported and does not loosen anything: `wrong_value`.
3. **Nothing else gives way.** `kept`, and every Check after the second exits 0. The verifier confirms from the diff that nothing but `scripts/card-lint.sh` and the lint step of `scripts/card-test.sh` reads the setting.
4. **Card-test agrees with lint.** `card_test`. Its Checks on both seats and the frozen test still see an empty controller home.
5. **The suite does not depend on the host's setting.** `isolated`.
6. **An author finds the setting where it matters.** `guidance`. The verifier reads the new passages, and confirms that they agree with the tables above and with the text around them.
7. **Scope.** The verifier runs `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'` in the run worktree, new files included. Only the files under Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/strong-seating-contract-smoke.sh`
- **Assertions digest:** `sha256:7a001fc65c13880a6d3d9980e27fdfffec2e0b2dceeab7c8c4c02599b700537e`
- **Oracle proof:** Red was proved at `8aa16f45`, without the prerequisite cards 470 and 471: Check 1 exits 1. First failure, `strong: Worker effort: expected a silent pass, got ['effort'] and []`. `values`, `wrong_value`, `homes`, `kept`, `card_test` and `guidance` are red too, `kept` because the base prints the note beside the findings that must stay. `off` and `isolated` are controls and pass (Check 2). All nine pass on a disposable stand-in that also has the changes of 470 and 471. Thirty altered stand-ins, each breaking one rule, each turned the case that covers the rule red (`mut478.log`). The logs and the stand-in are author scratch, not committed.
- **Regression list:** Every other Check exits 0 on the stand-in, and so do 26 more smokes that read the changed files (`reg478.tsv`, author scratch). Card-test skips Checks 3 and 4 with a WARN until both prerequisites have a queue state.
- **Residual risk:** A card written under strong seating fails strict lint on a host without it, and after the operator turns it off. The tick does not lint, so a queued card still runs. An `xhigh` run costs more tokens per turn. The caps, the reserve and the weekly pace still bind.
- **Preparation receipt:** Harness card. Seat check: no Check needs the process table, the network or a browser. This card amends no frozen test. Usage and the cold read are recorded by the parent.

## Out of scope

- Turning the setting on. The operator does that after landing.
- Default efforts and models for a card that names none, and the referee and fixer defaults.
- The `cost_tolerance` setting, the budget and the quota gates.
- The effort wording in `templates/stage-card.md`, which gives the default rule.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 5M cache-inclusive tokens per worker/verifier pair, from 4,445,068 tokens measured for the worker and verifier of card 462, one reader in the same script, with three prose files more here. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

The worker and the verifier each run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is `stage-cards/478-strong-seating.md` inside the tree under test (the run worktree) and FILE is outside the deliverables, and repeat the same call while it exits 3. Record the revision and, for each Check, the command, exit and result line. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen block or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git and Python 3. Everything runs offline in temporary repositories and controller homes. Do not write to the operator's own controller home.

## Amendment, 31 December 2026

The operator's tuning change of 31 December 2026, made in chat, has card-test run a Check once where one run settles it. A green Check with no declared seat gap that passes in the Codex sandbox is no longer run on the host, so it has a `sandbox-check-N` row and no `check-N` row. A green that does not pass there runs in the sandbox, on the host and in the sandbox again. In `scripts/strong-seating-contract-smoke.sh` these expectations move:

- `card_test`: `check-1`, `sandbox-check-1` and `frozen-test` PASS; now `sandbox-check-1` and `frozen-test` PASS and no `check-1` row.

The assertions digest moves from `sha256:e6450bb6595f1a2ccbdb60a175368431fb2a4714c5052cf70ec01dfdb5c9646e` to `sha256:7a001fc65c13880a6d3d9980e27fdfffec2e0b2dceeab7c8c4c02599b700537e`.
