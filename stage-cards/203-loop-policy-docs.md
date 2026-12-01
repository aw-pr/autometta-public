# Stage card 203: The policy documents describe the fix loop

## Metadata

- **Authored:** 2026-11-30
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/203-loop-policy-docs
- **Proposal:** P-20261130-b29c
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Depends on:** 202-referee
- **Dispatch:** serial
- **Pairing rationale:** Prose and grep checks against a frozen test, no harness code, so a Sonnet 5.5 worker at medium is the cheapest seat that has landed documentation cards here, and the card's edits are copied from landed behaviour rather than designed. GPT-6.1 Sol rather than GPT-6.2 Sol as verifier, because P-20261130-4abc records GPT-6.2 Sol verdicts running 27 FAIL to 1 PASS and `card-lint` now notes that seat; GPT-6.1 Sol keeps the other family, and its criterion 3 is a closed list so the strictness has nothing to run on.
- **Open decisions:** none
- **Cold read:** Codex GPT-6.1 Sol, read-only, 30 November 2026, cards 207, 207a, 203 and 205 together. Folded in: attempts.jsonl as the one per-stage record; the landing-conflict rule stated per document and tested by key terms; the weekly-review pairing line left for card 204's report; criterion 3 closed.

## Surfacing concern

`docs/proposals/fix-loop.md` (ledger entry P-20261130-b29c, approved by the operator on 30 November 2026) moves diagnosed repair into dispatched roles. Cards 200 and 200a add a fixer and its collect verb, card 201 gives the tick a bounded loop (`Fix rounds`, default 10, inside a `Loop allowance`), and card 202 adds a referee with an `Amendment authority` line whose default is `decide-and-flag`. Once those land, the documents that state the recovery policy still describe the world before them: `CLAUDE.md` says recovery is a chat-managed matter; `docs/dispatch-contract.md` and `docs/tick-loop.md` say "three total worker attempts" and "not an unconditional model-retry loop in the tick" (the ten-attempt default of 30 November, commit 60dca1b, did not reach those two documents, and the template's comment still says three); the negative list in both documents and in the yolo and watch-the-watchers skills forbids resolving a merge conflict outright; and five orchestration skills know nothing of the loop.

Decision 7 of the design note settles the conflict rule: "A chat may resolve a landing conflict when the run's start prompt allows it, and the resolved tree is a new candidate that needs a fresh PASS. The tick still never resolves one." The operator accepted the note's decisions as recommended on 30 November 2026. Today `skills/yolo/SKILL.md` and `skills/watch-the-watchers/SKILL.md` list "resolve a merge conflict" under Never, and the dispatch-contract and tick-loop negative lists say "resolving a merge conflict" without exception.

Card 200a settled that the prose amendments to `CLAUDE.md` and the negative list stay with this card. Prose is the deliverable and there is no executable behaviour of its own, so the contract test is a small grep test over the named surfaces (see Contract test), written to hold whatever exact verb names cards 201 and 202 settle.

## Objective

The recovery policy, the negative list, the card template and the escalations, yolo, requeue, run-design and card-review skills describe the fix loop as it landed: the fixer, the tick's loop with `Fix rounds` (default 10) and `Loop allowance`, and the referee with `Amendment authority` (default `decide-and-flag`). A chat may resolve a landing conflict where the run's start prompt allows it, and the resolved tree then needs a fresh verifier PASS. The two stale "three attempts" statements read ten.

## Inputs (read these in your own context)

- `docs/proposals/fix-loop.md` ("The design", "Decisions for the operator", "The operator's answers")
- `stage-cards/200-fixer-role.md`
- `stage-cards/200a-fix-collect.md`
- `stage-cards/201-fix-loop.md`
- `stage-cards/202-referee.md`
- `CLAUDE.md`
- `docs/dispatch-contract.md` (the recovery policy paragraph and the negative list, near "Forbidden without exception")
- `docs/tick-loop.md` (Automatic retry, and the negative list near "What bounds the verbs")
- `templates/stage-card.md`
- `skills/autometta-escalations/SKILL.md`
- `skills/yolo/SKILL.md`
- `skills/watch-the-watchers/SKILL.md`
- `skills/autometta-requeue/SKILL.md`
- `skills/autometta-run-design/SKILL.md`
- `skills/autometta-card-review/SKILL.md`
- `scripts/loop-policy-docs-contract-smoke.sh`

Read the landed code and docs of cards 200 to 202 (`git log` on `dev` names them) for the exact names of verbs, fields, files and defaults before you write a word about them; the cards above say what was intended and the code says what landed. Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `CLAUDE.md`: the paragraph on operational roles and the recovery policy says there are now two more dispatched roles, a fixer and a referee, that the tick runs a bounded fix loop (`Fix rounds`, `Loop allowance`) before a stage fails, and that the orchestration chat's work is what the loop leaves: escalations, and decisions the referee parks. Keep the ten-attempt sentence, the "Load-bearing beliefs" and the numbered gotchas as they are, except that the belief "Budget file, not retries" gains one clause saying the loop is bounded by a spend allowance and a round ceiling recorded on the stage.
2. `docs/dispatch-contract.md`: the recovery policy paragraph says ten total worker attempts (not three), the sentence that makes "a fourth attempt" need operator authority names the eleventh instead, and describes the loop and the referee in a short paragraph; the negative list states the conflict rule of decision 7 and says the dispatched referee's authority over a frozen test is the bounded authority of `Amendment authority`, not the chat's. Do not change the contract version (card 200a owns that).
3. `docs/tick-loop.md`: the Automatic retry paragraph says ten total worker attempts (not three) and points at the fix loop section card 201 wrote instead of saying the tick never restarts a failed episode; the negative list gets the same conflict rule and referee sentence as Deliverable 2, each document states the rule in its own words.
4. `templates/stage-card.md`: the comment under `Recovery attempt` reads ten, not three; the optional `Fix rounds`, `Loop allowance` and `Amendment authority` lines are documented in a comment with their defaults (10, three times the card's one-attempt spend basis as card 201 settled it, `decide-and-flag`) and with `park` as the other value of `Amendment authority`. They are documented, not added as live lines, so a card that omits them is unchanged.
5. `skills/autometta-escalations/SKILL.md`: an episode that the loop is working is not an escalation to act on; what the chat sees is a stage that left the loop, a referee park, or a flagged amendment, and the skill says how to work each.
6. `skills/yolo/SKILL.md` and `skills/watch-the-watchers/SKILL.md`: the Never list no longer forbids resolving a merge conflict outright. It allows a landing conflict to be resolved only where the run's start prompt allows it, says the resolved tree needs a fresh verifier PASS before it lands, and says the tick never resolves one. Yolo also says what to do with a flagged amendment at hand-back (list it for the operator).
7. `skills/autometta-requeue/SKILL.md`: says when a requeue is wrong because the loop owns the next round, and that a stage leaving the loop is requeued as today. Do not edit the step that changes the pairing (card 205 owns it).
8. `skills/autometta-run-design/SKILL.md`: spend sizing counts the loop: a card's `Fix rounds` and `Loop allowance` bound its worst case, and a batch estimate states which defaults it assumed.
9. `skills/autometta-card-review/SKILL.md`: the interview asks whether a card needs `Amendment authority: park`, and says what `decide-and-flag` means for a card whose criteria are judgement-heavy.
10. `scripts/loop-policy-docs-contract-smoke.sh`: the frozen test, authored by the orchestrator before dispatch. The worker makes it pass and does not edit its frozen block.

## Constraints

Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Every name, default and file path a surface states is one that exists in the landed code or the landed cards 200 to 202; invent none. The ten-attempt default and card-review item 10 stay as they read now (the test's regression cases hold them). Edit each surface once. The conflict rule is stated in each of its four documents in that document's own words; no fixed sentence is required. No edit to `docs/proposals/` (the design note is history), to any script other than the test already provided, or to any card. `AGENTS.md` is a symlink to `CLAUDE.md` and is not edited. The conflict rule never lets the tick, a worker or a verifier resolve a conflict. Paths in committed material are repo-relative.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/loop-policy-docs-contract-smoke.sh` and it exits 0. Baseline: red on 30 November 2026 at 0f61f04 (exit 1 in under a second), naming eleven failing cases of thirteen, first `policy-claude: CLAUDE.md: fix loop: no match for /fix loop/`; `regress-ten-attempts` and `regress-item-ten` are green on the base and must stay so. The test asserts, one case per surface: (policy-claude) `CLAUDE.md` names the fix loop, fixer, referee, `Fix rounds` and `Loop allowance`; (policy-contract) the dispatch contract says ten total worker attempts, names the fix loop and fixer, and no longer says "three total worker" or "a fourth attempt"; (policy-tick-loop) the tick-loop document names the loop, `Fix rounds` and `Loop allowance`, says ten, and no longer says it records three; (negative-list) in both documents the conflict rule is present in key terms (conflict, resolve or resolution, fresh PASS or fresh verdict, the tick never resolves one, the run's start prompt), the referee's authority is tied to `Amendment authority` or the frozen test, and the two old bare prohibitions are gone; (template) the template documents `Fix rounds` with 10, `Loop allowance`, `Amendment authority` and `decide-and-flag`, says ten, and no longer says "Three total worker attempts"; (skill-escalations, skill-requeue, skill-run-design, skill-card-review) each skill names the fix loop plus the terms its deliverable above names; (skill-yolo, skill-watchers) each carries the conflict rule and neither carries the old bare prohibition; (regress-ten-attempts, regress-item-ten) the ten-attempt default and card-review item 10 still read as landed.
2. Both seats run the regressions and each exits 0. Baseline: all three exit 0 on 30 November 2026 at 0f61f04 (0.4, 0.2 and 3.2 seconds). Run each with `AUTOMETTA_HOME="$(mktemp -d)"`. `bash scripts/card-template-smoke.sh`, `bash scripts/card-template-fields-smoke.sh`, `bash scripts/card-lint-smoke.sh`.
3. Verifier judgement, with fixtures of its own. Baseline: not applicable. The verifier checks each of the following cases against the landed code and cards 200 to 202 and fails the stage on any of them. (a) Names, defaults and paths. Each of these, wherever an edited surface states it, exists in landed code or landed cards: `Fix rounds` with default 10; `Loop allowance`; `Amendment authority` with default `decide-and-flag` and the value `park`; the per-stage record `state/uat/<stage>/attempts.jsonl` (card 207 owns it; 201 and 202 append their events there; `fix-loop.jsonl` appears nowhere); the verbs `fix` (200), `fix-collect` (200a) and the referee as card 202 names it. (b) The conflict rule. Each of the four documents (the dispatch contract, the tick-loop document, yolo, watch-the-watchers) states in its own words that a chat may resolve a landing conflict only where the run's start prompt allows it, that the resolved tree needs a fresh PASS, and that the tick never resolves one; none lets the tick, a worker or a verifier resolve a conflict. (c) Stale policy. None of `CLAUDE.md`, `docs/dispatch-contract.md`, `docs/tick-loop.md`, `templates/stage-card.md` and the six skills in Deliverables 5 to 9 still says three attempts or says the tick never repairs a failed episode. (d) Every line the diff adds is free of em dashes, the words `delve`, `leverage`, `seamless` and `robust`, and absolute home-directory paths. (e) The diff edits no file outside Deliverables 1 to 9, no frozen block, not the contract version, not the pairing-change step of the requeue skill and not card-review item 10. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/loop-policy-docs-contract-smoke.sh`
- **Assertions digest:** `sha256:cbb0df25ed69b11d01b40aba0d90493da787399f8ed00dd16eaca26afdfba287`
- **Oracle proof:** Thirteen cases, one runnable alone with `bash scripts/loop-policy-docs-contract-smoke.sh <case>`. Red on 30 November 2026 at 0f61f04 for the card's reason on every surface (the named surface lacks the loop terms or still carries the old text); the two regression cases are green on the base. No full reference was written, by the preparation allowance. Positive proof was a throwaway copy of the eleven surface files under a temporary directory with one synthetic paragraph appended to each and the old sentences cut: all thirteen cases passed there, and the first attempt at that copy failed two cases, on a stale "a fourth attempt" line and on two line-wrapped old prohibitions, which shows the flattening reads wrapped prose and the negative cases bite. The conflict rule and other multi-part statements are checked as key terms per surface, case-insensitively and in any order, not as a fixed sentence. The test names no verb of cards 201 and 202, only the terms the PLAN fixes (`Fix rounds`, `Loop allowance`, `Amendment authority`, `decide-and-flag`, fixer, referee, fix loop).

## Out of scope

- Any change to code, tests of other cards, the contract version, or `docs/proposals/`.
- The requeue skill's pairing step-down, which edits the wrong record (card 205).
- Verifier placement and the false-PASS measurement (card 204).
- The stacked start (card 206) and its documentation.
- The weekly-review skill's pairing line, which waits for card 204's report and is changed by neither this card nor card 205.
- Rewording history: `README.md` line on the three-attempt limit describes a past run and stays.

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4M cache-inclusive tokens for one worker and verifier attempt: nine prose files and a grep test, the verifier reading the diff against the landed loop code.

## Dispatch envelope

Worker writes `state/envelopes/203-loop-policy-docs.json`. Verifier writes `state/verifiers/203-loop-policy-docs.json`. The worker cites the frozen test's output after the change and each regression in criterion 2, and lists for each edited surface the landed file or card it took each name from.

## Family-specific notes

None. The frozen test and the regressions need no network, no GUI and no write outside a temporary directory.

## Recovery log

- Fixer round 1, dispatched 2026-12-01T08:43:31Z on base 499c81d57b6a9f2762a6c3ffc8b2a679315e360b. Fixed from f563c5290caa0ac910ce4ebeefbf1a29829fbf08 (wip/203-loop-policy-docs-attempt-1) in 7d5b7fae843f5463b32c44a256c2e62f201ac02a. Stale recovery ceiling in a secondary summary of current policy: the main recovery paragraph was updated but the skills list in CLAUDE.md kept the old default.. Evidence in state/uat/203-loop-policy-docs/fix/1/evidence.md.
