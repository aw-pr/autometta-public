# Stage card 268: Lesson lookup reads the stock Inputs heading, and the ledger is written only in a checkout

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/268-lesson-lookup-and-ledger-guard
- **Proposal:** P-20261129-590e, P-20261117-e8be
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254: a Codex worker and a Claude verifier, cross-family. Two small, exact changes in one script plus one sentence in a skill, so medium worker effort and no frontier tier.
- **Open decisions:** 1. When the installed copy of `scripts/proposals.sh` is run directly while `AUTOMETTA_ROOT` (or `autometta_root:` in the controller config) names a checkout, should a write verb refuse, or write to that checkout's ledger instead? Recommended: refuse. Where writes go stays exactly as today and the launcher already runs the configured checkout's copy; the oracle's `root_override_refuses` case freezes refusal, and choosing redirect means re-freezing that case and a new digest.
- **Cold read:** GPT-6.2 Sol (Codex, read-only) on 11 December 2026, pooled with cards 262 to 271. Four material items: refuse or redirect is Open decision 1, left as it is; the panel baseline comparison is now spelt out in Constraints and criterion 2; whole-stage ledger evidence is assigned to criterion 2 (a `git diff` of `memory/proposals.jsonl` against the dispatch base); the refusal checks were tightened in the oracle (exit 1, one stderr line naming the ledger path, `autometta_root` and `PROPOSALS_LEDGER_PATH`, an empty override refused, a launcher override control). One minor item: the root-override table row now names direct `add` only.

## Surfacing concern

Two defects in `scripts/proposals.sh`.

Live lesson lookup is silently empty for most cards. `card_selectors` reads paths only from a section whose heading is exactly `Inputs` or `Deliverables` (the `section in ("Inputs", "Deliverables")` test). The stock template heads that section `## Inputs (read these in your own context)` (`templates/stage-card.md`), and 214 of the 264 cards in `stage-cards/` use it. So `proposals.sh match` (and `autometta lessons match`) ignores every input those cards declare, for the author, worker and verifier roles alike. On 29 November the Cat Herdr help card got no retry advice although a declared input matched a lesson; a copy with the heading changed to `## Inputs` returned it (P-20261129-590e). The frozen lookup contract (`scripts/live-lesson-lookup-contract-smoke.sh`, card 188) uses a plain `## Inputs` heading, which is why it never caught this. In the stock template only Inputs is decorated: `## Deliverables` and `## Constraints` are plain, and `Path claims` and `Capabilities` are metadata lines, which already match.

The ledger can be written where nobody reviews it. The write verbs append to `memory/proposals.jsonl` under the tree the script sits in (`repo_root`, from the script's own directory). Run through the Homebrew launcher on a host whose controller config names no checkout, that tree is the keg's `libexec`, which the next upgrade deletes; the keg on the proposer's host already held a stale 33-line ledger (P-20261117-e8be). Nothing stops the write.

## Objective

`proposals.sh match` reads paths listed under the stock template's Inputs heading for every card role, and a write verb refuses, without touching the ledger, when the tree it would write is not a git checkout and `PROPOSALS_LEDGER_PATH` is not set.

## Inputs (read these in your own context)

- `scripts/proposals.sh` (`card_selectors`; the `ledger_path` lines; `append_line`; the verb dispatch at the end)
- `scripts/resolve-root.sh` (`autometta_root_is_checkout`, which already answers "is this the top level of a work tree")
- `bin/autometta` (`run_script`, the `proposals` and `lessons` commands)
- `templates/stage-card.md` (the Inputs heading)
- `skills/autometta-learning-log/SKILL.md` (the "Which ledger." bullet)
- `scripts/live-lesson-lookup-contract-smoke.sh` and `scripts/proposals-smoke.sh` (existing coverage; read only)
- `scripts/lesson-lookup-and-ledger-guard-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `scripts/proposals.sh`, `card_selectors`: work out the section name from a heading by the rule in the table below, then compare it with `Inputs`, `Deliverables`, `Path claims` and `Capabilities` exactly as today.
2. `scripts/proposals.sh`, write verbs: before `add`, `approve`, `reject`, `merge`, `card`, `land` or `dismiss` writes anything (the `memory/` directory, the lock or the ledger), refuse when `PROPOSALS_LEDGER_PATH` is empty or unset and `repo_root` is not a checkout by `autometta_root_is_checkout`. Refusal is exit 1 with one stderr line, through the existing `die`, that names the ledger path and both ways out: `autometta_root:` in the controller config, or `PROPOSALS_LEDGER_PATH`. Update the header comment that describes `$PROPOSALS_LEDGER_PATH` to say this.
3. `skills/autometta-learning-log/SKILL.md`, the "Which ledger." bullet: replace the sentence saying the Homebrew copy writes into its own `libexec` with one saying it refuses to write. Keep the `grep '^autometta_root:'` check.

### Which headings name a section

The section name is the heading text, trimmed, with one trailing group of whitespace, `(`, text without parentheses and `)` removed. Matching is case-sensitive, at any heading level from `#` to `######`, as today.

| Heading | Section read by `match`? | Covered by |
| --- | --- | --- |
| `## Inputs` | Yes, as today | `plain_heading_control` (green on base) |
| `## Inputs (read these in your own context)`, the stock template's | Yes, for `--role author`, `worker` and `verifier` | `stock_heading` |
| The Inputs heading as it stands in `templates/stage-card.md` | Yes | `stock_heading` |
| `## Deliverables (every file here changes)` | Yes | `decorated_deliverables` |
| `## Path claims (...)` or `## Capabilities (...)` as section headings | Yes, by the same rule | Verifier reads the code |
| Any other heading, decorated or not, such as `## Out of scope (do not read)` | No, as today | `other_sections_ignored` (green on base) |
| A name followed by other words, such as `## Inputs and outputs` | No | Verifier reads the code |
| `- **Path claims:**` and `- **Capabilities:**` metadata lines | Unchanged | Existing contracts |

### Which verbs the guard covers

"Not a checkout" means `autometta_root_is_checkout "$repo_root"` fails: the tree is not the top level of a git work tree. A linked worktree is a checkout. A tree nested inside another repository, as a Homebrew keg sits inside the Homebrew prefix, is not.

| Verb | `PROPOSALS_LEDGER_PATH` unset, tree not a checkout | Covered by |
| --- | --- | --- |
| `add`, `approve`, `reject`, `merge`, `card`, `land`, `dismiss` | Refused, nothing written under `memory/` | `keg_refuses_writes`, each verb, plus `autometta proposals add` through the keg's launcher |
| `add` run directly from the keg's `scripts/`, with `AUTOMETTA_ROOT` naming a checkout (the launcher runs that checkout's copy instead) | Refused; neither ledger changes (Open decision 1) | `root_override_refuses` |
| `list`, `show`, `lint`, `unlifted`, `match` (every role) | Unchanged: they work anywhere and never refuse | `reads_anywhere` (green on base) |
| Any verb with `PROPOSALS_LEDGER_PATH` set | Unchanged: no check | `keg_refuses_writes` controls |
| Any verb in a checkout or linked worktree | Unchanged | `checkout_writes` (green on base) |

## Constraints

Path claims: `scripts/proposals.sh`, `skills/autometta-learning-log/SKILL.md`.

- `match` must never start failing: the tick and `spawn-worker.sh`, `spawn-verifier.sh` and `spawn-verifier-panel.sh` call it at dispatch time from whatever tree is installed. The guard must not run for `match` or any other read verb, and must not run before the verb is known.
- Do not change where any verb reads or writes. Write verbs keep `repo_root/memory/proposals.jsonl`; `match` keeps the resolved root's ledger. `PROPOSALS_LEDGER_PATH` keeps overriding both.
- Do not edit `scripts/resolve-root.sh`: `autometta_root_is_checkout` already makes the check, including the nested-repository case. Reuse it rather than writing another test; `git rev-parse --is-inside-work-tree` and a `-d .git` test both give the wrong answer (the first passes inside the Homebrew prefix, the second fails in a linked worktree).
- Do not edit any frozen block. `scripts/live-lesson-lookup-contract-smoke.sh` keeps its plain `## Inputs` fixture; the stock heading is covered by this card's oracle instead. Every smoke that drives `proposals.sh` write verbs sets `PROPOSALS_LEDGER_PATH` to a temporary file (`proposals-smoke.sh`, `live-lesson-lookup-contract-smoke.sh`, `orchestration-lessons-contract-smoke.sh`, `panel-receipts-contract-smoke.sh`, `lesson-receipts-panel-smoke.sh`, `verifier-clock-contract-smoke.sh`, `verifier-clock-smoke.sh`), so none meets the guard.
- No fixture, rehearsal or check may write `memory/proposals.jsonl` in the run worktree; the oracle's `live_ledger_untouched` case checks one run of the oracle, and criterion 2 checks the whole stage.
- Baseline: fourteen frozen contracts were red on 8 December and are excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). `panel-receipts-contract-smoke.sh` is one of them and drives `proposals.sh`; its first failure must not change. On the base it is "FAIL: 193: before consumption, want exposures for members 1 (Sonnet) and 2 (Codex) only:" followed by JSON naming a lesson id the fixture mints in its own temporary ledger, so the id differs on every run; unchanged means the same assertion text up to that colon.
- British English, no em dashes, none of the repo's banned words.

## Checks

- red: bash scripts/lesson-lookup-and-ledger-guard-contract-smoke.sh
- green: bash scripts/proposals-smoke.sh
- green: bash scripts/live-lesson-lookup-contract-smoke.sh
- green: bash scripts/orchestration-lessons-contract-smoke.sh
- green: bash scripts/lesson-receipts-panel-smoke.sh
- green: bash scripts/verifier-clock-contract-smoke.sh
- green: bash scripts/verifier-clock-smoke.sh
- green: bash scripts/lesson-outcomes-contract-smoke.sh
- green: bash scripts/lesson-receipts-core-contract-smoke.sh
- green: bash scripts/lesson-receipts-smoke.sh
- green: bash scripts/verifier-tick-wake-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's ten cases are the whole of its coverage.
   - `plain_heading_control`: a plain `## Inputs` card still matches the fixture lesson.
   - `stock_heading`: a card whose only path sits under `## Inputs (read these in your own context)` matches for `--role author`, `worker` and `verifier` in JSON, and in the worker's text block; so does a card using the template's own Inputs heading.
   - `decorated_deliverables`: a path under `## Deliverables (every file here changes)` matches.
   - `other_sections_ignored`: a path under `## Out of scope (do not read)` does not.
   - `keg_refuses_writes`: from a copy of the scripts nested in a git repository, each of the seven write verbs, `autometta proposals add` through that copy's launcher, and `add` with `PROPOSALS_LEDGER_PATH` set but empty, exits 1 with one stderr line naming the ledger path, `autometta_root` and `PROPOSALS_LEDGER_PATH`, and leaves the copy's `memory/` byte-identical; the same seven commands and the launcher's `add` with `PROPOSALS_LEDGER_PATH` set each append one line.
   - `root_override_refuses`: the same holds with `AUTOMETTA_ROOT` naming a checkout, and that checkout gets no ledger.
   - `checkout_writes`: `add` and `approve` still write in a checkout, and `add` in a linked worktree.
   - `reads_anywhere`: from the nested copy, `list`, `show`, `lint`, `unlifted` and `match` for every role exit 0, `match` returns the copy's lesson, and `memory/` is unchanged.
   - `skill_text`: the learning-log skill's "Which ledger." bullet says the writer refuses and no longer says it writes into its own `libexec`.
   - `live_ledger_untouched`: the run worktree's `memory/proposals.jsonl` is unchanged by the run.
2. The independent verifier confirms from the diff against the recorded dispatch base that only the two claimed files changed, that the guard runs only on the seven write verbs and before anything is created under `memory/`, and that the two "Verifier reads the code" rows of the heading table hold. It confirms `git diff --stat <dispatch base> -- memory/proposals.jsonl` is empty at the candidate. It runs `bash scripts/panel-receipts-contract-smoke.sh` and confirms its first failure is unchanged from base as Constraints defines it. These are the complete cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/lesson-lookup-and-ledger-guard-contract-smoke.sh`
- **Assertions digest:** `sha256:39a29691b526fd52a1a4b8cd2e5a64ed3765bf6eeb76ae09042e9590c392c1d1`
- **Oracle proof:** On dev `08131bb`, with `AUTOMETTA_HOME` exported to a temporary directory, the full file exits 1 at "stock_heading: --role author --json under '## Inputs (read these in your own context)': got [<empty>]". Each case run alone: `stock_heading` fails for all three roles, the text block and the template's own heading; `decorated_deliverables` at "a decorated Deliverables heading does not match: got [<empty>]"; `keg_refuses_writes` at "proposals.sh add exited 0 and wrote outside a checkout" (with the cases made non-fatal, every one of the seven verbs and the launcher's `add` exited 0 and changed the keg ledger; `merge` was also confirmed alone on a fresh keg); `root_override_refuses` at "proposals.sh add with AUTOMETTA_ROOT at a checkout exited 0 and wrote outside a checkout"; `skill_text` at "the 'Which ledger.' bullet still says the Homebrew copy writes into its own libexec". `plain_heading_control`, `other_sections_ignored`, `checkout_writes`, `reads_anywhere` and `live_ledger_untouched` pass on the base, as regression guards should. Positive control: in a scratch worktree of `08131bb` outside the repo, a stand-in of about a dozen lines (strip one trailing parenthetical from the heading; refuse the seven write verbs through `autometta_root_is_checkout` and `die`; one sentence in the skill) passes all ten cases, and every Check is green with it. Mutants of the stand-in: a `git rev-parse --is-inside-work-tree` guard fails `keg_refuses_writes`; a guard on the resolved root fails `root_override_refuses`; a guard before verb dispatch fails `reads_anywhere`; a `-d .git` guard fails `checkout_writes` at the linked worktree; accepting only the literal stock heading fails `decorated_deliverables`; after the cold read tightened the refusal checks (old digest `sha256:111d14bc4274752b87c4180288c2bf9055dd47830a2e3d5f01d47b3c0c9611aa`), a guard that treats a set-but-empty `PROPOSALS_LEDGER_PATH` as an override, a refusal through `usage_error` (exit 2) and a message without the `autometta_root` hint each fail `keg_refuses_writes`, and the base reds above were re-observed on the new digest. The base worktree's `memory/proposals.jsonl` had the same checksum before and after every run.

## Out of scope

Changing where the ledger lives, or making write verbs follow `AUTOMETTA_ROOT` or the controller config. A `Path claims:` paragraph under `## Constraints` without the `- **...:**` metadata form (several cards in this batch family write one; `match` has never read it). Editing `scripts/live-lesson-lookup-contract-smoke.sh`. The `panel-receipts-contract-smoke.sh` red.

## Budget

- **Preparation allowance:** none set. The preparation checkpoint was removed on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 40 minutes
- **Verifier wall-clock:** 35 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and use temporary directories; the oracle takes about 6 seconds. The oracle copies `scripts/`, `schemas/` and `bin/` into a temporary directory nested in a throwaway git repository to stand in for a Homebrew keg, and into a second throwaway repository to stand in for a checkout. It needs `git`, `jq` and `python3`, which every seat has.
