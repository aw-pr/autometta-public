# Stage card 208: The tick reads Claude quota from Claude Code itself

## Metadata

- **Authored:** 2026-12-01
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/208-claude-quota-self-read
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** The change sits in the quota reader the tick gates every dispatch on, so it is harness core and takes a frontier-reasoning worker: GPT-6.2 Sol, which has the best worker record in this repo's cost log, at medium because the shape is copied from the Codex live read beside it. The verifier is Claude Opus 5.5 at high, the other family, and a Claude seat is needed for criterion 3: only a seat with a logged-in Claude Code can make the one live read against the real CLI. Operator chose this pairing on 1 December 2026.
- **Open decisions:** none
- **Cold read:** Codex GPT-6.1 Sol, read-only, 1 December 2026. Folded in: the frozen test is committed with the card and stays unchanged (Deliverable 4); criterion 1 now says exactly which terms the docs case checks in each document. Criterion 3 (a) needs a logged-in Claude Code and is assigned to the Claude verifier by design.

## Surfacing concern

The tick waits on a menubar app. `scripts/quota-window.py` reads Claude quota only from `${AI_QUOTA_DIR:-~/.local/state/ai-quota}/claude.json`, which on the operator's machine is a symlink into a private menubar app (`docs/proposals/external-dependencies.md`, the "Claude quota publisher" row). Since card 174, a stale Claude reading (older than `AI_QUOTA_STALE_SECONDS`, 600 s) holds Claude dispatch under a hold reserve (`scripts/quota-window.sh`, `quota_gate_reading`). When the app is asleep or not running, nothing refreshes the file and the queue waits for it.

Codex has no such dependency: `read_codex` falls back to `codex app-server` (`account/rateLimits/read`, no model turn) when its evidence is stale, and publishes the answer as `codex.json`.

Claude Code has the same capability. Probed on 1 December 2026 with Claude Code 2.1.333: `claude -p "/usage" --output-format json --setting-sources project --strict-mcp-config`, run in an empty directory, returned in about 2 seconds with `num_turns: 0`, `total_cost_usd: 0` and zero tokens, and its `result` text carried the three windows the menubar app reports:

```
Current session: 10% used · resets Dec 1 at 11:20am (Europe/London)
Current week (all models): 39% used · resets Dec 7 at 12am (Europe/London)
Current week (Fable): 44% used · resets Dec 7 at 12am (Europe/London)
```

followed by a usage-contributions section that is not quota. `--bare` is not usable: it skips the subscription login and prints only a cost summary. Skipping user settings (`--setting-sources project` in an empty directory) and MCP servers keeps the operator's hooks from firing on every read. The credential stays inside Claude Code; the reader still owns none.

Not adopted, by the operator's decision on 1 December 2026: harvesting the `rate_limit_event` that every stream-json turn emits (it lacks the Fable window under that name, and the on-stale read alone removes the dependency), and calling the provider's usage endpoint directly (it would make the reader hold a credential).

## Objective

When the Claude snapshot is absent, stale, malformed or past a window reset, `scripts/quota-window.py` asks Claude Code for `/usage` once, without a model turn, turns the three usage lines into the snapshot contract, publishes the reading as Autometta's own `claude.json` (replacing a symlink there, never writing through it) and returns it. Any failure leaves the previous reading exactly as before. A fresh snapshot is used as it is and starts nothing.

Definitions this card fixes, so no seat has to infer them:

- **Usage line.** After stripping surrounding whitespace, a line of `result` matching `Current session: <N>% used` or `Current week (<scope>): <N>% used`, optionally followed by ` · resets <reset text>`. `<N>` is an integer or decimal. Other lines are ignored.
- **Window mapping.** `Current session` is key `5-hour`, label `5-hour`. `Current week (all models)` is key `weekly`, label `Weekly`. Any other `Current week (<scope>)` is key `weekly-<slug>`, label `Weekly (<scope>)`, where `<slug>` is the scope lowercased with each run of non-alphanumerics replaced by one hyphen, trimmed of hyphens (`Fable` is `weekly-fable`, which the existing model-scoped gate already understands).
- **Reset text.** Exactly `<Mon> <D> at <H>[:<MM>]<am|pm> (<IANA zone>)`, for example `Dec 7 at 12am (Europe/London)`. It is read as wall-clock time in the named zone (`zoneinfo`), and the year is the first of this year or next year whose instant is no earlier than one day before now. Any other reset text, or none, gives `resets_at: null` for that window; it does not fail the reading.
- **A usable reply.** The command exits 0 within 15 seconds, its stdout is a JSON object whose `result` is a string, and that string yields at least the `5-hour` and `weekly` windows. Anything else is a failure.

## Inputs (read these in your own context)

- `scripts/quota-window.py` (`read_snapshot`, `read_claude`, `read_codex`, `read_codex_live`, `codex_binary`, `publish_codex_snapshot`, `sanitise_windows`, `observe_claude_reset`, `main`)
- `scripts/quota-window.sh` (`quota_refresh_tick` and `quota_gate_reading`, read only, to see how the reading is consumed)
- `scripts/codex-live-quota-smoke.sh` (the Codex precedent's offline proof)
- `scripts/claude-usage-read-contract-smoke.sh` (the frozen test)
- `docs/observability.md` ("Provider-window readings")
- `docs/tick-loop.md` (the Codex live-read paragraph and the "Claude retains the provider-window reserve" paragraphs)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/quota-window.py`: a Claude live read beside the Codex one. `read_claude` returns the snapshot reading when it is known and no window's `resets_at` has passed; otherwise it attempts the live read and, on a usable reply, publishes and returns it, and on any failure returns the snapshot reading unchanged. The live read runs the binary named by `AUTOMETTA_CLAUDE_BIN`, else `claude` on `PATH`, else the usual install locations, as `<bin> -p /usage --output-format json --setting-sources project --strict-mcp-config`, with stdin from `/dev/null`, a 15-second timeout, its working directory a fresh temporary directory removed afterwards, and an environment without `ANTHROPIC_API_KEY` or `ANTHROPIC_AUTH_TOKEN`. It is skipped, returning the snapshot reading, when `AI_QUOTA_NOW_EPOCH` is set (a fixture clock never mixes with a live read), when `AUTOMETTA_CLAUDE_LIVE_READ=0`, when `CODEX_SANDBOX_NETWORK_DISABLED=1`, or when no executable binary is found. The reading's `source` is `claude-usage-command` and its `fetched_at` is the time of the read. Publishing writes `claude.json` with the same atomic temporary-file replace `publish_codex_snapshot` uses (share one helper rather than copying it), so a symlink at that path is replaced by a regular file and its target is not touched. `observe_claude_reset` and the `all` output shape are unchanged.
2. `docs/observability.md`: the Claude paragraph of "Provider-window readings" describes the live read: when it runs, the command, that it makes no model turn and reads no credential, that it publishes `claude.json` as Autometta's own file (replacing a link to an external publisher), and the switches `AUTOMETTA_CLAUDE_LIVE_READ` and `AUTOMETTA_CLAUDE_BIN`. The sentence saying Autometta makes no network request for the Claude reading goes.
3. `docs/tick-loop.md`: the reserve paragraph that says only `snapshot absent` (a host with no exporter) admits says that an absent or stale snapshot is first refreshed by the live read, names `AUTOMETTA_CLAUDE_LIVE_READ`, and says the held and admitted cases apply when the live read fails or is off.
4. `scripts/claude-usage-read-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

## Constraints

The reader never reads, prints or stores a credential, and the published file carries only `fetched_at`, `observed_at`, `source` and `windows`. No model turn: the only command is `/usage`. The Codex reader, the gate in `scripts/quota-window.sh`, the hold and admission rules, `AI_QUOTA_STALE_SECONDS` and its default, and the snapshot contract fields do not change. `observe_claude_reset` is not edited. No new dependency beyond the Python standard library (`zoneinfo` is in it). The existing smokes keep passing without edits. No edit to the operator's real `~/.local/state/ai-quota` from any test. Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Paths in committed material are repo-relative, and no committed text describes where or how any credential is stored.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/claude-usage-read-contract-smoke.sh` and it exits 0. Baseline: red on 1 December 2026 at 3676638, with eight of eleven cases failing for the card's reason (the first is `stale-refreshes status: got [unknown], want [known]`, because no live read exists) and three green on the base, holding what must not move: `fresh-skips`, `failure-keeps-older` and `switches-off`. The test asserts, with a stand-in `claude` binary in a temporary directory: (stale-refreshes) a one-hour-old snapshot is replaced by one live read whose three windows carry the keys, labels, utilisations and UTC resets defined above, including a reset in another zone and one that crosses into the next year when run in December, and whose `fetched_at` is the time of the read; (absent-refreshes) and (reset-passed-refreshes) an absent snapshot and a fresh one whose reset has passed both trigger the read; (fresh-skips) a fresh snapshot starts nothing; (publishes-own-file) a symlinked `claude.json` becomes a regular file, its target is untouched, no credential-shaped value is published, and the next read reuses the file without a second call; (invocation) the arguments, the stripped API key and a removed temporary working directory; (no-reset-line) a window without reset text has `resets_at: null`; (failure-keeps-older) unrecognised text, an API-mode cost summary, a reply without the weekly line, a non-zero exit and a 60-second hang each return the stale snapshot's reading with its file unchanged, within 25 seconds, and an unrecognised reply with no snapshot leaves `snapshot absent` and writes nothing; (switches-off) `AUTOMETTA_CLAUDE_LIVE_READ=0`, a fixture clock and `CODEX_SANDBOX_NETWORK_DISABLED=1` each start nothing, and a missing binary returns the snapshot reading; (tick-entry) `quota-window.py all` carries the live reading; (docs) `docs/observability.md` names `/usage`, `AUTOMETTA_CLAUDE_LIVE_READ` and `AUTOMETTA_CLAUDE_BIN` and no longer says Autometta makes no network request, and `docs/tick-loop.md` names `AUTOMETTA_CLAUDE_LIVE_READ`; the rest of Deliverables 2 and 3 is judged under criterion 3 (c). The case run under the 60-second hang takes about 15 seconds; the whole test about 20.
2. Both seats run the regressions and each exits 0, each with `AUTOMETTA_HOME="$(mktemp -d)"`: `bash scripts/quota-window-smoke.sh`, `bash scripts/quota-unknown-hold-smoke.sh`, `bash scripts/reserve-default-smoke.sh`, `bash scripts/subscription-usage-smoke.sh`, `bash scripts/codex-live-quota-smoke.sh`, `bash scripts/quota-pace-smoke.sh`, `bash scripts/codex-card-quota-smoke.sh`. Baseline: all seven exit 0 on 1 December 2026 at 3676638, and all seven exit 0 against the throwaway reference described under Contract test.
3. Verifier judgement, from the Claude seat. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) With `AI_QUOTA_DIR` set to an empty temporary directory and no fixture clock, `python3 scripts/quota-window.py claude` against the real logged-in Claude Code returns `status: known`, `source: claude-usage-command`, windows `5-hour` and `weekly` with utilisations equal to what `claude -p /usage` prints at the same moment (a difference of one point is a race, not a defect), and writes `claude.json` in that directory; the verifier records both outputs. If the seat has no logged-in Claude Code, or `/usage` there prints no usage lines, the verifier says so as an environment gap and does not fail the stage on (a). (b) The diff never sends the token or any environment value into the published file, a log line or the reading. (c) The two documents say what Deliverables 2 and 3 ask, and the diff edits no file outside Deliverables 1 to 4, leaves the Codex functions' behaviour and `observe_claude_reset` unchanged, and adds no em dash, banned word, absolute path or credential-location detail. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/claude-usage-read-contract-smoke.sh`
- **Assertions digest:** `sha256:3754dd0d56121e824e4429ee1b46abe134f27f49188b295e65e22423bf098168`
- **Oracle proof:** Eleven cases, each runnable alone with `bash scripts/claude-usage-read-contract-smoke.sh <case>`. Red on 1 December 2026 at 3676638 for the card's reasons: eight cases fail because `read_claude` only reads the snapshot (no call, no publication, the docs not yet changed); `fresh-skips`, `failure-keeps-older` and `switches-off` are green on the base and hold what must not move. A throwaway reference in a temporary copy of the tree (about 80 lines in `quota-window.py`: the usage-line and reset parsers, the live read, a shared publish helper, and the gate in `read_claude`; one sentence in each document) passed all eleven cases in about 17 seconds, and the seven regressions of criterion 2 all exited 0 against it. The same reference, run against the real Claude Code with an empty temporary `AI_QUOTA_DIR`, returned a known reading from `claude-usage-command` with the three windows. It was discarded and nothing from it is in the tree. Reset strings are built from the real clock in the CLI's own wording, because the live read is off under a fixture clock by design.

## Out of scope

- Harvesting `rate_limit_event` from worker and verifier streams, and any change to `scripts/claude-token-log.sh`.
- Calling a provider usage endpoint directly, or reading any credential.
- The menubar app, and pointing it at Autometta's file.
- `docs/proposals/external-dependencies.md`, a dated design note; a later card that implements its directory updates the row.
- Any change to hold, admission, pace or reserve rules, the staleness bound, or the Codex reader.
- Removing the operator's existing symlink by hand: the first live read on the host replaces it.

## Budget

- **Worker wall-clock:** 40 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 4M cache-inclusive tokens for one worker and verifier attempt: one Python function pair with a parser, a shared helper and two doc paragraphs, copying the Codex live read beside it; the verifier runs a 20-second frozen test, seven quota regressions and one live read. Preparation so far: research probes, this card, the frozen test and its reference, about 0.4M tokens in the orchestration chat, inside the 10% checkpoint.

## Dispatch envelope

Worker writes `state/envelopes/208-claude-quota-self-read.json`. Verifier writes `state/verifiers/208-claude-quota-self-read.json`. The worker cites the frozen test red before the change and green after it, and each regression in criterion 2. The verifier cites the two outputs of criterion 3 (a).

## Family-specific notes

The Codex worker runs under workspace-write with the network off, and Codex sets `CODEX_SANDBOX_NETWORK_DISABLED=1` there, which is one of the live read's off switches. The frozen test unsets it at its top and uses a stand-in binary, so it runs fully in the worker's seat. The worker never runs the real `claude` and must not try. The regressions pin a fixture clock or a fresh fixture, so they start no live read. The test needs Python 3.9 or later for `zoneinfo`.

