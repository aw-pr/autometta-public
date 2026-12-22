# Stage card 373: The oracle skill covers browser, timed and reference-build cases

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/373-oracle-browser-timing-and-ports
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261117-1d0f
- **Also closes:** P-20261113-8b8f, P-20261124-1453, P-20261219-5460, P-20261124-83fa, P-20261124-8f85, P-20261124-f642, P-20261214-1c7a, P-20261214-2bf7, P-20261220-1086, P-20261219-f0ab, P-20261220-8d9e (already merged into P-20261219-f0ab), P-20261219-6e84, P-20261220-ab19, P-20261221-0ecf, P-20261221-4f70, P-20261221-5428, P-20261221-c871 (recurrence half only)
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 372-oracle-fixture-controls
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 handles bounded prose edits against a frozen test. Opus 5.6 reads the diff from the other family for meaning the test cannot measure. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** pending, parent
- **Scope:** skills/autometta-oracle/SKILL.md, docs/lessons.md, scripts/oracle-browser-timing-and-ports-contract-smoke.sh

## Surfacing concern

Eighteen proposals come from subscribers whose oracles drive a browser, read time or take values from a reference build. Most cost an attempt, a re-freeze or hours of preparation; a few were caught before queueing. Three examples: card 168 in emergence-lab looped three loads over one page and two of them never reloaded; card 212 there failed a verified candidate because its criterion wanted a passing timed run from both seats on a busy host; and card 219 there spent about two hours on open re-reviews of its reference.

At the base the oracle skill covers none of this. These rules apply only to some cards, so they go in three short sections that step 4 of the Procedure links to, not in the list every author reads.

## Objective

An author freezing a browser, timed or reference-build case is sent from step 4 to a short section holding the rules for that kind of case.

## Inputs (read these in your own context)

- `skills/autometta-oracle/SKILL.md`
- `docs/lessons.md`: the last two sections, for the shape of an entry.
- `scripts/oracle-browser-timing-and-ports-contract-smoke.sh`: the frozen test. Read it, do not edit it.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `skills/autometta-oracle/SKILL.md`: three level-2 sections headed exactly `Browser cases`, `Timed cases` and `Reference builds`, between the Procedure and "When a verifier disputes the test", holding the rules in the table. Step 4 links to each with an ordinary Markdown anchor and says which kind of case it is for.
2. `docs/lessons.md`: one entry at the end of the file, under a level-2 heading that contains `Shared-host` and does not call it a headless gotcha, because `CLAUDE.md`, `README.md` and `docs/dispatch-contract.md` count those. One paragraph gives the incident. On 2026-12-20, preparing emergence-lab card 215, every frame-time reading from 15:22Z to 17:31Z was about 1.9 times slow. The quiet check read the load and other headless browsers, and a local training run on the same GPU showed in neither. The operator found it by pausing that run. Words: `2026-12-20`, `1.9`, `training`, `load`. Another paragraph gives the rule and points at the oracle skill's section. Words: `before`, `GPU`, `name`, `Timed cases`.

`scripts/oracle-browser-timing-and-ports-contract-smoke.sh` is in Scope only so that it lands with the card.

Each rule is one list item or one paragraph, one to three sentences long. The test looks for the words in the last column inside that one item, ignoring case, line breaks, backticks and bold. A slash separates alternatives. Phrase the rest freely.

| Row | Proposal | Place | What the rule says | Words the test looks for |
|---|---|---|---|---|
| 1 | P-20261117-1d0f | Browser cases | Register listeners and response waits before the navigation, reload or click that triggers the event. One registered afterwards can miss hydration. | `listener`, `wait`, `before`, `navigation`/`reload`/`click`, `trigger` |
| 2 | P-20261113-8b8f | Browser cases | Playwright's `goto` to the current URL with only a fragment does not load a new document. Go through `about:blank` or call `page.reload()`, and check that every load of a multi-load case started afresh. | `goto`, `fragment`, `no`/`not`/`never`, `about:blank`/`page.reload`, `every load`/`each load` |
| 3 | P-20261124-1453 | Browser cases | New UI can capture a first-match selector. Grep the frozen specs for one on each class the card reuses, and pin the new element's document order on the card. | `first-match`, `querySelector`, `grep`, `frozen`, `class`, `order` |
| 4 | P-20261219-5460 | Browser cases | Playwright CSS locators cross open shadow roots. Read a count after the component mounts, and use `:visible` when a hidden duplicate is intended. | `shadow`, `count`, `after`, `mount`, `:visible` |
| 5 | P-20261124-83fa | Browser cases | Computed style is not rendered output: WebKit reports a CSS filter on an SVG element without drawing it. Judge colour and visibility from screenshot pixels in WebKit as well as Chromium, counting only lit, coloured pixels. To isolate an element hide its siblings one by one and keep its ancestors. | `computed style`, `not`, `pixels`, `WebKit`, `Chromium`, `lit`, `siblings`, `ancestors` |
| 6 | P-20261124-8f85 | Browser cases | When the card says a layout stays steady, sample the main figure's document position across every changing state at each tested width. | `layout`, `steady`/`stable`/`jump`, `position`, `state`, `width` |
| 7 | P-20261124-f642 | Browser cases | Round a value passed to `fill()` on a range input to the input's step. Playwright refuses one the browser would change. | `fill(`, `range`, `round`, `step` |
| 8 | P-20261214-1c7a | Browser cases | Start a keyboard case from its own fresh starting point before any trial click, because a click moves the sequential focus position. Use real Tab and Enter, and add controls that reject skipped and invisible focus. | `keyboard`, `before`, `click`, `Tab`, `Enter`, `skipped`, `invisible` |
| 9 | P-20261214-2bf7 | Browser cases | Run a no-JavaScript pointer case in a fresh page with fixed banners still present. Scroll the target to a reachable position and fail if it cannot be clicked. Never force the click or hide the banner. | `no-JavaScript`/`no-JS`/`JavaScript disabled`/`JavaScript off`, `banner`, `scroll`, `never`/`not` earlier in the same sentence as `forc`, `hid` |
| 10 | P-20261220-1086 | Browser cases | Before freezing an exact hash of a GPU-rendered frame, read it over at least ten cold loads with other GPU work running. If any load misses, freeze a pass on any of three loads or a tolerance. Record the loads read. | `hash`, `GPU`, `ten`, `cold loads`, `before`, `any of three`, `tolerance`, `record` |
| 11 | P-20261219-f0ab | Timed cases | Three rules. (a) Compare against the base timed in the same run. An absolute literal holds only on the host state it was measured in; if one is unavoidable, measure it at seat priority. (b) A fixed wait before reading changing state is a timing literal too, so wait for the state. (c) When a passing reference exists, run the whole browser contract on it once at seat priority before freezing. | (a) `base`, `same run`, `absolute`/`literal`, `seat priority`, `taskpolicy -c utility`. (b) `fixed wait`, `state`, `timing literal`. (c) `passing reference`, `browser contract`, `seat priority`, `before` |
| 12 | P-20261220-8d9e | Timed cases | Put a five-minute idle wait before every timed suite, the first included, and do not leave a timed case until the end of a long GPU suite. | `five-minute`, `idle`, `before every`/`before each`, `first` |
| 13 | P-20261219-6e84 | Timed cases | The independent verifier's run decides a timed criterion. The worker records its readings as evidence. A card never requires both seats to pass it. | `verifier`, `decide`, `worker`, `readings`, `never`/`not`, `both`/`each` |
| 14 | P-20261220-ab19 | Timed cases, and a new lesson | Before each timed read, list and name the processes using the GPU, a local training run included, beside the load and other headless browsers. Cite `docs/lessons.md`. The lesson is described below. | `before`, `GPU`, `process`, `training`, `name`, `docs/lessons.md` |
| 15 | P-20261221-0ecf | Reference builds | A worktree is read-only while it is served for literals. Mutation and bite checks run in a scratch copy. | `worktree`, `read-only`, `served`, `mutation`/`bite`, `scratch copy` |
| 16 | P-20261221-4f70 | Reference builds | Before drafting, compare every counter the test pins with the base at every tier it covers. Explain each one that moves; an unexplained move is a defect. | `before drafting`, `counter`, `base`, `every tier`/`each tier`, `unexplained` |
| 17 | P-20261221-5428 | Reference builds | Get one cross-family read of a non-trivial reference diff before freezing. Measure whether each finding is reachable in the shipped configurations, fix those that are, and record the rest on the card as accepted limits with the measured incidence. Scope any second read to the named fixes. | `cross-family`, `before`, `reachable`, `shipped`, `accepted limits`, `incidence`, `named fixes` |
| 18 | P-20261221-5428 (second part), P-20261221-c871 (recurrence) | Reference builds | Agreement with the reference does not make a value right. Check a region measure against the underlying maths, and match a solution against an independently continued one, since any exact solution can be the wrong branch. | `region`, `maths`, `independently continued`, `any exact solution` |

## Constraints

- Wording only, in the two files.
- Do not make a passing reference a general requirement. A rule that needs one says "when a passing reference exists".
- Change nothing in the Procedure except the links in step 4. Leave the rules card 372 added as they are. In `docs/lessons.md`, only append.
- Keep the added text under 1,000 words over both files.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust. No home directory path.

## Checks

- red: bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh
- red/green after 372-oracle-fixture-controls: bash scripts/oracle-fixture-controls-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/card-time-check-updates-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh docs-and-skills

## Acceptance criteria

The verifier checks each criterion. Failure of any criterion is a failure of the stage. The rows and the two deliverables are the whole of what is judged.

1. P-20261117-1d0f. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh observer_first` and observe exit 0. The verifier reads the rule and confirms that it says what row 1 asks.
2. P-20261113-8b8f. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh fragment_reload` and observe exit 0. The verifier reads the rule and confirms that it says what row 2 asks.
3. P-20261124-1453. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh first_match` and observe exit 0. The verifier reads the rule and confirms that it says what row 3 asks.
4. P-20261219-5460. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh shadow_roots` and observe exit 0. The verifier reads the rule and confirms that it says what row 4 asks.
5. P-20261124-83fa. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh rendered_pixels` and observe exit 0. The verifier reads the rule and confirms that it says what row 5 asks.
6. P-20261124-8f85. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh layout_position` and observe exit 0. The verifier reads the rule and confirms that it says what row 6 asks.
7. P-20261124-f642. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh range_fill` and observe exit 0. The verifier reads the rule and confirms that it says what row 7 asks.
8. P-20261214-1c7a. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh keyboard_start` and observe exit 0. The verifier reads the rule and confirms that it says what row 8 asks.
9. P-20261214-2bf7. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh no_js_pointer` and observe exit 0. The verifier reads the rule and confirms that it says what row 9 asks.
10. P-20261220-1086. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh gpu_hash` and observe exit 0. The verifier reads the rule and confirms that it says what row 10 asks.
11. P-20261219-f0ab. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh same_run_base` and observe exit 0. The verifier reads the rule and confirms that it says what row 11 asks.
12. P-20261220-8d9e. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh idle_wait` and observe exit 0. The verifier reads the rule and confirms that it says what row 12 asks.
13. P-20261219-6e84. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh verifier_decides` and observe exit 0. The verifier reads the rule and confirms that it says what row 13 asks.
14. P-20261220-ab19. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh gpu_holders` and observe exit 0. The verifier reads the rule and confirms that it says what row 14 asks.
15. P-20261221-0ecf. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh served_worktree` and observe exit 0. The verifier reads the rule and confirms that it says what row 15 asks.
16. P-20261221-4f70. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh every_tier` and observe exit 0. The verifier reads the rule and confirms that it says what row 16 asks.
17. P-20261221-5428. Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh bounded_review` and observe exit 0. The verifier reads the rule and confirms that it says what row 17 asks.
18. P-20261221-5428 (second part), P-20261221-c871 (recurrence). Both seats run `bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh independent_value` and observe exit 0. The verifier reads the rule and confirms that it says what row 18 asks.
19. Both seats run every Check and observe exit 0 on the candidate. The `sections_linked` case proves that step 4 links to all three sections.
20. The verifier runs `git diff <dispatch-base-sha> -- skills/autometta-oracle/SKILL.md docs/lessons.md` with the recorded SHA. It confirms that the Procedure changed only by the links in step 4, that `docs/lessons.md` only gained text at its end, that the lesson matches deliverable 2, that no rule requires a passing reference in general, that no two rules in the skill now contradict each other, and that added words (`+` lines, by `wc -w`) are under 1,000. It rejects any change outside Scope.

## Contract test

- **Test file:** `scripts/oracle-browser-timing-and-ports-contract-smoke.sh`
- **Assertions digest:** `sha256:d13a94d46332ed3fd5fb16baf78a3e7074c59dd12dfdc7a541f3d035bdfe3c21`
- **Oracle proof:** At `bd5202ad` the smoke exits 1. First failure: `sections_linked: 0 sections have a heading matching '^browser cases$', want 1`. All nineteen cases are red there because the three sections do not exist.
- **Residual risk:** The test finds the required words in one item of the right section. It does not judge meaning, so criteria 1 to 18 give that to the verifier. The browser rules rest on the subscribers' own evidence and were not reproduced here.
- **Preparation receipt:** Harness card. Seat check: every Check is a text read in Python or grep, with no process table, network or GUI. Claims closure: four existing smokes read this skill and one reads `docs/lessons.md`, and none pins a passage this card changes. A scratch stand-in on top of card 372's stand-in (neither committed) passed both smokes, and each of 40 mutants of it, one rule deleted or moved to the end of the file at a time, failed only the case for that rule. Two lesson mutants, the entry removed and the entry numbered as a gotcha, failed `gpu_holders`. `scripts/limit-refusal-keeps-work-smoke.sh`, which reads `docs/lessons.md`, and `scripts/preparation-trial-contract-smoke.sh` exit 0 on the base and on the stand-in. The second is not a Check because card 374 ends the trial it tests. The parent records the cold read and usage.

## Out of scope

Opening a reference build's frames before queueing a look criterion (P-20261221-c871, the card-review half) and the quiet serial pass for timing figures (P-20261219-7439): both belong to other skills. A tick gate for timing seats. Any change to card 372's rules.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair. Wording cards 232, 246, 333 and 337 recorded 0.9M to 2.1M for theirs. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit status and the last output line. Colours describe the base; every Check must exit 0 on the candidate. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, skipped criteria, an altered frozen block or a change outside the listed files fails acceptance. Record unrelated findings in `additional_findings`.

## Family-specific notes

None.
