# Stage card 503: Card-test gives a Codex verifier's replay the GUI access dispatch gives

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/503-card-test-gui-verifier-access
- **Source:** Harness review, 29 December 2026, P-20261229-9972: "Let the verifier profile follow the GUI grant too, with a case for each pairing"
- **Approval:** the operator, 29 December 2026, approving P-20261229-9972 as recommended: "yes to all as recommended, card the trigger and standing yes". That proposal names the behaviour, a Claude worker's Checks replayed with the GUI access of the Codex verifier, and so covers the amendment of card 484. The batch was approved on 31 December 2026: "Yes to all please and take your recomednations"
- **Proposal:** P-20261229-9972
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** scripts/card-test.sh, scripts/spawn-verifier.sh, docs/dispatch-contract.md, scripts/gui-worker-replay-access-contract-smoke.sh, stage-cards/484-gui-worker-replay-access.md, scripts/gui-verifier-replay-access-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 at medium effort for one read option and one lookup, in the shape card 484 set. Opus 5.6 judges from the other family that no other card gains access.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026; findings folded in

## Surfacing concern

Dispatch runs a Codex verifier without a sandbox when its card declares `Requires GUI` (`scripts/spawn-verifier.sh`, where `main` sets `codex_sandbox`). In `scripts/card-test.sh`, `verifier_replay_profile` gives that verifier full access only for the host access line. So with a Claude worker and a Codex verifier, a GUI card's Checks replay under `:workspace` and can show a red the real seat would not see. Card 484 mended the worker's side. This was read from the code, not seen on a live card.

## Objective

When a card declares `Requires GUI`, card-test replays its Claude worker's Checks with the access dispatch gives the Codex verifier.

## Inputs (read these in your own context)

- `scripts/gui-verifier-replay-access-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-test.sh`: `verifier_replay_profile`, `replay_profile` and `check_card`.
- `scripts/spawn-verifier.sh`: `extract_requires_gui`, `probe_verifier_transport`, `is_panel_mode`, `print_verifier_host_access`, and in `main` its option, the usage lines and the lines that set `codex_sandbox`.
- `scripts/spawn-worker.sh`: only the `--print-gui-access` option in `main`, as the pattern to follow.
- `scripts/models.sh`: `resolve_codex_sandbox_decision`.
- `docs/dispatch-contract.md`: the passage from "Commit the card and test on the intended dispatch base" to "Read the results in order".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/spawn-verifier.sh`: an option, `--print-gui-access CARD REPO`, that prints `danger-full-access` when `Requires GUI` lifts this card's Codex verifier out of the sandbox, and nothing otherwise. It uses `extract_requires_gui` and `resolve_codex_sandbox_decision`, starts nothing and writes nothing.
2. `scripts/card-test.sh`: `verifier_replay_profile` asks that option as well as the host access one.
3. `docs/dispatch-contract.md`, in the passage named under Inputs: the sentence on a Claude worker's additional run says that it uses `:danger-full-access` when dispatch grants its Codex verifier `Requires GUI`, or when the host access line takes effect.
4. `scripts/gui-worker-replay-access-contract-smoke.sh`, card 484's frozen block. Its case `claude_worker` holds the behaviour this card ends. This card authorises one amendment, these two lines, and nothing else in the block moves. The digest is exact, so copy the text exactly.

```text
    """A Claude worker has no Codex sandbox to lift, so its Checks run with the Codex verifier's access."""
    full("with the line", replay(GUI.format("true"), worker=OPUS, verifier=SOL_VERIFIER))
```

| Assertion in card 484's block | Before | After |
| --- | --- | --- |
| `claude_worker`, with the line | `:workspace` | `:danger-full-access`: moves |
| Every other assertion | | carried forward |
| Digest | `76b949f92e026fd010964eafe124111db3a98f003abc8a91bf15e5e560b4d07e` | `74b61711926f078bb021c093313464514cae10888f8490a2d8b47beb3bd33fb8` |

5. `stage-cards/484-gui-worker-replay-access.md`: the `Assertions digest` line takes the digest after, in the form it has now. At the end append a blank line, `## Amendment, <day> <month> <year>` with the date of the change, a blank line and a note, which ends the card. The note names card 503 and P-20261229-9972, quotes the operator's words that approved it, "yes to all as recommended, card the trigger and standing yes", exactly as spelt, and gives the path of the amended smoke, what moved and why, that it supersedes what criterion 2 and the Constraints of card 484 say of a Claude worker's card, and both digests.

## Constraints

The profile of the sandbox rows of the Checks:

| Worker and verifier | No line | `Requires GUI` true | Host access line | Both |
| --- | --- | --- | --- | --- |
| Claude and Codex | `:workspace` | `:danger-full-access`, new | `:danger-full-access` | `:danger-full-access`, new |
| Codex and Claude, Codex and Codex | `:workspace` | `:danger-full-access` | `:workspace` | as `Requires GUI` |
| Claude and Claude | no sandbox rows | none | none | none |

For Claude and Codex, `Requires GUI` follows dispatch:

| Case | Profile |
| --- | --- |
| The value is `true`, `True`, `TRUE`, `yes` or `1`; of two lines the first decides | `:danger-full-access` |
| Any other value | `:workspace` |
| A narrower or wider sandbox setting, in the environment or the manifest | Changes nothing: with a true line full access, without one `:workspace` |
| The verifier's transport resolves to `sdk`, which always runs read-only | `:workspace` |
| A verifier panel, whose Codex member dispatch lifts whatever the transport | `:danger-full-access` |

- The rule stays in one place. Card-test does not list the true values or read the line itself, and does not take the answer from card-lint's `requires_fields`.
- Criterion commands of a GUI card still earn their single WARN and are not replayed.
- `--print-host-access` prints what it prints today. No change to `scripts/models.sh`, `scripts/spawn-worker.sh` or `scripts/card-lint.sh`.
- Never start a real worker or a real Codex.
- A removal that the worker or the verifier runs is a plain `rm` command with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script. Claude Code prompts for a removal it cannot inspect, and no rule can allow it. This governs the commands they run, not code inside the frozen test.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/gui-verifier-replay-access-contract-smoke.sh
- green: bash scripts/gui-verifier-replay-access-contract-smoke.sh pairings not_granted
- green: bash scripts/gui-worker-replay-access-contract-smoke.sh gui not_gui same_rule docs
- green: bash scripts/verifier-host-access-contract-smoke.sh
- green: bash scripts/card-test-replays-criterion-commands-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-test-replay-contract-smoke.sh
- green: bash scripts/one-history-copy-contract-smoke.sh
- green: bash scripts/server-start-and-remotes-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/verifier-route-matrix-smoke.sh
- green: bash scripts/sandbox-grants-smoke.sh
- green: bash scripts/sandbox-scope-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. The whole of `scripts/gui-worker-replay-access-contract-smoke.sh` exits 0 as well. Named cases belong to Check 1.

1. **The replay has the verifier's access (P-20261229-9972).** `gui`: each true value, two lines, a narrower and a wider setting and manifest, both lines, and a panel under either transport.
2. **Nobody else gains access.** `pairings` and `not_granted`: every other cell of both tables, with a narrower and a wider setting and manifest and no line. Check 2 is green on the base too.
3. **One rule.** `same_rule` adds a value to dispatch's rule in a copy of the scripts, and the replay follows it. The verifier cites the line in `scripts/card-test.sh` that asks `spawn-verifier.sh`.
4. **The option has no side effects.** `option`: what it prints for four cards, that it leaves the repository as it was and that it does not start Codex. The verifier also follows the option from the top of `scripts/spawn-verifier.sh` to its exit and confirms that nothing on the way launches a role, writes under the repository or changes a file.
5. **The document and the amendment are true.** `docs` and `owners`. The verifier reads the sentence against the code and the note against Deliverable 5, and runs `bash scripts/check-contract-test-gate.sh --verify-card stage-cards/484-gui-worker-replay-access.md --base <dispatch-base-sha>`, which exits 0.
6. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/gui-verifier-replay-access-contract-smoke.sh`
- **Assertions digest:** `sha256:42eaa3ab5a17fd83028f260cdf47fa8eb91e1b66cd8b708caa79cf95eb4f83d6`
- **Oracle proof:** Red on `a0b780d3`, exit 1, first at `gui: true: the Checks ran under [':workspace', ':workspace'], not :danger-full-access`. `option`, `same_rule`, `docs` and `owners` are red there too; `pairings` and `not_granted` pass on it. A disposable stand-in with the amendment passes every case. Fifteen altered stand-ins each fail the case meant for them: the SDK transport ignored, a panel refused, a panel judged by its transport, any wide setting taken for the line, host access lost, full access for everyone, a list of values in card-test, a note that does not name this card, a note that quotes the approval of the batch in place of the proposal's, an option that writes in the repository, one that prints for a Claude verifier, a wider setting and a wider manifest that override the line, and a narrower setting and a narrower manifest that lift the sandbox without it
- **Residual risk:** The smoke's launcher is a stand-in that records the profile, so it does not show that a real Codex accepts it. Cards 354 and 484 already use the same profile. `owners` pins card 484's new digest, so a later authorised amendment of that block turns it red.
- **Preparation receipt:** On the stand-in every Check exits 0, run one at a time at the final digest. The parent runs card-test on the commit it queues. Lint names more smokes that read `scripts/spawn-verifier.sh`, `scripts/card-test.sh` or `docs/dispatch-contract.md`. They are left out of Checks because they cover dispatch and other passages, which do not change. The run on the stand-in of the 27 likeliest to notice: pending

## Out of scope

Whether a browser starts in the replay (P-20261228-0ab4). Replaying criterion commands of a GUI card. A panel whose named verifier is Claude.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 1.7M cache-inclusive tokens per worker/verifier pair. 484-gui-worker-replay-access, the same change on the worker's side, took 1,616,344. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, jq, yq and Python 3. Repositories and homes are disposable stand-ins. No network or live credentials.

## Amendment, 31 December 2026

The operator's tuning change of 31 December 2026, made in chat, has card-test run a Check once where one run settles it. A green Check with no declared seat gap that passes in the Codex sandbox is no longer run on the host, so it has a `sandbox-check-N` row and no `check-N` row. A green that does not pass there runs in the sandbox, on the host and in the sandbox again. In `scripts/gui-verifier-replay-access-contract-smoke.sh` these expectations move:

- Control: host rows `check-1` and `check-2` PASS; now `check-2`, the red.
- Under full access: 2 sandbox runs and a host row for the green; now 2 sandbox runs and no `check-1` row.
- Under `:workspace`: 2 sandbox runs; now 3, and `check-1` is still PASS. With no sandbox: still no sandbox run, and `check-1` PASS.
- `owners`: card 484's digest `sha256:74b61711926f078bb021c093313464514cae10888f8490a2d8b47beb3bd33fb8`; now `sha256:4870f676deb2fe6074a2fc52b13a819023bc034c27f838129604818ac348fe63`.

The assertions digest moves from `sha256:b2f80e671b9d74d72bc7d89c2c7e488bb3a33c084b2cbb5bd2c39ab6b5995027` to `sha256:42eaa3ab5a17fd83028f260cdf47fa8eb91e1b66cd8b708caa79cf95eb4f83d6`.
