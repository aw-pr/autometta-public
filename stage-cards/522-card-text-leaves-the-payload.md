# Stage card 522: Card text leaves the dashboard payload and is read when a card is opened

## Metadata

- **Authored:** 2027-01-01
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/522-card-text-leaves-the-payload
- **Source:** Operator, 1 January 2027, after a review of the dashboard pages found `data.json` at 46 MB because every card's text travels in it: "okay card them and run it /yolo". Asked how the old Dashboard should keep its card view once the text is out, the operator chose "fetch text on demand".
- **Preparation:** standard
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** scripts/attach-card-text.py, scripts/aggregate-dashboard.sh, dashboard/dashboard.js, scripts/dashboard-unqueued-smoke.sh, docs/dashboard.md, scripts/card-text-split-contract-smoke.sh
- **Pairing rationale:** A bounded change to one Python script, one call in the aggregator and two functions in the page, with an exact frozen test, so a coding-tier Codex worker at medium effort, while Codex has most of its week unspent. Claude verifies across families, outside the sandbox. Opus rather than a cheaper tier because criterion 10 is a reading of when the page fetches, which the frozen test cannot see.
- **Open decisions:** none

## Surfacing concern

`scripts/attach-card-text.py` copies the text of every stage card, queued or not, into the dashboard payload. On this host that is about 2,900 cards and `data.json` is 46 MB. The old Dashboard reads the whole file every five seconds, the other pages every thirty, and a rebuild takes about half a minute. The text is only read when somebody opens one card.

The text was put in the payload on purpose: a page opened from a `file://` address cannot fetch a sibling file. A script element can still load one, which is how the pages already read `data.js`. So the text moves beside the payload, one pair of files per repo, and the page reads a repo's file the first time one of its cards is open.

The page also reads each card's declared thinking effort out of the text, for every row. That figure now travels in the payload as two short fields.

## Objective

After `scripts/aggregate-dashboard.sh` runs, `data.json` and `data.js` carry no card text, each card row carries `worker_effort` and `verifier_effort`, a `cards` folder beside them holds the text per repo, and the old Dashboard shows a card's text when its row is opened.

## Inputs (read these in your own context)

- `scripts/card-text-split-contract-smoke.sh` (frozen). Read it first: its fixtures and cases are the specification.
- `scripts/attach-card-text.py`: the whole file, 86 lines.
- `scripts/aggregate-dashboard.sh`: only the last 20 lines, where `attach-card-text.py` is called and the comment above the call.
- `dashboard/dashboard.js`: only `roleEffortLabel`, `bindExpanders`, the line that builds `<pre class="card-text">`, and `loadViaFetch` and `loadViaScript` for how the page already reads a sibling file each way. Find them with grep. The file is 2,000 lines and the rest is not needed.
- `scripts/dashboard-unqueued-smoke.sh`: only the two assertions named in deliverable 4.
- `docs/dashboard.md`: the list of generated files under "Regeneration model" and the `card_text` mentions.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/attach-card-text.py` takes an optional first argument `--split`. Without it the script behaves exactly as it does today.
   With `--split DATA_JSON DATA_JS`:
   - No row gains `card_text`.
   - Every row with a `card`, in `stages` and in `unqueued_cards`, gains `worker_effort` and `verifier_effort`, read from the card text as `roleEffortLabel` reads it today: the word after `- **Worker effort:**` or `- **Verifier effort:**` when it is one of `low`, `medium`, `high`, `xhigh` or `max`; otherwise `"default"`; but `null` when the card could not be read, and `null` when the 400-line cap cut the card and no valid declaration is in the lines kept. A row without a `card` gains neither field.
   - For each repo in the payload the script writes two files in a `cards` folder beside `DATA_JSON`: `NAME.json`, an object from stage id to card text (the same text, cap and "could not read" wording as today), and `NAME.js`, which sets that same object as `window.AUTOMETTA_CARDS[REPO]` after `window.AUTOMETTA_CARDS = window.AUTOMETTA_CARDS || {};`. `REPO` is the repo's `name`. `NAME` is that name with every character outside `A-Z`, `a-z`, `0-9`, `.`, `_` and `-` replaced by `_`.
   - A card file is replaced by rename, never rewritten in place, and is left untouched (same inode, same modification time) when its content would not change.
   - A `.json` or `.js` file in `cards` for a repo that is no longer in the payload is removed.
   - `DATA_JSON` and `DATA_JS` are replaced by rename as today. A payload that cannot be read leaves both, and every card file, exactly as they were, and the script exits non-zero.
2. `scripts/aggregate-dashboard.sh` calls the script with `--split`, and the comment above the call says where the text now goes and why.
3. `dashboard/dashboard.js`:
   - `roleEffortLabel(stage, role)` reads `stage.worker_effort` or `stage.verifier_effort` when the row has it: a valid word is shown as that word, `"default"` as `default`, anything else as `?`, with the titles it uses today. A row with neither field falls back to reading `stage.card_text` as today, so an older payload still draws.
   - A function `cardTextFor(repo, stage, files)` returns the text to show for a card: `stage.card_text` when the payload carries it; otherwise `files[repo].cards[stage.id]` when that repo's file has been read and holds the card; `"loading card..."` when the repo's file has not been read yet or is being read (`files[repo]` absent, or `files[repo].loading` true); and `"card not read"` when the file was read and lacks the card, or could not be read (`files[repo].cards` is `null`). `files` defaults to the page's own store when omitted.
   - The opened row shows `cardTextFor` in its `<pre class="card-text">`. The page reads a repo's card file the first time one of that repo's cards is open, and draws again when it arrives: by `fetch` of `cards/NAME.json` on a served page, and by a script element for `cards/NAME.js` on a `file://` page. It reads nothing under `cards/` at load or on a poll while no card is open. It reads a repo's file at most once for one payload (one `generated_at`), also when the read fails, and again under a newer payload only if a card of that repo is open.
4. `scripts/dashboard-unqueued-smoke.sh`, a regression smoke with no frozen block: exactly two assertions move, and nothing else in the file changes.
   - "an unqueued card carries its text", which reads `.card_text` from the fleet payload, becomes an assertion that the `12-drafted` row has no `card_text` and that `cards/subject.json` beside the payload holds text starting `# Stage card 12-drafted` under `12-drafted`.
   - `assert.match(drafted.expand, /# Stage card 12-drafted/, ...)` becomes an assertion that `drafted.expand` matches `/loading card\.\.\./`, since that harness reads no card file.
5. `docs/dashboard.md`: the `cards` folder in the list of generated files, what `worker_effort` and `verifier_effort` are, and every sentence that says card text travels in the payload corrected. List each changed sentence that states where card text lives beside the code line it rests on, in the worker envelope.
6. `scripts/card-text-split-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- `scripts/card-text-atomic-smoke.sh` is frozen by card 153 and stays byte for byte as it is, and green: the two-argument form of `attach-card-text.py` keeps every behaviour it asserts.
- `scripts/subscription-usage-smoke.sh` stays unchanged and green: `roleEffortLabel` still reads `card_text` from a row that has no effort fields.
- `aggregate-dashboard.sh --repo`, which prints one row and returns before the card step, reads no card file and writes nothing, as today.
- Text from a card reaches the page only through the escaping the row already uses.
- `scripts/lib/web_dash.py`, `dashboard/app.*`, `dashboard/throughput.*`, `dashboard/live.*` and `scripts/dashboard.sh` do not change.
- Python standard library only. No new file outside Scope.
- Run checks in foreground groups. Never wait on a background job or use a sleep to wait for one.
- Use plain `rm` with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/card-text-split-contract-smoke.sh
- green: bash scripts/card-text-atomic-smoke.sh
- green: bash scripts/subscription-usage-smoke.sh
- green: bash scripts/dashboard-unqueued-smoke.sh
- green: bash scripts/dashboard-interaction-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The payload carries no card text and the text is beside it.** `split`.
2. **Each card row carries its declared effort.** `effort`: a declared word, `"default"`, and `null` for an unreadable card and for a cut card with no declaration in the lines kept.
3. **A `file://` page can load a repo's cards without losing another's.** `script`, including the file name of a repo whose name has a space.
4. **A reader never sees half a file.** `whole`: the payload is replaced by rename, and a malformed payload changes nothing.
5. **Unchanged cards cost no write.** `quiet`: a second run leaves every card file as it was, and one edited card replaces only its own repo's pair.
6. **A repo that leaves the payload leaves no card file.** `stale`.
7. **The old form still works.** `legacy`, and Check 2.
8. **The aggregator uses it.** `aggregate`.
9. **The page reads the new fields and shows the text.** `page`, and Checks 3 to 5.
10. **The page reads card files only when a card is open.** Verifier judgement from reading the diff of `dashboard/dashboard.js`, against this closed list: nothing under `cards/` is requested at load or on a poll while no card is open; opening a card on a served page fetches `cards/NAME.json` with `NAME` formed as deliverable 1 says; a `file://` page loads `cards/NAME.js` by script element and reads `window.AUTOMETTA_CARDS[REPO]`; a repo's file is read at most once under one `generated_at`, also after a failed read; the page draws again when the file arrives; an open card under a newer payload is read again. A defect in any of these is a FAIL that names the line.
11. **Only the two named assertions moved.** The verifier reads the diff of `scripts/dashboard-unqueued-smoke.sh` against deliverable 4.
12. **The docs say where the text lives.** The verifier reads the diff of `docs/dashboard.md` against deliverable 5 and the code.
13. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed, and `scripts/card-text-atomic-smoke.sh` and `scripts/card-text-split-contract-smoke.sh` are not among them.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/card-text-split-contract-smoke.sh`
- **Assertions digest:** `sha256:68d67a37f71f550bb14906aa46c2bbb3f2c797f5240937509d56970fb5482407`
- **Oracle proof:** On `2abceea7a4`, Check 1 exits 1 with eight of nine cases red. First failure, `split: AssertionError: --split exited 2: usage: attach-card-text.py <data.json> <data.js>`; `aggregate` reaches the aggregator and fails with `the aggregator's payload still carries card_text`; `page` fails with `a declared worker effort is not shown`. `legacy` passes on the base, as a control that must stay green. All nine pass on a disposable stand-in in under ten seconds. Twelve altered stand-ins each turn their case red: card files always rewritten (`quiet`); stale files kept (`stale`); a cut card reported as `default`, and an unreadable card given an effort (`effort`); the two-argument form adding an effort field (`legacy`); a card script that wipes `window.AUTOMETTA_CARDS`, and a file named with the raw repo name (`script`); `card_text` kept in the payload (`split`); the payload rewritten in place (`whole`); the aggregator calling without `--split` (`aggregate`); an unread repo shown as `card not read`, and `"default"` not recognised (`page`).
- **Residual risk:** The frozen test calls `cardTextFor` and `roleEffortLabel` in Node and never runs a browser. When and how the page fetches is criterion 10, one verifier's reading. Nothing measures the size of the live payload. `autometta web` serves pages from the checkout and does not serve the `cards` folder, so the old Dashboard opened through that server will say `card not read` until a follow-up adds the route; the static server that `dashboard --serve` starts does serve it.
- **Preparation receipt:** Standard route, 1 January 2027. Frozen test, base red, one stand-in that passes and the twelve altered stand-ins above. Against the stand-in, each run once: the five Checks (Check 4 red until the two edits of deliverable 4 were made, then green), and `dashboard-liveness-smoke`, `dashboard-fail-closed-smoke`, `dashboard-clock-smoke`, `dashboard-economics-contract-smoke`, `dashboard-empty-run-and-order-help-contract-smoke`, `throughput-page-contract-smoke`, `web-dash-server-contract-smoke` and `web-dash-live-contract-smoke`, and the lint's other named neighbours `adjudicated-spend-smoke`, `attempts-split-contract-smoke`, `attempts-display-contract-smoke` and `attempt-ledger-contract-smoke`, all exit 0. Those twelve are left out of Checks because none reads card text and the server ones bind a port, which the worker's sandbox denies. No whole-suite run: the last merged sweep for the base stands. No cold read: no risk is named that one would settle, and no earlier frozen test is amended. card-test: run once on the admission commit.

## Out of scope

A route for the `cards` folder in `autometta web`. A card view in the one-page view (`dashboard/app.*`), which the orchestration chat adds after this lands. Any other trimming of the payload. The terminal views.

## Budget

- **Preparation allowance:** Measured by the preparation meter.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 5M cache-inclusive tokens per worker/verifier pair. 500-only-closing-lines-name-a-limit, a harness card of similar size with the same pairing families, measured 4.6M. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The worker also returns the list deliverable 5 asks for. The verifier checks the frozen digest and reads the full diff.

## Family-specific notes

Use Bash 3.2, Git, jq, yq, Python 3 and Node, as the repo's other dashboard tests do. Every controller home and repo in the tests is disposable. No network and no live credentials.
