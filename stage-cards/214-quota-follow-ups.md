# Stage card 214: Quota follow-ups: a clean publish, a back-off and a Fable 5.2 price

## Metadata

- **Authored:** 2026-12-01
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/214-quota-follow-ups
- **Proposal:** P-20261201-a51f
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 1 December 2026: this batch runs on the OpenAI subscription in a separate clone of the repo while the Claude session is short, so this is a same-family pairing. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work. GPT-6.1 Sol verifies, because GPT-6.2 Sol verdicts ran 27 FAIL to 1 PASS in this repo (P-20261130-4abc). The cost is a verifier that shares the worker's blind spots; the compensating control is one Claude Opus review of the whole batch diff before the clone's dev is merged into the main checkout.
- **Open decisions:** none
- **Cold read:** pending

## Surfacing concern

Three small defects, all found after the fact and all approved at the weekly review of 1 December 2026 ("Yes approve those and the policy ones", item A7).

1. **A leftover temporary file blocks publication (P-20261201-a51f).** After card 208, `publish_snapshot` in `scripts/quota-window.py` writes `<family>.json.tmp.<pid>` through `Path.open("x")`. A file of that name left by a process that crashed and whose pid was later reused makes every publish from the reusing process fail until someone removes it, and the failure is silent (`publish_snapshot` returns `False`, the reader falls back to the older reading). The 208 verifier recorded this in `state/verifiers/208-claude-quota-self-read.json` (`additional_findings`, commit 6e67a44).
2. **A failing live read has no back-off (P-20261201-5ae1, merged into the first).** With a stale or absent Claude snapshot and a CLI that hangs, each `quota-window.py all` waits the 15-second timeout before falling back, and `quota_refresh_tick` in `scripts/quota-window.sh` runs it once per tick. The reader is also called by `scripts/lib/fleet_watch.py` and `scripts/lib/subscription-usage.py`, so a Claude outage taxes every caller. The same finding says card 208 dropped the plain sentence "Unknown is not zero utilisation: it is logged and displayed legibly" from `docs/observability.md`; it goes back.
3. **`claude-fable-5-2` has no list price (P-20261130-741d).** `scripts/rates.sh` prices `claude-fable-5` and `claude-fable-5-1` only. `autometta prep-usage` on a Fable 5.2 attendance transcript returned 6,049,202 tokens with `cost_usd_est` 0.0 and the diagnostic "no list price for 'claude-fable-5-2'" (the 30 November attendance, `20261130T1204Z-autometta#5`). Every dispatch and receipt run on the current frontier identity is costed at nothing. No price for 5.2 exists in this repository or in the central registry that `scripts/rates.sh` says it mirrors (that registry's pricing block lists `claude-fable-5-1` and `claude-fable-5` and no 5.2 row), so the number below is the orchestrator's carried-over estimate, not a sourced price; see the Objective.

## Objective

`publish_snapshot` succeeds whatever temporary file it finds; a Claude live read that has just failed is not tried again for five minutes; and `claude-fable-5-2` is priced.

Definitions this card fixes, so no seat has to infer them:

- **Leftover.** `<family>.json.tmp.<pid>` already exists when `publish_snapshot` starts, as a regular file, a link or anything else. It is removed before the exclusive create (a link is removed, never followed, so nothing outside `AI_QUOTA_DIR` can be written through it). The exclusive create stays.
- **Failed live read.** The reader started the Claude binary and did not get a usable reply: a non-zero exit, the 15-second timeout, or a reply that does not give the `5-hour` and `weekly` windows. Not started means no failure: `AI_QUOTA_NOW_EPOCH`, `AUTOMETTA_CLAUDE_LIVE_READ=0`, `CODEX_SANDBOX_NETWORK_DISABLED=1` and a missing binary cost nothing, so they record nothing.
- **Back-off record.** The file `claude-live-backoff.json` in `AI_QUOTA_DIR`, a JSON object whose only field is `failed_at`, a UTC time in `YYYY-MM-DDTHH:MM:SSZ` form. Written (atomically, with the same helper as the snapshot, and never failing the read if it cannot be written) after each failed live read; removed after a successful one.
- **In back-off.** The record is readable, `failed_at` parses, and `0 <= now - failed_at < N`. A record that cannot be read, does not parse or is dated in the future is not a back-off. While in back-off `read_claude` starts no live read and returns the snapshot reading exactly as it does after a failed read, whether that snapshot is absent, stale, malformed or past a reset. A fresh snapshot never reads, so back-off never matters to it.
- **N.** 300 seconds (five minutes), overridable with `AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS`, a non-negative integer; `0` turns the back-off off (a failure is retried on the next read and no record is kept); a value that is not a non-negative integer means 300. Why 300: it is half of the default staleness bound (`AI_QUOTA_STALE_SECONDS`, 600), so a recovered CLI is noticed well before a held card has waited a second bound, and it cuts a hanging CLI's cost from 15 seconds on every tick to 15 seconds in five minutes.
- **The Fable 5.2 price.** `8.0 0.20 40.0` (input, cached input, output, USD per million tokens): Anthropic's first-party list price for Claude Fable 5.2 ($8 input, $0.20 cache reads, $40 output), from the Claude API reference's model table cached on 3 November 2026. It is not the Fable 5.1 row (`10.0 0.25 50.0`), which stays as it is.

## Inputs (read these in your own context)

- `scripts/quota-window.py` (`read_claude`, `read_claude_live`, `publish_snapshot`, `stale_seconds_limit`, `iso`, `parse_time`, `now_epoch`, and `pace_slot_base`'s temporary-file write as the other atomic-write idiom in the file)
- `scripts/rates.sh` (`rate_for_model`)
- `docs/observability.md` ("Provider-window readings", the Claude and Codex paragraphs after the snapshot JSON) and `docs/tick-loop.md` (the reserve paragraph that names `AUTOMETTA_CLAUDE_LIVE_READ`)
- `scripts/claude-usage-read-contract-smoke.sh` (the frozen test of card 208, which must keep passing, read only)
- `scripts/quota-follow-ups-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/quota-window.py`: `publish_snapshot` removes a leftover temporary file before its exclusive create, as defined. `read_claude` gains the back-off as defined: it checks the record after the existing "known and no reset passed" return and before the live read, records a failed live read, and clears the record after a successful publish. Share one small atomic-write helper with `publish_snapshot` rather than copying it. `read_claude_live`'s signature may change to say whether it started the binary; its parser, switches, timeout and environment handling do not change.
2. `scripts/rates.sh`: a `claude-fable-5-2` row in `rate_for_model` as defined, with the one-line comment.
3. `docs/observability.md`: the Claude paragraph says a failed live read is not retried for five minutes, names `claude-live-backoff.json` and `AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS`, and the sentence "Unknown is not zero utilisation: it is logged and displayed legibly." returns to the paragraph after it. `docs/tick-loop.md`: the reserve paragraph says the prior reading decides admission during the back-off, and names `AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS`.
4. `scripts/quota-follow-ups-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

Claims closure: every reader of the Claude reading goes through `read_claude` (`quota-window.py claude` and `all`, called by `scripts/quota-window.sh`, `scripts/lib/fleet_watch.py` and `scripts/lib/subscription-usage.py`), so no caller changes. `publish_snapshot` is also the Codex publisher (`scripts/quota-window.py`, `read_codex_live`), which gains the same leftover handling and nothing else. `rate_for_model` is read by `scripts/cost-log.sh` and `scripts/lib/prep-usage.py`, which need no edit.

## Constraints

The Codex reader, the gate and reserve rules in `scripts/quota-window.sh`, the snapshot contract fields and `AI_QUOTA_STALE_SECONDS` do not change. The back-off record carries `failed_at` and nothing else, and no credential, environment value or command output is written to it. No new dependency beyond the Python standard library. `scripts/claude-usage-read-contract-smoke.sh` and the other existing smokes keep passing without edits. No edit to the operator's real `~/.local/state/ai-quota` from any test. The central model registry lies outside this repository and is not edited. Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Paths in committed material are repo-relative, and no committed text describes where or how any credential is stored.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/quota-follow-ups-contract-smoke.sh` and it exits 0. Baseline: red on 1 December 2026 at d1a8545, with all eight cases failing for the card's reason. The first failing lines are `leftover-temp: a leftover temporary file from a reused process id stopped publication (or published through a link)`, `backoff-fail: no back-off record under AI_QUOTA_DIR after a failed read`, `backoff-timeout: no back-off record after a timed-out read`, `backoff-clears: the record outlived a successful read`, `backoff-bounds override lengthens it: got [2], want [1]`, `fable-5-2-priced rate: got [], want [10.0 0.25 50.0]`, `current-identities-priced: Claude Fable 5.2 <claude-fable-5-2@local> runs on claude-fable-5-2, which has no list price`, and `docs: observability.md does not say [claude-live-backoff.json]`. The test asserts, with a stand-in `claude` binary in a temporary directory and the real scripts: (leftover-temp) with the process id forced, a leftover regular file and a leftover link to a file outside the directory are both removed, the publish succeeds and the outside file is untouched; (backoff-after-failure) after a non-zero exit and after an unusable reply, the first read makes one call and records `failed_at`, a second read makes none, returns the stale snapshot's reading within five seconds and leaves the snapshot file byte-identical, a record 120 seconds old still blocks, one 301 seconds old allows a new call, no temporary file is left, and an absent snapshot backs off too; (backoff-after-timeout) a 60-second hang costs the first read at most 25 seconds and the second none; (backoff-clears) a successful read after the window removes the record; (backoff-bounds) an unreadable or future-dated record is no back-off, `AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS=0` retries at once, `7200` keeps a record an hour old in force, and a fresh snapshot starts no call whatever the record says; (fable-5-2-priced) `rate_for_model claude-fable-5-2` and `prep-usage`'s `rates_for("claude-fable-5-2")` give the defined row, the rows of `claude-fable-5-1`, `claude-fable-5` and `claude-opus-5-5` are unchanged, and the Fable 5.2 identity routes to that model; (current-identities-priced) the current Claude and Codex identities (Sonnet 5.5, Opus 5.5, Fable 5.2, GPT-6.2 Sol, GPT-6.2 Astra, GPT-6.1 Sol) each run on a model that has a list price; (docs) `docs/observability.md` names `claude-live-backoff.json`, `AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS` and the restored sentence, and `docs/tick-loop.md` names the variable. The `backoff-after-timeout` case takes about 16 seconds; the whole test about 20.
2. Both seats run the regressions and each exits 0, each with `AUTOMETTA_HOME="$(mktemp -d)"`: `bash scripts/claude-usage-read-contract-smoke.sh`, `bash scripts/quota-window-smoke.sh`, `bash scripts/quota-unknown-hold-smoke.sh`, `bash scripts/reserve-default-smoke.sh`, `bash scripts/subscription-usage-smoke.sh`, `bash scripts/codex-live-quota-smoke.sh`, `bash scripts/quota-pace-smoke.sh`, `bash scripts/codex-card-quota-smoke.sh`, `bash scripts/model-rates-smoke.sh`, `bash scripts/cost-log-smoke.sh`, `bash scripts/preparation-receipt-contract-smoke.sh`. Baseline: all eleven exit 0 on 1 December 2026 at d1a8545 (18 s, 3 s, 19 s, 1 s, 0 s, 1 s, 4 s, 23 s, 0 s, 2 s, 0 s).
3. Verifier judgement, from the other family. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) By reading the diff: a failed live read is the only thing that writes the record; the off switches and a missing binary write nothing; the record is cleared only by a successful publish; and the record is written with the atomic helper `publish_snapshot` also uses, not a second copy of it. (b) The reader never reads, prints or stores a credential or environment value: the record holds `failed_at` only and no log line or reading carries the key or token. (c) The Fable 5.2 row is exactly the defined one, carries its one comment saying it is carried over from 5.1 and not sourced, and the envelope notes say the same. (d) The documents say what Deliverable 3 asks, the frozen test is byte-for-byte unchanged (`git diff` of it is empty and `check-contract-test-gate.sh print` gives the digest below), and the diff edits no file outside Deliverables 1 to 4 and adds no em dash, banned word, absolute path or credential-location detail. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/quota-follow-ups-contract-smoke.sh`
- **Assertions digest:** `sha256:3a5238e1ef74c410007f6b6f4a0726c40970d07c84399aea89968e811f99be34`
- **Oracle proof:** Eight cases, each runnable alone with `bash scripts/quota-follow-ups-contract-smoke.sh <case>`. Red on 1 December 2026 at d1a8545 for the card's reasons: the reader keeps no record and has no back-off, `publish_snapshot` refuses a leftover, `rates.sh` has no 5.2 row and the docs say none of it. The `backoff-bounds` case holds three sub-assertions that are green on the base and must not move (an unreadable record, a future record and the zero override). The one risk that only a reference could retire was that the stand-in flows, thresholds and clear-on-success might not be mutually consistent. A throwaway copy of `scripts/` with about twenty lines in `quota-window.py` (the unlink, the record, the check and the clear) and the 5.2 row passed all seven non-documentary cases in about 17 seconds, and was deleted; nothing from it is in the tree.

## Out of scope

- The central model registry (outside this repository): it lacks the 5.2 row too, and the operator corrects both when the real price is known.
- Back-off for the Codex live read, and any change to how many seconds the 15-second timeout is.
- Any change to hold, admission, pace or reserve rules, the staleness bound, `observe_claude_reset` or the snapshot contract.
- Repricing any earlier cost-log line.

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 3M cache-inclusive tokens for one worker and verifier attempt: one Python function gaining a record and a check, a one-line unlink, a table row and two document paragraphs; the verifier runs a 20-second frozen test and eleven regressions (the longest about 20 seconds).

## Dispatch envelope

Worker writes `state/envelopes/214-quota-follow-ups.json`. Verifier writes `state/verifiers/214-quota-follow-ups.json`. The worker cites the frozen test red before the change and green after it, each regression in criterion 2, and says in `notes` that the Fable 5.2 row is carried over from 5.1. The verifier cites the diff reading of criterion 3 (a).

## Family-specific notes

The Claude worker needs no network and no GUI and never runs the real `claude`: the frozen test sets `AUTOMETTA_CLAUDE_BIN` to a stand-in and unsets every switch that would skip the read. The Codex verifier runs under workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`); the test unsets that variable at its top, so the stand-in is used and nothing reaches the network. The test needs Python 3.9 or later for `zoneinfo`.
