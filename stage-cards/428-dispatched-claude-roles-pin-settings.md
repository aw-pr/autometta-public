# Stage card 428: Dispatched Claude roles run without the operator's advisor and one tool call at a time

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/428-dispatched-claude-roles-pin-settings
- **Source:** Weekly backlog, 23 December 2026. The operator's words of that day: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return." The operator approved this card on 23 December 2026, as relayed by the coordinator: "yes to 428 and take your reconmednations", and earlier: "I;ve disabled the advisor."
- **Proposal:** P-20261223-11fd
- **Capabilities:** orchestration
- **Path claims:** scripts/spawn-worker.sh, scripts/spawn-verifier.sh, scripts/models.sh, docs/dispatch-contract.md, scripts/dispatched-claude-roles-pin-settings-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 adds two fixed settings to three launch lines. Opus 5.6 checks every launch from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at ddcc2cca; findings folded in at the commit titled "card(428): fold in the cold read": the test now requires a clean launch exit and a real PID, and `shell` covers all five launches; the card keeps the receipt wrapper, links the documentation, records the host's Claude Code version, says what "one at a time" covers and what would show the advisor off

## Decisions the operator made

On 23 December 2026 the operator took both recommendations: option a for the advisor, and one tool call at a time.

**1. The advisor.** It changes who judges, so it is not the harness's choice.

| Option | Effect |
| --- | --- |
| a. Off for every dispatched Claude role (recommended, chosen) | The model named on the card does the judging alone. In cards 350 to 405 the advisor added about 73 USD at list price to 112 USD logged. Whether verdicts get worse without it has not been measured |
| b. On, and named on the card and in the landing trailer | A second opinion stays, on the record. Needs a new card field, a trailer and lint, so this card would be rewritten |
| c. Leave it as it is | Card 421 records the cost. A change to the operator's own settings still changes who judges |

[Claude Code's documentation](https://code.claude.com/docs/en/advisor) says that the advisor is deprecated and turns off for subscriptions on 5 January 2027 unless it is switched back on. Option b therefore builds on something that is going away.

**2. One tool call at a time.** Claude Code tells a session with a slow command to run its commands together. That overrode the cards' "one at a time" on 362 and fed the failure on 380. No documented setting removes the reminder, but a documented one limits how many tool calls of one reply run at once. Set to 1 it makes such a reply run in turn. The cost is that file reads are no longer parallel. The documentation does not say how the limit affects subagents. The alternative is prompt wording alone (card 424).

## Surfacing concern

`claude -p` starts under the operator's own user settings. In cards 350 to 405, 44 of 51 dispatched Claude sessions consulted a Fable advisor that no card named, and 42 were told to run slow commands in parallel. The harness neither set nor recorded either. MCP servers had the same fault, and since card 120 every dispatch pins them.

## Objective

Every Claude CLI process that the harness dispatches starts with both settings fixed, whatever the operator's settings or shell say, and its dispatch says so.

## Inputs (read these in your own context)

- `scripts/dispatched-claude-roles-pin-settings-contract-smoke.sh` (frozen). Read it first.
- The three `claude` launch lines: one in `scripts/spawn-worker.sh` (worker, fixer and referee) and two in `scripts/spawn-verifier.sh` (verifier, and the failure-class question in `classify_verifier_failure`).
- `scripts/models.sh`, `claude_mcp_config_argv_for_repo`: the pattern to follow for a setting that both scripts share.
- `docs/dispatch-contract.md`, Step 3, the paragraph on MCP servers.

## Deliverables

1. The three launch lines give the `claude` process the variables below. Define them once, in `scripts/models.sh`. `op-fetch` strips the environment, so export each variable and name it with `op-fetch --pass`. Do not put `env NAME=value` in front of `claude`. The worker and verifier launches run through `lesson-receipts.sh handover … --`, which stays; the frozen test of card 270 unwraps it and expects `claude` to be the next word.
2. Each of those launches writes this line once to stderr: `claude-role settings: advisor=off tool-calls=one-at-a-time`.
3. `docs/dispatch-contract.md`, Step 3: one paragraph after the one on MCP servers. Say what is pinned, why, and that other user settings are still inherited.

| Variable | Value | Documented effect |
| --- | --- | --- |
| `CLAUDE_CODE_DISABLE_ADVISOR_TOOL` | `1` | The advisor is off and a configured advisor model is ignored |
| `CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY` | `1` | At most one tool call of a reply runs at a time (Claude Code 2.1.348 or later) |

Source: [Claude Code, environment variables](https://code.claude.com/docs/en/env-vars), read on 23 December 2026. The dispatch host ran 2.1.357 that day.

## Constraints

- Queue this card only after both build clones of batch 407 have merged. `scripts/spawn-worker.sh` and `scripts/spawn-verifier.sh` belong to clone B for that batch and `docs/dispatch-contract.md` to clone A.
- Codex launches do not change and do not print the line.
- The two SDK verifier routes and the panel do not change. The Messages API route has its own advisor option, which a repo must ask for. The Agent SDK route already loads no user settings. The panel starts no Claude CLI.
- Stdout stays the PID alone for a worker, verifier, fixer or referee launch. The failure-class question (`--classify`) prints nothing on stdout, as now.
- "One at a time" means the tool calls of one reply, which is all that the setting limits. The harness does not check the Claude Code version or refuse an old one.
- The operator's settings files are neither read nor written.

## Checks

- red: bash scripts/dispatched-claude-roles-pin-settings-contract-smoke.sh
- green: bash scripts/dispatched-claude-roles-pin-settings-contract-smoke.sh codex
- green: bash scripts/mcp-isolation-smoke.sh
- green: env AUTOMETTA_CODEX_QUOTA_POLICY=reserve bash scripts/effort-flags-smoke.sh
- green: bash scripts/claude-chrome-smoke.sh
- green: bash scripts/verifier-launch-hygiene-contract-smoke.sh
- green: bash scripts/limit-resume-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all seven Checks from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **Every Claude launch is pinned and says so (P-20261223-11fd).** `worker`, `verifier`, `fixer`, `referee` and `classify` read the environment of the started process, behind a stand-in `op-fetch` that strips it as the real one does. Each also requires exit 0 and the stdout that Constraints names.
2. **The operator's shell does not change it.** `shell`, for all five launches.
3. **Codex is untouched.** `codex`, which Check 2 also runs.
4. **The other launch settings stand.** Checks 3 to 7 are green.
5. **The document says what the code does.** The verifier reads the new paragraph of `docs/dispatch-contract.md` against the diff and quotes the line of code behind each statement of a rule.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Path claims changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/dispatched-claude-roles-pin-settings-contract-smoke.sh`
- **Assertions digest:** `sha256:f7882cf0d5c6d5d0fd8c014e1cdfe331a8b433df6e35866f619e7ae5451bee7a`
- **Oracle proof:** At `c9e37d52` Check 1 exits 1 with six of its seven cases red. First failure, `worker: the claude process has CLAUDE_CODE_DISABLE_ADVISOR_TOOL='', expected '1'`. `codex` passes on the base: it holds what must not move. All pass on a disposable stand-in, on the host and in the Codex sandbox. Twenty-five altered stand-ins each turned their named case red. Of twenty-five existing smokes that start or inspect a dispatch, Checks 3 to 7 among them, twenty-four exit 0 on the base and on the stand-in. The other, `verifier-host-access-contract-smoke.sh`, exits 1 on both with the same `panel` failure, so it is not a Check here. Check 4 names a quota policy because that smoke otherwise reads the live Codex quota and fails in a clean home; both of its agents are stand-ins, so no real dispatch is admitted by it. The receipts are author scratch, not committed: `m428.py` (the altered stand-ins), `reg428.list` and `reg.si428.*.log` (the existing smokes) and the stand-in `si428`, in `scratch-reports` beside the author lanes.
- **Residual risk:** The test proves that the variables reach the process, not what Claude Code does with them: that rests on its documentation, and no live session was run. A cost-log row with no advisor does not confirm the first, because a role with no readable advisor record gives the same row. The evidence is the role's own transcript: `usage.iterations` present, with no entry of type `advisor_message`. Even that is consistent with the setting rather than proof of it, since the operator has also turned the advisor off themselves. The limit covers the tool calls of one reply. A role can still start background commands, or several commands inside one shell call. The reminder itself still appears. A Claude Code older than 2.1.348 ignores the limit.
- **Preparation receipt:** Harness card. Seats checked, every Claude launch searched for, base red and stand-in green recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

Hooks, plugins, memory files, permission rules and the other user settings that a role inherits. The verifier prompt (card 424). Charging the advisor to a cap. The operator's own settings.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker/verifier pair. Measured comparable: card 389, a larger script change with a new frozen smoke, took 4.0M in one attempt. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash, Git, jq and yq. Homes, repositories and both agents are stand-ins. No network or live credentials.
