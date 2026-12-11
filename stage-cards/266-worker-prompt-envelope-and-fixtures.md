# Stage card 266: The worker prompt covers the envelope command, smoke markers, scratch fixtures and guard literals

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/266-worker-prompt-envelope-and-fixtures
- **Proposal:** P-20261117-93ab, P-20261126-8480, P-20261122-998d, P-20261117-cc46
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254: a Codex worker and a Claude verifier, cross-family. Five short additions to one template at fixed places; medium worker effort, no frontier tier.
- **Open decisions:** (1) Should the worker prompt also tell the worker to run the subscriber's leak guard before reporting pass (the second half of P-20261117-cc46)? Recommended answer: no, not on this card. From a worker seat the guard cannot see the worker's changes: the publish-guard pre-commit hook reads only the staged index, and a worker may not stage (under Codex workspace-write `git add` also fails on the worktree's index lock); the personal and strict pattern files are gitignored `.local` files that a run worktree never receives (`ensure_run_worktree` copies none, as P-20261206-b83e found); and a tracked standalone scanner such as fin-ops' `scripts/check-secrets.sh` uses `git grep`, which skips untracked files: a scratch copy of it exited 0 over a new untracked fixture holding a synthetic secret reference and 1 when the same line was added to a tracked file. So this card ships "build the synthetic literal from parts, never bypass a hook, never claim a guard ran", and a guard run over the candidate outside the worker sandbox should be carded with P-20261206-b83e (held). Answering no, as recommended, keeps the digest; answering yes (the worker must run a guard) changes the `guard-literal` case and forces a new digest. (2) The smoke-markers rule also tells the worker that a new `scripts/*-smoke.sh` that is not the card's frozen test carries a `# AUTOMETTA-CONTRACT-NONE reason=<why>` comment line. P-20261126-8480 asked only for assembling markers; this half comes from this card's probe, where the gate refused a new smoke with no marker. Recommended answer: keep it, since the same `--verify-card` step the card adds would otherwise refuse every new worker smoke. Keeping it, as recommended, keeps the digest; dropping it removes the NONE term from the `smoke-markers` row and forces a new digest.
- **Cold read:** GPT-6.2 Sol (Codex, read-only), pooled, 11 December 2026. Open decision 1's yes/no digest wording was inverted: fixed. The taught NONE line lacked the `#` and reason form the gate requires: card and `smoke-markers` re-frozen with a mutant. `pwd -P` of the current directory can miss a `state` symlink: the fixture rule now resolves the write target's directory. Verify step when the checker is absent or reports not applicable: one sentence added. "Land the preparation files first": not a card defect, queueing commits card and oracle to the base (`skills/autometta-card-review/SKILL.md` line 325). Prefix test narrower than byte-for-byte (minor): left frozen as is; criterion 3 now asks the verifier to confirm from the diff that the new text holds no per-dispatch value.

## Surfacing concern

Four lessons each cost a worker attempt, and all four are things only the worker prompt can tell a worker.

- P-20261117-93ab (contract-crawler 37, attempt 2): a Claude Sonnet worker finished its repair with every gate green, then chained the envelope write after an `rm -rf` of a scratch directory in one shell command. The permission layer refused the whole command, the headless worker stopped to ask for approval nobody could give, and the tick marked the stage stalled (`worker_envelope_missing_after_exit`): 646k tokens and one attempt for finished work.
- P-20261126-8480 (autometta 191, attempt 2): by the proposal's account the worker wrote the contract BEGIN marker literally in a new fixture smoke and the required contract check refused the candidate (the `contract-gate.txt` it cites, as kept today, shows a later PASS run, not the refusal; this card's probe reproduces the refusal). The oracle skill says to assemble marker text, but workers never read that skill. A probe for this card found a second trap beside it: a new untracked `scripts/*-smoke.sh` with no marker at all is refused too ("no ... BEGIN marker found, but scripts/*-smoke.sh files are contract-test candidates") until it carries a NONE line.
- P-20261122-998d (autometta 183, attempt 3): a failed directory change left an ad hoc fixture running in the run worktree, where `state` is a symlink to the live subscriber state. The fixture appended a scratch stage to the live `state/state.yaml` and the worker removed it again by hand. The symlink is deliberate and load-bearing (`ensure_run_worktree` in `scripts/tick.sh`); the fix is in the fixture, never in the link.
- P-20261117-cc46 (fin-ops 12): a test held a literal synthetic secret-reference URI that the repository's leak guard blocked, and the guard first ran at preservation. Only part of this proposal is carded: see Open decisions.

Today `templates/worker-prompt.md` calls the envelope the "final action" (Step 6 and the Hard rules) but says nothing about the command that writes it. Step 3 names the markers but not assembling them. Nothing covers scratch fixtures or guard-blocked literals.

## Objective

The worker prompt, as `render_prompt` in `scripts/spawn-worker.sh` renders it, tells the worker five things in fixed sections of its stable prefix: write the envelope with a command of its own and retry it alone if refused; assemble marker text in a smoke it writes and declare a NONE line on a new smoke; run the contract gate's `--verify-card` step from the repository worktree before reporting pass; abort a scratch fixture on a failed directory change and check the resolved path before any `state` write; build a guard-blocked fixture literal from parts and never bypass a hook. Nothing else in the prompt changes.

## Where each rule goes

Each rule is one line (one paragraph or one bullet, no hard wrap) inside the named section of the rendered prompt, above `## This dispatch`, outside any HTML comment. Terms are matched case-insensitively as fixed strings; the wording around them is the worker's.

| Rule | Section (exact heading) | The one line must contain |
|---|---|---|
| Envelope command | `## Step 6: Write the dispatch envelope` | `of its own`, `chain`, `refused`, `alone`, `approval` |
| Smoke markers | `## Step 3: Produce the deliverables` | `smoke`, `assemble`, `# AUTOMETTA-CONTRACT-NONE reason=` |
| Verify step | `## Step 5: Check your own output` | `scripts/check-contract-test-gate.sh --verify-card`, `contract-gate: combined card and worktree check PASS`, `worktree` |
| Scratch fixtures | `## Hard rules for every dispatch` | `fixture`, `abort`, `resolved`, `symlink`, `live` |
| Guard literals | `## Hard rules for every dispatch` | `fixture`, `guard`, `from parts`, `--no-verify` |

No line of the rendered prompt may contain `git hook run`, `.git/hooks` or `core.hooksPath`.

## Inputs (read these in your own context)

- `templates/worker-prompt.md` (the whole file; the caching note at the top)
- `scripts/spawn-worker.sh` `render_prompt` (about line 94): it reads `$work_dir/templates/worker-prompt.md` first and falls back to the autometta tree's copy
- `scripts/check-contract-test-gate.sh` usage block and `cmd_verify_card` (about line 238)
- `scripts/no-operator-dotfiles-contract-smoke.sh` (card 213's frozen rule about the disposable home, which the new lines must not disturb)
- `scripts/worker-prompt-guidance-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `templates/worker-prompt.md`: the five rules of the table above, each at its place.
   - Envelope command: the envelope stays the final action (keep "final action" in Step 6 and in the Hard rules bullet). Write it with a command that does nothing else, never chained after another command. Clean-up is optional and runs before it in separate commands; a refused clean-up or other command is skipped and noted in `notes`, never a reason to stop. If the envelope write itself is refused, retry that write alone at once. Never end the session asking for approval for any refused command.
   - Smoke markers: a smoke the worker writes assembles any contract marker text it writes (for example `"AUTOMETTA-CONTRACT-""BEGIN"`), and a new `scripts/*-smoke.sh` that is not the card's frozen test carries a shell comment line of its own, `# AUTOMETTA-CONTRACT-NONE reason=<why>`, with a non-empty reason: the gate (`scripts/check-contract-test-gate.sh`, about line 321) refuses the marker anywhere else or without a reason, so the prompt must teach that exact form.
   - Verify step: from the repository worktree named in "This dispatch", run `bash scripts/check-contract-test-gate.sh --verify-card <the stage card path from This dispatch>` and confirm it exits 0 and ends with `contract-gate: combined card and worktree check PASS` (in a run worktree it always prints that line on success; the "not applicable" exit 0 needs a tree with no git revision) before reporting `status` pass. When the repository has no copy of the script, the worker says so in `notes`, and that alone does not change `status`.
   - Scratch fixtures: abort on a failed directory change (`set -e`, or `cd "$dir" || exit 1`) and, before any write to a `state` path, check that the resolved directory of the write target itself (for example `cd "$(dirname "$target")" && pwd -P`) is inside the scratch directory, not only the current directory, because a `state` entry under a safe-looking directory may be a symlink; say that `state` in a run worktree is a symlink to the live subscriber state, and never remove or replace it.
   - Guard literals: a test fixture that needs a synthetic value a leak guard blocks, such as a synthetic secret reference, builds it from parts at run time; a fixture that needs a home path takes it from `$HOME` or `mktemp` at run time. A fixture never holds a real secret or a real personal value. Never bypass a guard or hook (`--no-verify`), and do not report that a guard passed unless one ran.

## Constraints

Path claims: `templates/worker-prompt.md`.

- Everything new sits above `## This dispatch` and holds no per-dispatch value and no `<<placeholder>>`, so the prefix stays byte-identical across dispatches (the caching note, `docs/cost-log.md`). Leave the `## This dispatch` block exactly as it is.
- Keep the seven `## Step N:` headings, their numbers and titles, and the single `## Hard rules for every dispatch` heading. Keep the envelope example's five keys.
- Card 213's frozen rule (`no-operator-dotfiles-contract-smoke.sh`): the first line of the rendered worker prompt that contains `ZDOTDIR` must stay the disposable-home rule. No new line may mention `ZDOTDIR`.
- `scripts/check-contract-test-gate.sh` skips `templates/` (pinned by `gate-smoke.sh`), so the template may name markers; that must stay true, and the gate is not edited.
- The verify step names the vendored copy in the repository worktree. The tick's own check runs the installed checker with `--base <dispatch sha>`; without `--base` the worker's run compares against `HEAD`, which is the dispatch base only because a worker never commits. Do not tell the worker to commit, stage or pass `--base`.
- Baseline: fourteen frozen contracts were red on 8 December and are excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). Four of them drive `scripts/spawn-worker.sh`, which reads the claimed template: `budget-fail-closed-smoke.sh`, `landing-dispatch-smoke.sh`, `panel-receipts-contract-smoke.sh` and `dependency-graph-smoke.sh`. Their first failures must not change. `agent-activity-smoke.sh` and `agent-burn-smoke.sh` are also red wherever `AUTOMETTA_HOME` is exported, and `cwd-independence-smoke.sh` needs a live `state/state.yaml`; none reads the claimed file.

## Checks

- red: bash scripts/worker-prompt-guidance-contract-smoke.sh
- green: bash scripts/no-operator-dotfiles-contract-smoke.sh
- green: bash scripts/small-dispatch-fixes-smoke.sh
- green: bash scripts/envelope-migration-smoke.sh
- green: bash scripts/gate-smoke.sh
- green: bash tests/contract-gate-smoke.sh
- green: bash scripts/vendor-staleness-smoke.sh
- green: bash scripts/refresh-smoke.sh
- green: bash scripts/lesson-receipts-smoke.sh
- green: bash scripts/local-route-smoke.sh
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's eight cases are the whole of its coverage. Each renders the worker prompt through the real `render_prompt` lifted from `scripts/spawn-worker.sh`, as card 213's oracle does.
   - `envelope-own-command`, `smoke-markers`, `verify-card`, `scratch-fixture-state`, `guard-literal`: one line in the named section holds every term of its table row; `guard-literal` also finds no `git hook run`, `.git/hooks` or `core.hooksPath` anywhere in the prompt, and `envelope-own-command` still finds "final action" in Step 6.
   - `placement-controls`: on a fixed skeleton template rendered through the same function, the sample lines pass in the right sections and fail when placed under `## This dispatch`, inside either HTML comment, under Step 1, or split over two lines. A NONE line taught without its leading `#` fails `smoke-markers`, and a promised hook run is detected.
   - `prefix-stable`: two renders for different stages, identities and work dirs have byte-identical prefixes above `## This dispatch`, with no per-dispatch placeholder or value in it.
   - `structure-kept`: the seven Step headings, the Hard rules heading, the envelope example's keys and the template's `## This dispatch` block are as on the base.
2. The green Checks are the prompt-render, gate, envelope, vendoring, lesson and verifier-prompt regressions; 213's `no-operator-dotfiles-contract-smoke.sh` is among them unchanged.
3. The independent verifier reads the five new lines against Deliverable 1 and the table, and confirms from the diff that only `templates/worker-prompt.md` changed. It also confirms these constraints, which no frozen case measures: the verify line tells the worker neither to commit, stage nor pass `--base`; the Hard rules bullet still calls the envelope the final action; no new text tells the worker to remove, replace or tidy the `state` symlink; and no new text holds a per-dispatch value. These are the complete prose cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/worker-prompt-guidance-contract-smoke.sh`
- **Assertions digest:** `sha256:8bbf52c3ce14ccc0213ee6fdac46815d1b31890e506ec8c1c7db1dd744cd9da6`
- **Oracle proof:** On dev `08131bb`, with `AUTOMETTA_HOME` exported to a temporary directory, each case run alone:
  - `envelope-own-command` exits 1 at "no line under '## Step 6: Write the dispatch envelope' says to write the envelope with a command of its own ...".
  - `smoke-markers` exits 1 at "no line under '## Step 3: Produce the deliverables' tells a worker to assemble marker text ...".
  - Re-frozen after the cold read (old digest `sha256:78da8ab5...5534`): `smoke-markers` now requires the gate's own form, `# AUTOMETTA-CONTRACT-NONE reason=`. Re-run on `08131bb` it exits 1 at "... to declare '# AUTOMETTA-CONTRACT-NONE reason=' on a new smoke". Mutant: the earlier stand-in, which taught a bare `AUTOMETTA-CONTRACT-NONE reason=` line, now fails `smoke-markers` at the same message (the gate refuses that form: "marker needs a reason=<text>"); the corrected stand-in, whose taught form the gate accepts (`--worktree` exit 0 on a new smoke carrying it), passes all eight cases.
  - `verify-card` exits 1 at "no line under '## Step 5: Check your own output' names 'scripts/check-contract-test-gate.sh --verify-card' ...".
  - `scratch-fixture-state` and `guard-literal` exit 1 at "no line under '## Hard rules for every dispatch' ...".
  - `placement-controls`, `prefix-stable` and `structure-kept` pass, as guards should.

  Witness: the three guards pass on the base render, so the lifted `render_prompt` reaches the real template; `placement-controls` renders its skeleton through the same function from a fixture `templates/` directory, so each check is shown able to pass and to refuse. Positive control: in a scratch copy of `08131bb` outside the repo with five stand-in lines added to the template, all eight cases passed, `--verify-card` for this card passed in that tree, and strict lint passed with Open decisions set to none. The copy is not part of the dispatch baseline. Under `codex sandbox -P :workspace` the oracle gave the same results: red at the same first failures on the base, all eight cases green on the stand-in.

  Regression rehearsal: every frozen contract (155 files) ran on the base and on the stand-in, four at a time, each with its own `AUTOMETTA_HOME`. The same 17 were red in both: the fourteen of the 8 December baseline, `agent-activity-smoke.sh` and `agent-burn-smoke.sh` (red wherever `AUTOMETTA_HOME` is exported; card 258 left them), and `cwd-independence-smoke.sh` (needs a live `state/state.yaml`). `offline-smoke-homes-contract-smoke.sh` was red once on the base under load (`ticker-fit`) and green on two serial reruns. The first failures of the four baseline reds that drive `spawn-worker.sh` were the same on both trees. Every green Check above passed on both trees.

## Out of scope

- A recovery verb that sends a finished attempt with a missing worker envelope to the verifier (change 2 of P-20261117-93ab).
- `templates/fixer-prompt.md`: the fixer also writes its envelope "as your final action" and carries the same chaining risk; a follow-up for the ledger, not this card.
- Running a leak guard from the worker seat, and copying guard configuration into run worktrees (P-20261206-b83e); see Open decisions.
- The SDK worker route: `scripts/worker-sdk-experiment.py` (card 98) is an unwired experiment that builds its own fixed prompt and never reads this template.
- `skills/autometta-oracle` and `skills/autometta-card-review`: frozen by the preparation trial.
- Removing, replacing or "tidying" the run worktree `state` symlink.

## Budget

- **Preparation allowance:** none set. The preparation checkpoint was removed on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and use temporary directories; the oracle takes about three seconds.

Who receives the new text, and when: `render_prompt` reads the run worktree's own `templates/worker-prompt.md` first. Autometta's own runs, and any subscriber that vendors the template, render the copy committed on that repository's base branch, so a subscriber gets the new rules only after `autometta refresh-repo` (or `refresh-all-repos`) has updated its vendored copy and the operator has committed it on the base branch; until then the tick's vendor-staleness warning names the file. A subscriber with no vendored template falls back to the copy in the autometta tree the tick runs from. This stage's own worker renders the base template, without the new rules.

The verify step was probed from a stand-in for the worker seat: a linked worktree of a fixture repo with the vendored checker, run under `codex sandbox -P :workspace` (Codex CLI 0.177.1's built-in workspace-write profile, a proxy for the dispatch's `--sandbox workspace-write`, not a dispatched worker). `bash scripts/check-contract-test-gate.sh --verify-card <card>` ran there, read a card in the main checkout by absolute path, and printed `contract-gate: combined card and worktree check PASS` with exit 0. A worker-written smoke with literal BEGIN and END lines was refused (exit 1), as was a new smoke with no marker; one with a NONE line and an assembled BEGIN passed. `git add` in the same sandbox failed on the worktree's `index.lock` (outside the writable root).
