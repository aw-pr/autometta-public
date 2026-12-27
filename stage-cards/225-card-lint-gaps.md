# Stage card 225: Card lint reports every missing input, agrees with queue admission and refuses a Spend basis the fix loop cannot parse

## Metadata

- **Authored:** 2026-12-03
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Original draft:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/225-card-lint-gaps
- **Proposal:** P-20261202-a243
- **Also closes:** P-20261201-1a77, P-20261201-a5c5, P-20261201-1876
- **Depends on:** 224-contract-gate-end-marker
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 3 December 2026 ("why dont we split model families like normal?"): cross-family pairing, Codex worker on the OpenAI subscription and Claude verifier, run from the autometta-batch clone. GPT-6.2 Sol is enough for this card because every rule it must encode is written out below as a table with the add-stage and reassessment line numbers beside it, so the worker translates a stated grammar and does not design one; it needs high effort for the number of rows. Claude Opus 5.5 verifies because this card changes harness scripts, where the run-design default is a premium Claude verifier: a cheap tier that games a harness smoke games every later run.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, read-only shared review on 3 December 2026.

## Surfacing concern

Three gaps in `scripts/card-lint.sh` and one in the template, each approved by the operator on 3 December 2026 ("okay ill take your recomendations card it up", weekly review cards B3 and B6).

**One missing input is reported, not all (P-20261202-a243, primary).** Strict lint reports only the first missing path of an Inputs section: the check is `next(...)` over the path tokens (`scripts/card-lint.sh`, the `inputs` block). On cat-herdr card 18 a missing file sat beside three real ones, lint passed, the cross-family cold read caught it as a MINOR, and the verifier failed criterion 3 on it alone: one FAIL, one fixer dispatch and an operator decision.

**Lint passes a card that queue admission refuses (P-20261201-1a77).** Card 223 passed strict lint with `Dispatch: serial`, `Depends on` and `Path claims`; `scripts/add-stage.sh` refused it ("refusing dependency card with Path claims and no explicit pipeline or stacked dispatch", lines 267 to 270 on dev 7ea624a). Removing the redundant Path claims passed both. Lint has no check of add-stage's metadata rules at all, so any of them can first be met at queue time.

**Lint passes a Spend basis the fix loop cannot read (P-20261201-a5c5).** Emergence-lab card 198 failed its first verdict on 1 December 2026 and the fix loop did not open: "reassessment refused: invalid Spend basis". `scripts/lib/reassessment.py` takes the first word of the Spend basis as a token figure; the card wrote prose. All 20 unlanded emergence-lab cards carried the same prose and all passed strict lint, so every failure fell back to a hand re-brief and an escalation. The operator had those cards fixed the same day; the lint and template change remained.

**The template does not say how to prove a new file (P-20261201-1876).** Emergence-lab card 179 failed criterion 4 after stacked replay staged its only new thumbnail: the check read the index, and the worker and verifier each established the right file and bytes by other means. Criteria that prove a new file should name its exact path and compare its content with the base, and should not depend on index staging unless staging is itself a deliverable.

The cards that parse card text (185, 187, 191) each failed three attempts because the grammar was unstated and each verdict found its next edge (P-20261126-6fbb). This card therefore states every rule the lint applies as a table below, and its frozen test asserts one case per row.

## Objective

Strict lint (a) reports every missing path in an Inputs section, (b) refuses a card that `scripts/add-stage.sh` would refuse for its Depends on, Gate, Dispatch or Path claims metadata, with the same message, and (c) refuses a Spend basis that `scripts/lib/reassessment.py` cannot parse; and the card template tells an author both the Spend basis rule and how to prove a new file.

All three checks produce findings like every other lint check: `card-lint: ERROR <card>: <check>: <message>` and exit 1 under `--strict`, `card-lint: WARN ...` and exit 0 without it, one entry per finding in the `findings` array of `--json`. Lines of the card are split on newline only (as `grep` splits them in `add-stage.sh`), not on the other separators Python's `splitlines` accepts.

### (a) Inputs: every missing path

The existing token rules stay exactly as they are; they are listed so the oracle asserts each. A token is a single-backtick inline code span inside the Inputs section (the first `## ` section whose heading starts with `Inputs`), outside fenced blocks.

| Row | Token form | Checked for existence? |
|---|---|---|
| I1 | After removing a trailing `:N` or `:N-M`, contains `/`, does not start with `/` or `~`, contains none of space, `*`, `<`, `>`, `$`, `(`, and ends with `/` or with a `.` extension | Yes: `<repo root>/<token>` must exist (`os.path.exists`) |
| I2 | No `/` in the token (`cat-herdr.1`, `README.md`) | No (unchanged; see Out of scope) |
| I3 | Starts with `/` or `~` | No |
| I4 | Contains space, `*`, `<`, `>`, `$` or `(` | No |
| I5 | Ends in neither `/` nor an extension (`bin/autometta`) | No |
| I6 | Inside a fenced block, or in a double-backtick span | No |
| I7 | The same missing token appears twice | One finding, at its first appearance |

For every I1 token that does not exist, in order of first appearance in the section, lint adds one finding `inputs: add the input '<token>' under the repository root or correct its path` (the message is unchanged). A card with one missing token reports one finding, with none reports none, as today.

### (b) Admission: the same refusals as `scripts/add-stage.sh`

Lint reads the whole card text, fences and comments included, because `add-stage.sh` greps the whole file. It evaluates the rows below in the order add-stage evaluates them and reports the first row that refuses as one finding, `admission: <message>`, where `<message>` is the add-stage message verbatim, with `<line>` the offending card line verbatim. A card no row refuses gets no `admission` finding. "Dispatch line" is the first line beginning `- **Dispatch`; "exactly serial" means the whole line equals `- **Dispatch:** serial` with no trailing character, and likewise for `pipeline` and `stacked`. Line numbers are in `scripts/add-stage.sh` on dev 7ea624a.

| Row | Rule (add-stage lines) | Message |
|---|---|---|
| A1 | No line begins `- **Gate`: no gate. | none |
| A2 | The first line beginning `- **Gate` reads `- **Gate:** queue-empty`, optionally followed by `.` and then optionally whitespace and text (26 to 27). | none |
| A3 | It reads `- **Gate:** stage-completed: <id>` with `<id>` matching `[0-9]{2,}[a-z]*-[a-z0-9-]+`, followed as in A2 (28 to 29). | none |
| A4 | Any other first Gate line (30 to 33). | `refusing unparseable Gate line: <line>` |
| A5 | No line begins `- **Path claims`: no claims (36 to 43). | none |
| A6 | The first line beginning `- **Path claims` does not match `- **Path claims:** ` followed by at least one character (44 to 47). | `refusing unparseable Path claims line: <line>` |
| A7 | After the label, split on commas; strip leading and trailing whitespace and then trailing slashes from each entry; any entry that is empty, starts with `/`, has a `.` or `..` path segment, contains `//`, or has a character outside `A-Za-z0-9._/-` (a backtick is outside it) (48 to 64). | `refusing unparseable Path claims line: <line>` |
| A8 | No line begins `- **Depends on:`: not a dependency card (70 to 74). | none |
| A9 | More than one line begins `- **Depends on:` (75 to 79). | `refusing duplicate Depends on metadata lines in <card>`, with `<card>` the card path as lint was given it |
| A10 | The line does not match `- **Depends on:** ` followed by at least one character (80 to 83). | `refusing unparseable Depends on line: <line>` |
| A11 | Any comma-separated entry, whitespace-trimmed, does not match `[0-9]{2,}[a-z]*-[a-z0-9-]+` (84 to 91). | `refusing unparseable Depends on line: <line>` |
| A12 | The entries contain a duplicate (92 to 97). | `refusing unparseable or duplicate Depends on line: <line>` |
| A13 | More than one line anywhere begins `- **Dispatch` (249 to 252). | `refusing card with more than one Dispatch line` |
| A14 | The Dispatch line is exactly stacked and the card has no Depends on (253 to 256). | `refusing card with "- **Dispatch:** stacked" and no Depends on` |
| A15 | Dependency card and a Gate line that A2 or A3 accepted (258 to 261). | `refusing dependency card with Gate metadata; Depends on replaces legacy gates` |
| A16 | Dependency card, Dispatch exactly pipeline, no Path claims (262 to 266). | `refusing dependency card with "- **Dispatch:** pipeline" and no Path claims` |
| A17 | Dependency card, Dispatch exactly pipeline with claims, or exactly stacked with or without claims. | none |
| A18 | Dependency card, Dispatch neither exactly pipeline nor exactly stacked, and Path claims present (267 to 270). | `refusing dependency card with Path claims and no explicit pipeline or stacked dispatch` |
| A19 | Dependency card, neither pipeline nor stacked, no Path claims, Dispatch not exactly serial: absent, or any other text (271 to 273). | `refusing dependency card without explicit serial, pipeline or stacked dispatch` |
| A20 | Dependency card, no Path claims, Dispatch exactly serial. | none |
| A21 | Not a dependency card, no Path claims, Dispatch not exactly serial (276 to 279). | `refusing card without a dispatch declaration: add "- **Path claims:** path/to/file" or "- **Dispatch:** serial"` |
| A22 | Not a dependency card, with Path claims whatever the Dispatch line; or with no claims and Dispatch exactly serial. | none |

Evaluation order is: A4, A6 and A7, A9 to A12, A13, A14, then A15 to A22 (the order of `extract_gate`, `extract_path_claims`, `extract_depends_on` and the Dispatch tests in `add-stage.sh`). The checks that need the queue are not mirrored: the dependency graph (line 117), the contract-test digest (159 to 177), worktree readiness, a stage already queued and the repository lock.

### (c) Spend basis: the figure the fix loop reads

Lint reads the card exactly as `loop_field(card, "Spend basis")` and `fix_loop_settings` in `scripts/lib/reassessment.py` do (lines 76 to 118): the whole card text, fences included; lines matching `^- \*\*Spend basis:\*\*[ \t]*(.*)$` multi-line; more than one is an error; the value is stripped, and if it starts and ends with a backtick the outer pair is removed; the first word (split on whitespace, with one surrounding backtick pair removed) goes to `token_figure`, which requires `[0-9]+(?:\.[0-9]+M|M)?` (ASCII digits) and, for an `M` figure, a whole number of tokens. The rule is implemented once: `reassessment.py` gains one function that returns the Spend basis in tokens or `None` when the card has no Spend basis line, raising the same `ValueError` text as today, `fix_loop_settings` calls it, and lint calls it. A raised error becomes one finding `spend-basis: <ValueError text>; begin Spend basis with a token figure such as 4M or 1.5M, then the reasoning`.

| Row | Spend basis value begins | Result | Tokens |
|---|---|---|---|
| S1 | `4M cache-inclusive tokens for one attempt` | accepted | 4,000,000 |
| S2 | `1.5M ...` | accepted | 1,500,000 |
| S3 | `0.0005M ...` | accepted | 500 |
| S4 | `4000000 tokens ...` (digits only) | accepted | 4,000,000 |
| S5 | `` `4M` for one attempt `` (first word in one backtick pair) | accepted | 4,000,000 |
| S6 | `` `4M cache-inclusive tokens` `` (whole value in one backtick pair) | accepted | 4,000,000 |
| S7 | `about 4M`, `~4M`, `up to 4M`, `One attempt is estimated at 4M` (first word is not a figure) | refused: `invalid Spend basis` | none |
| S8 | `4m`, `4MB`, `4M,`, `4M.`, `4_000M`, `4e6`, `-4M`, `1,000,000`, `.5M` (first word fails the figure pattern) | refused: `invalid Spend basis` | none |
| S9 | `0.0000005M ...` (not a whole number of tokens) | refused: `invalid Spend basis: fractional token` | none |
| S10 | an empty value | refused: `invalid Spend basis` | none |
| S11 | two lines beginning `- **Spend basis:**` anywhere in the card | refused: `duplicate Spend basis` | none |
| S12 | no `- **Spend basis:**` line | no finding (unchanged: cards before the budget block lack the line, and a Loop allowance can stand in for it) | none |

Row S4 shows a property worth knowing: a digits-only first word is read as a token count, so `4 M tokens` is read as 4 tokens. Lint accepts what the parser accepts and does not second-guess it; the template text in deliverable 3 steers authors to `4M`.

## Inputs (read these in your own context)

- `scripts/card-lint.sh` (`path_token`, `path_tokens`, `sections_from`, `section_with_prefix`, `metadata_value`, the `inputs` block of `lint_card`, the findings loop at the end)
- `scripts/add-stage.sh` (`extract_gate`, `extract_path_claims`, `extract_depends_on`, and the admission block from the line that sets `dispatch_line` to the `path_claims_state_json` assignment; read only, it is not changed)
- `scripts/lib/reassessment.py` (`require`, `field`, `loop_field`, `token_figure`, `fix_loop_settings`)
- `templates/stage-card.md` (the Budget section and the comments above Acceptance criteria)
- `docs/tick-loop.md` (the paragraph about `Loop allowance` and `Spend basis` near line 751)
- `scripts/card-lint-smoke.sh`, `scripts/card-check-contract-smoke.sh`, `scripts/card-template-fields-smoke.sh`, `scripts/card-template-smoke.sh`, `scripts/reassessment-smoke.sh` (existing regressions; read for fixture style only)
- `scripts/card-lint-gaps-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/card-lint.sh`: the `inputs` check reports every missing I1 token, once each, in order of first appearance; the new `admission` check, implementing rows A1 to A22 over the whole card text split on newline only; the new `spend-basis` check, calling the function of deliverable 2 through the path of `scripts/lib/reassessment.py` resolved from the script's own directory. No other check, message, category name or exit rule changes.
2. `scripts/lib/reassessment.py`: one function returning the Spend basis in tokens (or `None` when absent) with the behaviour of lines 106 to 113 today; `fix_loop_settings` calls it. No change to any other function or to any message.
3. `templates/stage-card.md`: (i) the Budget section says in a comment that Spend basis must begin with a token figure the fix loop parses (digits with an optional decimal point and a trailing `M`, such as `4M` or `1.5M`), followed by the reasoning, that a prose opening such as `About 4M` or `One attempt is` stops the loop opening, and that only one line may begin `- **Spend basis:**`; the placeholder on that line becomes `<<token figure first, such as 4M, then the reasoning>>`; (ii) the comment above Acceptance criteria says that a criterion proving a new file names its exact path and compares its content (a hash or a byte comparison) with the base, not index staging, because stacked replay stages files, unless staging is itself a deliverable, and that the check should record the status before and after replay. The template keeps exactly one line beginning `- **Spend basis:**` and no line beginning `- **Dispatch`, `- **Gate`, `- **Path claims` or `- **Depends on:` outside what it has today.
4. `scripts/card-lint-gaps-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

## Constraints

No new dependency; Python standard library only, and the lint stays one `python3 -I` program. The lint must keep running with no network and without a queue or state file: it reads the card, the repository tree and `scripts/lib/reassessment.py` only. Existing messages, check names, `--json` fields and exit codes are unchanged apart from the extra entries described. `scripts/add-stage.sh` is not edited: the agreement is proved by running it, not by sharing code (the two now state one rule set in two languages; the frozen test is what keeps them equal, and a shared helper is a follow-up). Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Paths in committed material are repo-relative.

## Checks

- red: bash scripts/card-lint-gaps-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh
- red: bash scripts/card-check-contract-smoke.sh
- green: bash scripts/card-template-fields-smoke.sh
- green: bash scripts/reassessment-smoke.sh

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/card-lint-gaps-contract-smoke.sh` and it exits 0. Baseline: red on the dispatch base (to be recorded at oracle authoring; expected: the multi-missing, every admission refusal row that the base lint passes, and the Spend basis refusals fail; the accepted rows and S12 green as controls). The test runs the real `scripts/card-lint.sh` (strict, plain and `--json`), the real `scripts/add-stage.sh` against a disposable subscriber with a state file and the real `scripts/lib/reassessment.py`, in temporary directories, and asserts one case per table row: (inputs) I1 to I7, each as a fixture Inputs section, and the count and order of findings for three missing tokens beside one present; (admission) A1 to A22, each as a fixture card, where for a refusing row lint's `admission` message equals the add-stage stderr line for the same card byte for byte and for every other row lint reports no `admission` finding and add-stage does not refuse at the metadata stage; (spend-basis) S1 to S12, each as a fixture card, where lint's verdict equals whether `fix_loop_settings` raises on the same text and an accepted row's token count equals the table; (template) the template carries the key terms of deliverable 3 (`token figure`, `4M`, `exact path`, `index staging`, `stacked replay`, `base`) and exactly one line beginning `- **Spend basis:**`. The list is the whole of this criterion.
2. Both seats run each listed regression offline and require exit 0: `bash scripts/card-lint-smoke.sh`, `bash scripts/card-check-contract-smoke.sh`, `bash scripts/card-template-fields-smoke.sh`, `bash scripts/card-template-smoke.sh`, `bash scripts/card-test-contract-smoke.sh`, `bash scripts/reassessment-smoke.sh`, `bash scripts/fix-loop-contract-smoke.sh`, `bash scripts/fix-loop-follow-ups-contract-smoke.sh`, `bash scripts/referee-contract-smoke.sh`, `bash scripts/tier-checks-contract-smoke.sh`, `bash scripts/shared-preflight-contract-smoke.sh`, `bash scripts/fixer-role-contract-smoke.sh`, `bash scripts/vendor-staleness-smoke.sh`. For each command, use a fresh temporary user home and controller directory, set `PHAT_CONTROLLER_HOME` to that directory, unset `AUTOMETTA_HOME`, and set `AUTOMETTA_CLAUDE_LIVE_READ=0` and `AUTOMETTA_CODEX_LIVE_READ=0`. Keep fixture temporary directories outside the checkout. Preparation baseline on `584e397` in the offline Codex workspace-write seat: eleven green. Two red: card-check-contract, case `11-prefixed`, accepted a prefixed digest; shared-preflight-contract, lint accepted Gate with Depends on. Repeat against the actual dispatch base after 224 lands. The prefixed digest is unchanged-from-base. The Gate/Depends on refusal is covered by A15.
3. Both seats run `scripts/card-lint.sh --strict stage-cards/225-card-lint-gaps.md stage-cards/226-card-test-replay.md` and require that neither card reports an `admission` or `spend-basis` finding (the `inputs` and `contract-test` findings for files that exist only after the stage lands are expected until then and are not judged). Baseline: green for both on the base, because both cards were written to the rules above.
4. Verifier judgement, from the Claude verifier seat. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) Reading the diff: the order of evaluation of the admission rows matches the order in the Objective, the Spend basis rule exists once (in `reassessment.py`) and `card-lint.sh` calls it rather than copying it, and `fix_loop_settings` still produces the same values and messages. (b) The `inputs` check changes only from first-missing to every-missing; no other token rule moved. (c) The template's two comment additions say what deliverable 3 says and no more, and the template still has one `- **Spend basis:**` line. (d) The worker's envelope lists, for information, which landed cards under `stage-cards/` newly report an `admission` or `spend-basis` finding; the verifier checks the list was produced with the command in the envelope and does not fail the stage on its content. (e) The diff edits no file outside Deliverables 1 to 4 and adds no em dash, banned word or absolute path. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

After the stage 228 amendment, the card 201 regression is red on this preparation base in a-pass and b-default: the old implementation still emits a ceiling of 10. Card 200 also changes to red for its a-own-limit and k-readers cases. Compare with the same base and require no additional regression.

## Contract test

- **Test file:** `scripts/card-lint-gaps-contract-smoke.sh`
- **Assertions digest:** `sha256:9189ed51194266d724cb330bdb264f98a1b9644e7f7d315b941fdb43d0dd6bf8`
- **Oracle proof:** Base `584e397` returned exit 1. I1 returned only the first of three missing paths. Strict, plain and JSON reproduced it. Admission refusals and invalid Spend basis rows also lacked findings, and the template lacked the required guidance. The admission and parser controls passed.

**Cold-read disposition.** The oracle now checks a vertical-tab boundary and fenced duplicate dispatch metadata. The admission comparison uses the real add-stage stderr. A15 controls the existing Gate/Depends on refusal gap.

## Out of scope

- Tokens with no `/` in an Inputs line, such as a root-level `cat-herdr.1` (row I2). The cat-herdr incident that raised P-20261202-a243 was such a file; catching it needs a rule that tells a root file from a word with a dot, which the operator has not decided.
- The second half of P-20261202-a243: warning when a Deliverable names a file that neither exists nor is described as created.
- Requiring a Spend basis line (S12), and refusing a digits-only first word below some size (the `4 M tokens` reading in S4).
- The queue-dependent admission checks listed under (b), and any change to `scripts/add-stage.sh`.
- Fixing any landed or pending card whose Spend basis or metadata the new checks refuse (card 202, which opens `about 16M`, is one); the envelope lists them and the operator decides.
- Pushing the changed template to subscribers: `templates/stage-card.md` is in the vendored set, so `autometta refresh-all-repos` is the operator's step after landing.

## Budget

- **Preparation allowance:** 10% of the combined one-attempt estimate, including the shared cold read.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 6M cache-inclusive tokens for one worker and verifier attempt: three checks in one Python heredoc (about 120 lines), one extracted function, two template comments; the verifier runs the frozen test, thirteen regressions and reads the diff against three tables.

## Dispatch envelope

Worker writes `state/envelopes/225-card-lint-gaps.json`. Verifier writes `state/verifiers/225-card-lint-gaps.json`. The worker cites the frozen test red before the change and green after it, each regression in criterion 2, the criterion 3 output, and the command and result list for criterion 4 (d). The verifier cites the line of the admission rule order and of the single Spend basis function it read.

## Family-specific notes

The Sol worker uses Codex workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`); the Claude verifier runs through `claude -p` outside the worker sandbox, and judges with the same offline commands. The frozen test runs offline without a GUI: temporary directories and fixture Git repositories only. It needs `yq` and `jq` on the path for `add-stage.sh`, as the existing queue smokes do.

## Retired contract test, 24 December 2026

Card 461 deleted `scripts/card-check-contract-smoke.sh` (Check 3 here) and `scripts/shared-preflight-contract-smoke.sh`. Criterion 2 names both. Both were red when this card landed, and the cards that own them never landed.
