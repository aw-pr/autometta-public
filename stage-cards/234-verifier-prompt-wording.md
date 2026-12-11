# Stage card 234: The verifier prompt describes the worktree's state path as possible and gives a reassessment its scope diff

## Metadata

- **Authored:** 2026-12-03
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Original draft:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/234-verifier-prompt-wording
- **Proposal:** P-20261201-a266
- **Also closes:** P-20261201-8924, P-20261201-0280 (already merged into P-20261201-a266)
- **Depends on:** 233-escalations-and-yolo-guidance
- **Dispatch:** serial
- **Amendment authority:** decide-and-flag
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Pairing rationale:** Operator decision, 3 December 2026 ("why dont we split model families like normal?"): cross-family pairing, Codex worker on the OpenAI subscription and Claude verifier, run from the autometta-batch clone. GPT-6.2 Sol is enough for the worker because the deliverable is two edits to one template, fixed by a grep test over named key terms, though every consumer of the template must stay green. Claude Sonnet 5.5 verifies because this is a prose card judged against a grep oracle and a reading of the named skills or template; checking criteria is a reading task and the cheaper Claude tier suffices.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, read-only shared review on 3 December 2026.

## Surfacing concern

The emergence-lab stage 179 verifier (run-20261130-002430) spent effort on two things the prompt had told it to expect and that were not there, and then on one thing the prompt did not tell it about.

P-20261201-a266 (merged with P-20261201-0280): `templates/verifier-prompt.md` says an untracked `state` path and deletions of the tracked `state/` files appear "in **every** run worktree, worker output or not". The stage 179 verifier investigated expected state deletions and an untracked state link that did not appear (`state/verifiers/179-network-merging.json`, `additional_findings`). The dispatch replaces the tracked `state/` directory with a symlink to the subscriber's real state only in some worktrees, so the prompt should say these entries may appear, say what each looks like, and say that neither is a candidate change, and tell the verifier to read the actual `git status` before treating either as a finding.

P-20261201-8924: the fresh 179 verifier found `git status` and `git diff HEAD` empty for the preserved candidate, because a reassessment candidate is a commit and no longer a dirty tree, so a scope criterion (criterion 7) could pass whatever paths changed. The prompt should say that in a reassessment dispatch the scope is judged on the base-to-candidate diff, give that command, and keep the clean-worktree check as a separate check. What the tick already supplies: the "Independent reassessment" block that `verifier_context` in `scripts/lib/reassessment.py` (lines 440 to 445) appends to the dispatch context already names the command, `git diff <dispatch_base_tip> <candidate>`, but only as how to review the implementation, and the template itself has no reassessment wording; the template is the only place the rule belongs. The proposal's evidence was produced before the template said so.

Both edits are to the one template, which is also the source of the SDK route's cacheable rubric (`build_static_block` in `scripts/verify-sdk.py` reads it, so the SDK prefix changes once, on the first dispatch after landing, and then caches again). Its other consumers are named in Inputs.

## Objective

A verifier reading `templates/verifier-prompt.md` is told that the untracked `state` path and the `state/` deletions in a run worktree may appear, what they look like, that neither is a candidate change, and to check the real status first; and is told that in a reassessment dispatch the candidate is a commit, so its scope is judged on the base-to-candidate diff the dispatch names, with the clean-worktree check kept apart.

Definitions this card fixes, so no seat has to infer them:

- **Key terms.** The words and phrases that must appear in the template for one deliverable, matched case-insensitively and in any order, with whitespace and line wrapping flattened. They are the test's evidence, not the required sentence: a synonym that keeps the meaning is fine so long as the listed terms also appear.
- **State-path paragraph.** The paragraph of the template that begins "The same exclusion covers the substitution", currently line 31.
- **Reassessment dispatch.** A dispatch whose context carries an `## Independent reassessment` section, written by `verifier_context` in `scripts/lib/reassessment.py`. In it the candidate is the commit named there, and the dispatch base is the `dispatch_base_tip` of the stage.
- **Scope check in a reassessment.** The changed paths are those of `git diff <dispatch_base_tip> <candidate>`, with the same `state/` exclusion as any dispatch. The clean-worktree check (that the verifier's own worktree holds no changes of the verifier's making, and the candidate commit is the one named) is a separate check, kept, and does not stand in for the scope check.

## Inputs (read these in your own context)

- `templates/verifier-prompt.md`
- `scripts/lib/reassessment.py` (`verifier_context`, lines 420 to 445)
- `scripts/spawn-verifier.sh` (`render_prompt`), `scripts/spawn-verifier-panel.sh` (the template read near line 168), `scripts/verify-sdk.py` (`build_static_block`, the `TEMPLATE` constant), `scripts/retro-grade-batch.py` (the `VERIFIER_TEMPLATE` constant), `scripts/vendor-set.sh` (the template is vendored into subscribers)
- the smokes that read the template: `scripts/loop-policy-docs-contract-smoke.sh` (rule 11 and `FOLLOW-UP`), `scripts/verdict-class-contract-smoke.sh` (case (f), the prompt points), `scripts/named-verifier-contract-smoke.sh`, `scripts/cwd-independence-smoke.sh`
- `scripts/proposals.sh show P-20261201-a266` and `scripts/proposals.sh show P-20261201-8924`
- `scripts/verifier-prompt-wording-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `templates/verifier-prompt.md`, state-path paragraph (P-20261201-a266): says the untracked `state` path and the deletions of tracked files under `state/` may appear in a run worktree, where the dispatch substitutes a symlink for the tracked directory, rather than that they appear in every one; describes what each looks like (an untracked `state` entry, and deleted entries for the tracked files under `state/`, which for this repo are `state/envelopes/README.md`, `state/handoffs/.gitkeep` and `state/handoffs/README.md`); says neither is a candidate change and neither may be cited against any criterion; says to read the actual `git status` and trust it over this description; and keeps the sentence that a scope FAIL must name a changed path outside `state/` that no deliverable covers.
2. `templates/verifier-prompt.md`, a new paragraph placed after the paragraph that begins "You evaluate the **dirty working tree**" and before "Dispatch-loop state files" (P-20261201-8924): in a reassessment dispatch the candidate is a commit, so `git status` and `git diff HEAD` can be empty; the scope of the change is judged on the base-to-candidate diff, `git diff <dispatch_base_tip> <candidate>`, with the base and candidate taken from the "Independent reassessment" section of the dispatch; the clean-worktree check is kept as a separate check.
3. `scripts/verifier-prompt-wording-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

Claims closure: the consumers of the template are listed in Inputs, and none of them quotes the changed sentence. The SDK route's "Dispatch contract reminders" block in `scripts/verify-sdk.py` carries no state-path text, so it needs no edit, and this card edits no script.

## Constraints

Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Edit `templates/verifier-prompt.md` and nothing else: no script, no skill, no other template, no card. Keep the numbered rules 1 to 12 and their numbers exactly (the regression cases read rule 11's `FOLLOW-UP:`), keep every `<<placeholder>>` and the block order (the stable rubric above the `## This dispatch` block, the facts placeholder before the comment that opens the variable block), and keep the names the verdict-class smoke requires (`failure_class`, `defect_class`, `breaks`, the four class names, and the rule that `overall` is FAIL exactly when a criteria entry is FAIL). Add no new placeholder and no per-dispatch value above the cache breakpoint (the SDK route's prefix must stay identical across stages). The template stays family-neutral and repo-neutral apart from the existing state-path description. The exclusion of dispatch-loop state files from scope stays as it is. Paths in committed material are repo-relative.

## Checks

- red: bash scripts/verifier-prompt-wording-contract-smoke.sh
- green: bash scripts/named-verifier-contract-smoke.sh

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/verifier-prompt-wording-contract-smoke.sh` and it exits 0. Baseline: red on preparation revision `584e397`; see Oracle proof. The test has one case per deliverable 1 and 2 and a case for each regression it carries, runnable alone with `bash scripts/verifier-prompt-wording-contract-smoke.sh <case>`, and asserts on `templates/verifier-prompt.md`, case-insensitively and in any order. State path (1): `may`, `untracked`, `state`, `symlink`, `deletions`, `state/envelopes/README.md`, `not a candidate change` or `neither` with `candidate`, `git status`, `scope`, and the absence of the phrase "in every run worktree" (with or without the bold markers). Reassessment (2): `reassessment`, `Independent reassessment`, `git diff`, `dispatch_base_tip` or `dispatch base`, `candidate`, `empty`, `scope`, `clean`, `separate`. Regressions held by the same test: the twelve numbered rules still numbered 1 to 12; rule 11 names `FOLLOW-UP`; every placeholder the spawn scripts fill is still present once (`<<stage-id>>`, `<<stage-card-path>>`, `<<artefact-path>>`, `<<verifier-tier>>`, `<<orchestrator-identity>>`, `<<family-specific-notes-or-none>>`, `<<established-facts-section>>`); the `## This dispatch` block is still last and holds all of the per-dispatch placeholders and no other section holds one other than the facts line; the exclusion of dispatch-loop state files from scope is still stated.
2. Both seats run the regressions and each exits 0. Baseline: all seven exit 0 on 3 December 2026 at c9fdd6c (0, 3, 0, 10, 3, 3 and 41 seconds, in the order listed). Run each with `AUTOMETTA_HOME="$(mktemp -d)"`, `AUTOMETTA_CLAUDE_LIVE_READ=0` and `AUTOMETTA_CODEX_LIVE_READ=0`: `bash scripts/loop-policy-docs-contract-smoke.sh`, `bash scripts/named-verifier-contract-smoke.sh`, `bash scripts/cwd-independence-smoke.sh`, `bash scripts/lesson-receipts-panel-smoke.sh`, `bash scripts/live-lesson-lookup-contract-smoke.sh`, `bash scripts/proposals-smoke.sh`, `bash scripts/reassessment-smoke.sh`. Four contracts that read the template or its SDK route are excluded because they are red on the base for reasons the template does not touch: `scripts/verdict-class-contract-smoke.sh` (exit 1 at c9fdd6c: case (g), "state/verifiers/205-tier-checks.json no longer validates: None is not of type 'string'"), `scripts/panel-receipts-contract-smoke.sh` (exit 1: a lesson-exposure expectation in its case 193), `scripts/sdk-cache-smoke.sh` (exit 2: `ANTHROPIC_API_KEY not set`) and `scripts/sdk-pin-smoke.sh` (exit 1: python3 cannot import claude-agent-sdk). The verifier records each excluded smoke's exit on the candidate and confirms it is the same as on the measured base below; the prompt points case (f) of the first is held by the frozen test's own regression case.
3. Verifier judgement, from the Claude verifier seat, with fixtures of its own. Baseline: not applicable. This is a closed list of named cases and the stage fails on any of them; anything further goes in `additional_findings` as a `FOLLOW-UP:` line. (a) Conditional wording. The state-path paragraph says "may" appear and nowhere says the entries appear in every worktree, and a reader following it checks `git status` first; the verifier builds one temporary clone with the tracked `state/` directory replaced by a symlink and one without, and confirms the paragraph's description is true of the first and says nothing false of the second. (b) Reassessment scope. The new paragraph's command is `git diff <dispatch_base_tip> <candidate>` as `verifier_context` prints it (lines 440 to 445 of `scripts/lib/reassessment.py`); the verifier builds a temporary repository with a base commit and a candidate commit that changes one path outside `state/`, leaves the working tree clean, confirms `git status -s` and `git diff HEAD` are empty and the named command lists the changed path, and confirms the paragraph says the scope criterion is judged on that command and the clean-worktree check stays separate. (c) Cache prefix. Rendering the SDK static block (`build_static_block`) twice with different stage ids yields identical text above the `## This dispatch` block, and the template change added no placeholder. (d) Consumers. `git diff --stat` against the dispatch base shows `templates/verifier-prompt.md` and nothing else outside `state/`, and each consumer named in Inputs still reads the template (the four excluded smokes' exit statuses are unchanged). (e) Style. The diff contains no em dash and none of the four banned words, uses British English, and carries no absolute home-directory path.

**Preparation regression receipt.** Preparation baseline in the offline Codex workspace-write seat on `584e397`, with the approved preparatory test changes present: 6 green; red: `cwd-independence`. The cwd-independence smoke failed its retro-grade dry run. In the actual batch checkout it requested 20 completed stages and found 15. The four additional comparison commands returned 0 (verdict-class), 1 (panel-receipts), 2 (sdk-cache), and 1 (sdk-pin). Use these observed exits for the candidate comparison.

## Contract test

- **Test file:** `scripts/verifier-prompt-wording-contract-smoke.sh`
- **Assertions digest:** `sha256:b524ed660e5a761ac00dc27c2aab000f732b9ba10d25db4e9de5cc7599980135`
- **Oracle proof:** Base `584e397` returned exit 1. The state-path paragraph still says in every run worktree, and no independent reassessment scope instruction exists. The numbered rule and placeholder controls pass.

**Cold-read disposition.** The alternate dispatch-base regex is kept whole. An independent regression checks failure_class, defect_class, breaks and the four class names. The complete test passed on a fixture containing both required paragraphs; the real template remained red on cases 1 and 2.

## Out of scope

- Any script, including the "Dispatch contract reminders" block in `scripts/verify-sdk.py` and the wording `verifier_context` prints in `scripts/lib/reassessment.py`.
- Making the red smokes listed in criterion 2 green; they are named as excluded with their reasons, and each belongs to its own card.
- Any change to how the dispatch creates the `state` symlink, or to which worktrees get one.
- Any other template, skill or doc, and any card.
- Closing the proposals in the ledger; the orchestrator does that after landing.
- The weekly review's other batches (231, 232, 233).

## Budget

- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 1M cache-inclusive tokens for one worker and verifier attempt: two paragraph edits to one template and a grep test; the verifier builds two temporary repositories, renders the SDK static block twice and runs seven regressions (about a minute in all, the reassessment smoke being the longest).

## Dispatch envelope

Worker writes `state/envelopes/234-verifier-prompt-wording.json`. Verifier writes `state/verifiers/234-verifier-prompt-wording.json`. The worker cites the frozen test's output after the change and each regression in criterion 2, and states the line of the two edited paragraphs. The verifier cites, for criterion 3, the output of each temporary repository check and the `git status -s` and `git diff` lines it compared, and the exit of each excluded smoke on the candidate.

## Family-specific notes

The Sol worker uses Codex workspace-write with the network off; the Claude verifier runs through `claude -p` outside the worker sandbox, and judges with the same offline commands. The frozen test, the regressions and the criterion 3 fixtures need no network, no GUI and no write outside a temporary directory. The excluded `sdk-cache-smoke.sh` and `sdk-pin-smoke.sh` are red in this sandbox because it has no API key and no Agent SDK; that is expected and unchanged.
