# Stage card 209: Orchestration chats see live lessons as they are recorded

## Metadata

- **Authored:** 2026-12-01
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/209-orchestration-lessons
- **Proposal:** P-20261201-5bdb
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 1 December 2026: this batch runs on the OpenAI subscription in a separate clone of the repo while the Claude session is short, so this is a same-family pairing. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work. GPT-6.1 Sol verifies, because GPT-6.2 Sol verdicts ran 27 FAIL to 1 PASS in this repo (P-20261130-4abc). The cost is a verifier that shares the worker's blind spots; the compensating control is one Claude Opus review of the whole batch diff before the clone's dev is merged into the main checkout.
- **Open decisions:** none
- **Cold read:** Codex GPT-6.1 Sol, read-only, 1 December 2026. Folded in: a lookup failure or an empty result at session start leaves the delivered-lessons record unchanged (Delivery now says the record only grows); the existing duplicate rule applies to the JSON listing; the backlog case now pins the exact order of both deliveries; the failure case now checks no output and a preserved record. Criterion 3 needs no particular family.

## Surfacing concern

The live lesson lookup (card 188) reaches only the author, worker and verifier of a card, selected by the card's paths or capability tags. Orchestration chats never see it. They are the seat that hits harness-operation traps (wake-up caps, stale quota readings, lease length, gate flakes), and a lesson one chat records today waits for the weekly review before the next chat can act on it. On 1 December 2026 the routine wake-up cap starved emergence-lab's live run of progress wakes for over an hour (P-20261201-555f); nothing in the advice selectors could have warned the chat (P-20261201-5bdb).

The operator approved this on 1 December 2026 as the most important item of that week's review, and chose the design: one capability tag, delivered through the existing hook, new lessons only.

Only 6 of 270 ledger entries carry advice today and none is tagged for orchestration, so the learning-log skill must also tell chats to record such lessons, or the lookup stays empty.

## Objective

A lesson recorded with `--advice` and `--capability orchestration` reaches every live orchestration chat it applies to at that chat's next prompt or tool call, without waiting for a review, and stops appearing once its fix lands.

Definitions this card fixes, so no seat has to infer them:

- **Orchestration lesson.** A proposal with advice whose `capability` is exactly `orchestration`, chosen by the same rules as today's lookup: same-repo lessons, plus other repos' lessons recorded with `--share-advice`; rejected, merged-away and dismissed proposals and landed fixes (as the lookup defines them today) drop out. A path selector (`applies_to`) plays no part in this role.
- **Ranking.** The order the lookup already uses: same-repo first, then by the opening event's recorded time, newest first, then id ascending.
- **Delivery.** At `SessionStart` (any source), the first three lessons in ranking order are shown whether or not this chat was shown them before. At every later hook event the throttle already admits, the first three lessons in ranking order that this chat has not been shown (by id and advice text) are shown. Each lesson shown is added to the chat's record of delivered lessons; nothing is ever removed from it. Lessons beyond three wait for the next eligible event. When the lookup fails or returns no lessons (a malformed ledger reads as no lessons), nothing is shown and the record is left unchanged, at `SessionStart` as at any other event.
- **Duplicates.** The lookup's existing rule holds: of duplicate advice texts, the best-ranked eligible record is the one listed, in text and in JSON alike.
- **Repo for the lookup.** The Git top level of the hook's working directory, or the working directory itself outside Git.

## Inputs (read these in your own context)

- `scripts/proposals.sh` (`match_lessons`, `read_ledger`'s `matching_lessons`, `specificity`, `card_selectors`, `retired`, and the argument parser at the end of the Python block)
- `bin/autometta` (the `lessons` verb and its usage lines)
- `scripts/hooks/escalation-context.py` (`deliver`, `main`)
- `scripts/hooks/session-start-escalations.sh` (read only, for `--records` and `--lifecycle-repos`)
- `scripts/lib/session_context.py` (read only)
- `skills/autometta-learning-log/SKILL.md` ("How to write it")
- `docs/learning-log.md` ("Live lesson lookup")
- `scripts/live-lesson-lookup-contract-smoke.sh` (card 188's frozen contract, which must stay green)
- `scripts/orchestration-lessons-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/proposals.sh`: `match` accepts `--role orchestrator` with `REPO` and no `CARD`, and selects orchestration lessons as defined above. Passing a `CARD` with `orchestrator`, or omitting it with `author`, `worker` or `verifier`, is a usage error (exit 2). Text output keeps the existing heading, three-entry limit and 300-byte block. With `--json`, the orchestrator role lists every orchestration lesson in ranking order after the duplicate rule, without the three-entry or byte limit, each as `{id, advice}` with no evidence reference. The author, worker and verifier roles behave exactly as today. The header comment's usage lines name the new form.
2. `bin/autometta`: the `lessons` usage text, in the help listing and in the error message, names `autometta lessons match REPO --role orchestrator [--json]`.
3. `scripts/hooks/escalation-context.py`: `deliver` adds orchestration lessons to the same `additionalContext` it already prints, as defined under Delivery, for both families, using `proposals.sh match <repo> --role orchestrator --json` from its own checkout with a bounded timeout. The lesson lines follow the escalation and lifecycle lines, under their own one-line heading that says they are advice from the proposals ledger and evidence only. The hook prints nothing when there are no notices and no new lessons, never writes to stderr, and never fails a prompt or tool: any lookup failure (non-zero exit, malformed ledger, timeout) delivers no lessons and leaves the delivered-lessons record unchanged. The delivered-lessons record lives in the existing per-chat delivery state. The early returns (headless ancestor, sub-agent, fork, `AUTOMETTA_ESCALATION_HOOK=0`) and the 15-second tool-call throttle are unchanged.
4. `skills/autometta-learning-log/SKILL.md`: "How to write it" says when to add `--advice "<one line>" --capability orchestration`, namely when the next orchestration chat should do something differently straight away, that such advice reaches every live chat for the repo at its next prompt and every repo's chats with `--share-advice`, that the advice is the action to take rather than the story, and that it stops showing once the fix lands. One worked example command.
5. `docs/learning-log.md`: "Live lesson lookup" describes `--role orchestrator`, the selection, the JSON listing and the hook delivery (session start, new lessons only, three at a time).
6. `scripts/orchestration-lessons-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

## Constraints

Card 188's frozen contract (`scripts/live-lesson-lookup-contract-smoke.sh`) stays green and unedited: the author, worker and verifier roles' text and JSON outputs do not change. No evidence reference, change text or title reaches an orchestration chat, only the id and advice. No new ledger field, event or schema change: `orchestration` is an ordinary capability tag. The hook stays advisory: no exit status, stderr or blocking wait beyond the lookup's bounded timeout. Workers and verifiers never receive orchestration lessons through the hook (the headless guard is untouched). No wake-up is raised for a lesson. Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Paths in committed material are repo-relative.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/orchestration-lessons-contract-smoke.sh` and it exits 0. Baseline: red on 1 December 2026 at 5efa7dc, with ten of eleven cases failing for the card's reason (no `orchestrator` role; the hook shows no lessons; the skill and doc lines are absent) and `hook-quiet-and-safe` green on the base, holding what must not move. The test asserts, against a fixture subscriber registry, ledger and Git repository in a temporary directory, with the real `bin/autometta`, `scripts/proposals.sh` and `scripts/hooks/escalation-context.py` (the hook run through a wrapper that replaces only `session_context.headless_ancestor`, so it runs in any seat): (cli-selection) the orchestrator lookup returns the same-repo and the shared orchestration lessons, local first, and not a private other-repo one, another capability, a path-only lesson or a rejected one, and the text block stays within 300 bytes with no evidence reference; (cli-json-uncapped) `--json` lists all five of five lessons, newest first, while text shows at most three; (cli-usage) a CARD with `orchestrator` and no CARD with `worker` both exit 2, and the usage text names the role; (cli-retired) a lesson whose landing commit is the repo's HEAD drops out; (hook-session-start) the newest three of four lessons are shown at session start, without evidence; (hook-change-only) a shown lesson is not repeated, a newly recorded one appears at the next prompt, a new session and a `clear` show the newest again; (hook-backlog-paced) five new lessons arrive as exactly the newest three in ranking order at the first prompt, the remaining two at the second and nothing at the third; (hook-codex-family) a Codex chat receives them too; (hook-quiet-and-safe) no lesson and nothing pending prints nothing, a malformed ledger at a prompt and at session start prints nothing, exits 0 and writes no stderr, and once the ledger is restored a lesson shown before the breakage is not shown again; (hook-escalations-kept) lessons appear beside lifecycle notices, which keep their closing line; (docs-and-skill) the skill names `--capability orchestration` and the doc names `--role orchestrator`.
2. Both seats run the regressions and each exits 0, each with `AUTOMETTA_HOME="$(mktemp -d)"`: `bash scripts/live-lesson-lookup-contract-smoke.sh`, `bash scripts/proposals-smoke.sh`, `bash scripts/bounded-hook-history-smoke.sh`, `bash scripts/session-start-escalations-smoke.sh`, `bash scripts/lesson-receipts-panel-smoke.sh`, `bash scripts/verifier-clock-smoke.sh`, `bash scripts/verifier-clock-contract-smoke.sh`. Baseline: recorded under Contract test. `bash scripts/escalation-context-smoke.sh` cannot pass inside a headless dispatch (P-20261130-7734, approved for card A2): the worker does not run it, and the verifier runs it only if its seat has no `claude -p` or `codex exec` ancestor, reporting it as an environment gap otherwise.
3. Verifier judgement, from the verifier seat. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) With a temporary `AUTOMETTA_HOME` registering this checkout and a temporary ledger holding one same-repo lesson tagged `orchestration`, `bin/autometta lessons match <checkout> --role orchestrator` prints that lesson, and the same command with `--role worker` and a card in the checkout behaves as on the dispatch base. (b) Reading the diff: the hook's early returns and throttle are unchanged, the lesson lookup cannot raise out of `deliver`, and no evidence, change or title field is printed for an orchestration lesson. (c) The learning-log skill's new guidance and worked example agree with what the code does. (d) The diff edits no file outside Deliverables 1 to 6 and adds no em dash, banned word or absolute path. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/orchestration-lessons-contract-smoke.sh`
- **Assertions digest:** `sha256:9f6199a34ed6e0326b1ec0628df7d85506cee44983f804f951c788517d1cae71`
- **Oracle proof:** Eleven cases, each runnable alone with `bash scripts/orchestration-lessons-contract-smoke.sh <case>`. Red on 1 December 2026 at 5efa7dc for the card's reasons: the four lookup cases fail on `invalid choice: 'orchestrator'` or the missing usage line, the five hook cases that expect a lesson find none, and the skill and doc lines are absent; `hook-quiet-and-safe` is green on the base. A throwaway reference in a temporary copy of the tree (a role branch and a selector line in the `read_ledger` block, the usage lines, an `orchestration_lessons` helper of about thirty lines called from `deliver`, and one line each in the skill and the doc) passed all eleven cases in about 27 seconds. It was discarded and nothing from it is in the tree. The seven regressions of criterion 2 exited 0 on the base and against the reference on 1 December 2026, and `escalation-context-smoke.sh` did too from an interactive seat. `bash scripts/panel-receipts-contract-smoke.sh` (card 193's frozen contract, parked) is red on the base and against the reference for a reason unrelated to this card and is not a criterion.

## Out of scope

- Per-surface tags (`orchestration.wakeups` and the like), and choosing lessons by the kind of notice being delivered.
- Adding lessons to the wake-up digest in `scripts/lib/wakeups.py`; a wake-up resumes the chat through the same prompt hook.
- Letting a later event add advice to an existing proposal (P-20261117-c530), or backfilling advice onto existing proposals.
- Refreshing the Homebrew install or the installed hooks after landing; that is the operator's routine upgrade.
- Making `escalation-context-smoke.sh` pass in a headless seat (card A2, P-20261130-7734).

## Budget

- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 5M cache-inclusive tokens for one worker and verifier attempt: a parser branch and a selector change in one Python block, about forty lines in the hook, two prose paragraphs; the verifier runs a 30-second frozen test and seven regressions.

## Dispatch envelope

Worker writes `state/envelopes/209-orchestration-lessons.json`. Verifier writes `state/verifiers/209-orchestration-lessons.json`. The worker cites the frozen test red before the change and green after it, and each regression in criterion 2. The verifier cites the outputs of criterion 3 (a).

## Family-specific notes

The Codex worker runs under workspace-write with the network off. The frozen test uses only temporary directories and fixture Git repositories, runs the hook through a wrapper so the headless guard does not stop it, starts no agent and needs no network. It sleeps one second between some fixture records so their recorded times differ, so it takes about 30 seconds.
