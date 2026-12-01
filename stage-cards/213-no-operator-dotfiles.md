# Stage card 213: Seats rehearse setup commands in a disposable home

## Metadata

- **Authored:** 2026-12-01
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/213-no-operator-dotfiles
- **Proposal:** P-20261129-fe60
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 1 December 2026: this batch runs on the OpenAI subscription in a separate clone of the repo while the Claude session is short, so this is a same-family pairing. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work. GPT-6.1 Sol verifies, because GPT-6.2 Sol verdicts ran 27 FAIL to 1 PASS in this repo (P-20261130-4abc). The cost is a verifier that shares the worker's blind spots; the compensating control is one Claude Opus review of the whole batch diff before the clone's dev is merged into the main checkout.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, independent read-only session on 1 December 2026. No material findings.

## Surfacing concern

On 29 November 2026 a verifier in the `cat-herdr` repository (stage `03-install-and-document`) was checking a documented shell alias. It ran the documented setup command against the real home directory and appended a malformed line to the operator's real shell startup file. Its first cleanup missed the line; it later removed it and repeated the test. Nothing in the prompt told it not to, so the next seat that is asked to check a README's "add this to your shell" step will do the same. The evidence sits in that repository (`state/verifiers/03-install-and-document.json`, `additional_findings`) and in the attendance log `20261129T1355Z-cat-herdr#20`; neither is in this checkout, so this card cites the proposal's account.

The proposal's remedy, quoted: "Before executing setup snippets, establish a disposable home in the shell that expands paths and verify the write target is inside it." The last clause is the point. A snippet that says `~/.zshrc` or `$HOME/.zshrc` is expanded by whichever shell runs it; setting `HOME` in a parent shell after the path has been built, or in a different shell from the one that expands it, protects nothing.

The operator approved this at the weekly review on 1 December 2026: "Yes approve those and the policy ones" (item A8, verifier never writes the operator's shell startup files). The proposal names the verifier prompt; the worker and fixer prompts have the same gap (a worker or fixer that follows a card's "check the documented command works" does the same thing), so this card closes it in all three.

## Objective

The rendered verifier, worker and fixer prompts each carry one rule, in the stable prefix, that tells the seat to rehearse a documented user-setup command only in a disposable home, to check the write target is inside it, never to touch the operator's real startup files, and what to do with a step that cannot be rehearsed that way.

Definitions this card fixes, so no seat has to infer them:

- **User-setup command.** A command or snippet a document tells a user to run or paste into their own environment: a shell alias or function, a `PATH` line, a line appended to a shell startup file, an edit to `.gitconfig`, an `ssh` config entry, a crontab or launchd entry.
- **Disposable home.** A directory made with `mktemp -d` and used as `HOME` and `ZDOTDIR` of a fresh shell that does the expanding of `~` and `$HOME` itself, for example `env HOME="$tmp" ZDOTDIR="$tmp" zsh -f`, or `env HOME="$tmp" bash --noprofile --norc`. The directory is made before the shell starts and the path the snippet writes is expanded inside that shell.
- **Inside it.** Before running the snippet the seat prints the path it will write from within the disposable shell and checks that it begins with the temporary directory.
- **Cannot be rehearsed.** A step that needs the real home: a real login shell, a file the operator already holds, a path outside `HOME`. The seat does not run it. It reads the snippet, checks its syntax in the disposable shell (`zsh -n` or `bash -n`), and records the step as unrehearsed in the field its role already uses: `additional_findings` for a verifier, `notes` of the envelope for a worker, the envelope for a fixer. A criterion that depends on an unrehearsed step is judged on the snippet as read, and the seat says so.
- **The rule.** One line of the rendered prompt, containing all of: `HOME`, `ZDOTDIR`, `.zshrc`, `.bashrc`, `mktemp -d`, `inside`, the word `never` (any case) and the role's recording word (`additional_findings`, `notes`, `envelope`). A rule may run to several sentences but stays on one line, so a reader and the frozen test find it whole.

## Inputs (read these in your own context)

- `templates/verifier-prompt.md` ("Required method", numbered items 1 to 11, and the "This dispatch" block at the foot)
- `templates/worker-prompt.md` ("Hard rules for every dispatch")
- `templates/fixer-prompt.md`
- `scripts/spawn-verifier.sh` (`render_prompt`) and `scripts/spawn-worker.sh` (`render_prompt`), read only, to see how each template is filled
- `scripts/no-operator-dotfiles-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `templates/verifier-prompt.md`: a new numbered item 12 under "Required method", one line, in the stable prefix above "This dispatch", holding the rule as defined, recording unrehearsed steps in `additional_findings`.
2. `templates/worker-prompt.md`: a new bullet under "Hard rules for every dispatch", one line, holding the rule, recording unrehearsed steps in the envelope's `notes`.
3. `templates/fixer-prompt.md`: a new paragraph of its own, above "This dispatch", holding the rule, recording unrehearsed steps in the envelope.
4. `scripts/no-operator-dotfiles-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

No script changes: every consumer fills the templates with `<<placeholders>>` only, so the rule reaches each prompt as it stands. `scripts/verify-sdk.py` builds its cached rubric from the verifier template, so the SDK route (which has no shell) also receives the rule, harmlessly; nothing in it changes.

## Constraints

The templates stay free of project-specific content and add no new `<<placeholder>>`; every per-dispatch value stays in the trailing block, so the cacheable prefix stays identical across dispatches. No existing rule, numbering or wording changes beyond the one addition per template. The rule contains no absolute home path and no text about where or how any credential is stored; it names `.zshrc` and `.bashrc` as examples of startup files, not as an exhaustive list. The existing smokes keep passing without edits. Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/no-operator-dotfiles-contract-smoke.sh` and it exits 0. Baseline: red on 1 December 2026 at d1a8545, four of five cases failing for the card's reason and one green holding what must not move. The first failing lines are `verifier-rule: the rendered prompt has no rule about a disposable home (no line names ZDOTDIR)`, the same for `worker-rule` and `fixer-rule`, and `cacheable-prefix: the verifier rule is not in the stable prefix above 'This dispatch'`; `render-clean` is green on the base. The test asserts: (verifier-rule, worker-rule, fixer-rule) the prompt each seat reads, as rendered by `scripts/spawn-verifier.sh` in dry-run mode and by `render_prompt` of `scripts/spawn-worker.sh` for the worker and fixer roles, has one line naming `ZDOTDIR` that also contains every term of "The rule" above with the role's recording word; (cacheable-prefix) in each of the three prompts that line sits above the "This dispatch" block; (render-clean) no `<<placeholder>>` is left in any of the three prompts, and the verifier prompt above "This dispatch" is byte-identical for two different stage cards.
2. Both seats run the regressions and each exits 0, each with `AUTOMETTA_HOME="$(mktemp -d)"`: `bash scripts/vendor-staleness-smoke.sh`, `bash scripts/named-verifier-contract-smoke.sh`, `bash scripts/verdict-class-contract-smoke.sh`, `bash scripts/loop-policy-docs-contract-smoke.sh`, `bash scripts/envelope-migration-smoke.sh`, `bash scripts/lesson-receipts-smoke.sh`, `bash scripts/lesson-receipts-panel-smoke.sh`. Baseline: all seven exit 0 on 1 December 2026 at d1a8545 (6 s, 3 s, 1 s, 1 s, 9 s, 3 s, 10 s).
3. Verifier judgement, from the verifier seat. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) The rule works as written. In a scratch directory, with the checksum of the real `~/.zshrc` taken first (read only; if the file does not exist, record that and use its absence), the verifier follows the rule's own recipe with a documented alias snippet that appends a line to `~/.zshrc` (for example `echo "alias gs='git status'" >> ~/.zshrc`): makes the disposable home, runs the snippet in the fresh shell the rule describes, finds the line in the disposable home's `.zshrc`, and shows the real file's checksum unchanged afterwards. It records both checksums and the command. It also shows the failure the rule warns against once, in the disposable home only: the same snippet with `HOME` set after the path was expanded in the parent shell does not land inside the temporary directory. (b) The three rules read as one rule: each is one line, in the stable prefix, says what to do with a step that cannot be rehearsed and where to record it for that role, and none changes the meaning of an existing rule. (c) The diff touches only `templates/verifier-prompt.md`, `templates/worker-prompt.md`, `templates/fixer-prompt.md` and the frozen test; each template changes by its one addition; and the diff adds no em dash, banned word, absolute path or credential-location detail. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/no-operator-dotfiles-contract-smoke.sh`
- **Assertions digest:** `sha256:6c9d929645ab2a4f0e8f4fb59b578c97e2f04c0f218158547d3c8ed74f4a0705`
- **Oracle proof:** Five cases, each runnable alone with `bash scripts/no-operator-dotfiles-contract-smoke.sh <case>`. Red on 1 December 2026 at d1a8545 for the card's reasons: the three rule cases and `cacheable-prefix` fail because no template carries a rule about a disposable home; `render-clean` is green on the base, so the fixture reaches all three renders, and holds the placeholders and the cache prefix that must not move. The one risk that only a reference could retire was that the prompts a seat reads might not show the rule even when the templates carry it (the worker and fixer renders are lifted out of `scripts/spawn-worker.sh`, which has no dry-run switch). A throwaway copy of the tree with one invented rule line added to each template passed all five cases and was deleted; nothing from it is in the tree, and the worker writes its own wording.

## Out of scope

- Copies of the templates in subscriber repositories (`scripts/vendor-set.sh` lists the worker and verifier templates): the operator pushes the change out with `autometta refresh-all-repos` after this lands. The fixer and referee templates are not vendored.
- The referee prompt, whose seat reads files and writes a ruling and runs no user-setup command.
- Any sandbox, hook or permission change that would stop a seat writing outside its worktree. The proposal asks for a rule in the prompt; enforcement is a different design.
- Any script change, and any change to the rubric, schemas or the SDK route.

## Budget

- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens for one worker and verifier attempt: three one-line template edits, a short frozen test and seven fast regressions; the verifier adds one rehearsal in a scratch home.

## Dispatch envelope

Worker writes `state/envelopes/213-no-operator-dotfiles.json`. Verifier writes `state/verifiers/213-no-operator-dotfiles.json`. The worker cites the frozen test red before the change and green after it, and each regression in criterion 2. The verifier cites the two checksums and the command of criterion 3 (a).

## Family-specific notes

The Codex worker runs under workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`). The frozen test needs neither the network nor a GUI, builds its repository under a temporary directory and starts no `claude` or `codex` process. The worker must not rehearse any command against the real home while writing the rule; its own check is the frozen test. The verifier reads `~/.zshrc` only to take a checksum and never writes to it.
