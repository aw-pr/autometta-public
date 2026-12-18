# Stage card 338-small-truth-ups: Five small truth-ups

## Metadata

- **Authored:** 2026-12-18
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/338-small-truth-ups
- **Source:** Weekly review, 18 December 2026.
- **Proposal:** P-20261211-815f
- **Also closes:** P-20261211-e3bf, P-20261126-8b5e, P-20261216-14e8, P-20261118-cebb
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Dispatch:** serial
- **Path claims:** bin/autometta, scripts/init-host.sh, scripts/attach.sh, docs/setup.md, scripts/lib/install-escalation-hook.py, scripts/lib/prep-usage.py, schemas/budget.json, scripts/small-truth-ups-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 makes five small, separate edits. Opus 5.5 in the other family judges the smoke evidence and reads the diff for the criteria no smoke can judge.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 18 December 2026, pool-c.review, read-only without execution. Resolved the backwards-counter grammar, the missing-field schema negative, the objective that contradicted the deliverables, the hook mutation counts and the scope of the frozen cases.

## Surfacing concern

Five approved proposals each name a small place where the harness says something untrue. Each was re-checked against the base `69c2a725` before carding; all five still reproduce.

1. `bin/autometta` usage lists `wake <enable|disable|status|acknowledge|renew>` and omits `release` and `limits`, which `scripts/lib/wakeups.py` accepts and `autometta wake limits` runs (P-20261211-815f).
2. `scripts/init-host.sh` asks for the daily token cap on a terminal even when `config.yaml` already holds `token_cap_total`, then keeps the existing value and drops the answer (P-20261211-815f).
3. The comment above `fleet_scoped_cmd` in `scripts/attach.sh` says window 0 is the repo-scoped fleet page. Window 0 is `tui`; the scoped page is the `repo` window (P-20261211-815f).
4. `docs/setup.md` says `tick.sh` attributes state-branch commits with `agent-whoami`. The tick authors them as `Phat Controller` and never runs it. The scripts that do run it are `scripts/spawn-verifier-panel.sh` and `scripts/facts-backfill.sh`, and `scripts/check-deps.sh` requires it (P-20261211-e3bf).
5. `scripts/install-escalation-hook.sh --check` prints one line, `missing or stale: <family> escalation hooks in <path>`, and nothing about which entry differs (P-20261126-8b5e).
6. A backwards Codex cumulative counter is reported by `scripts/lib/prep-usage.py` as `Codex cumulative usage went backwards` with no time, so an operator cannot tell which interval to reconcile (P-20261216-14e8).
7. `schemas/budget.json` is `additionalProperties: false` and does not declare `dispatch_charges` or `pause_windows`, both written by runtime paths. A budget written by `costlog_append` and `record_pause_window` fails validation with exactly those two errors (P-20261118-cebb).

Already closed at the base: none.

## Objective

Make seven places say what is true, under five proposals. The one intended change of behaviour is that `init-host` stops asking for the daily cap when `config.yaml` already holds one; the other six corrections change text, a diagnostic, a check's output or a schema, and nothing else.

## Inputs (read these in your own context)

- `bin/autometta`, the `usage` function.
- `scripts/init-host.sh`, the token cap prompt and the `config.yaml` branch.
- `scripts/attach.sh`, the comment above `fleet_scoped_cmd`, and the `new-session` / `new-window` lines below it.
- `docs/setup.md`, the `agent-whoami` bullet; `scripts/spawn-verifier-panel.sh`, `scripts/facts-backfill.sh` and `scripts/check-deps.sh` for who runs it.
- `scripts/install-escalation-hook.sh` and `scripts/lib/install-escalation-hook.py`.
- `scripts/lib/prep-usage.py`, `codex_usage`.
- `schemas/budget.json`, `scripts/budget.sh` (`budget_record_dispatch_charge`), `scripts/tick.sh` (`record_pause_window`). Read only.
- `scripts/small-truth-ups-contract-smoke.sh`, the frozen cases.

## Deliverables

1. `bin/autometta`: add `autometta wake release <claude|codex> --session ID` and `autometta wake limits [--set NAME=VALUE ...|--clear]` to the usage text beside the existing wake line.
2. `scripts/init-host.sh`: ask for the daily cap only when the answer will be written, that is when `config.yaml` does not exist or has no `token_cap_total`. An existing `token_cap_total` is kept, shown as today, and no prompt appears.
3. `scripts/attach.sh`: correct the comment so it says window 0 is `tui` and the repo-scoped fleet page is the `repo` window. Change comment lines only.
4. `docs/setup.md`: rewrite the `agent-whoami` bullet so it no longer names `tick.sh` and names the scripts that run it, `scripts/spawn-verifier-panel.sh` and `scripts/facts-backfill.sh`, and says `check-deps.sh` requires it. Keep the facts that it is external and must print `Name <slug@local>` including for `--model <id>`.
5. `scripts/lib/install-escalation-hook.py`: on `--check`, when the entries are missing or stale, print the existing status line unchanged, then one line per differing managed entry (grammar under Constraints).
6. `scripts/lib/prep-usage.py`: put the two sample times in the backwards-counter diagnostic (grammar under Constraints).
7. `schemas/budget.json`: declare `dispatch_charges` and `pause_windows` (shapes under Constraints).

## Constraints

Hook check grammar. Keep the first line exactly as today. Add lines after it, each starting with two spaces, in the form `  <state>: <Event> <label>`:

| Element | Rule |
|---|---|
| Managed entry | A hook item whose command contains `hooks/session-start-escalations.sh` or `scripts/wakeups.sh`, as `is_managed` already decides. |
| Label | `escalation reader` for the first marker. For the second, the word after the `wakeups.sh` path: `hook` gives `wake hook`, `wait` gives `wake wait`, anything else `wake command`. |
| `missing` | The expected entry for that event and label is absent. |
| `unexpected` | A managed entry with no expected counterpart for that event, or a second entry with the same event and label. |
| `changed` | The entry exists but its item differs from the expected item, or its group is not exactly the expected group (a matcher, or other hooks sharing the group). |
| `reordered` | Written `  reordered: <Event>`. Every entry matches but the managed groups of that event are in a different order from the expected order. Not written when any other line names that event. |
| Silence | A settings file the check accepts today (including unrelated groups placed after the managed ones) prints the single `installed:` line and nothing else. An absent file lists every expected entry as `missing` and is not created. |
| Content | Never print a command, a path other than the status line's settings path, or any other settings content. Event names and the three labels only. |

Exit status, the status line wording, read-only behaviour and the install path are unchanged.

Backwards counter. Keep the text `Codex cumulative usage went backwards` and append ` between <T1> and <T2>`, where T2 is the time of the sample whose counter fell and T1 is the time of the sample it fell from, both as UTC `YYYY-MM-DDTHH:MM:SSZ`. When that earlier sample is the baseline, T1 is the time of the last sample before `--since`. A baseline taken from the session start cannot go backwards. If a time cannot be known write `unknown`. The known subtotal, `complete` and the exit status stay as they are.

Budget schema. `dispatch_charges` is an object whose values are objects; each value may carry `total_tokens`, an integer of at least 0 or null; other keys are allowed. `pause_windows` is an array of objects, each with required integer `started_at` and `until` (at least 0) and required string `reason`; no item count limit, because `AUTOMETTA_PAUSE_RECORD_RETAIN` sets one. `scripts/budget.sh` and `scripts/tick.sh` are not changed.

Only the Path claims change. Do not edit any existing frozen smoke or the frozen block of the new smoke.

## Checks

- red: bash scripts/small-truth-ups-contract-smoke.sh usage
- red: bash scripts/small-truth-ups-contract-smoke.sh init-host-prompt
- red: bash scripts/small-truth-ups-contract-smoke.sh setup-doc
- red: bash scripts/small-truth-ups-contract-smoke.sh hook-entries
- red: bash scripts/small-truth-ups-contract-smoke.sh hook-absent
- red: bash scripts/small-truth-ups-contract-smoke.sh hook-no-content
- red: bash scripts/small-truth-ups-contract-smoke.sh prep-times
- red: bash scripts/small-truth-ups-contract-smoke.sh prep-baseline-time
- red: bash scripts/small-truth-ups-contract-smoke.sh budget-schema
- green: bash scripts/small-truth-ups-contract-smoke.sh init-host-control
- green: bash scripts/small-truth-ups-contract-smoke.sh hook-tolerated
- green: bash scripts/small-truth-ups-contract-smoke.sh budget-schema-negative
- green: bash scripts/hook-group-order-contract-smoke.sh
- green: bash scripts/preparation-receipt-contract-smoke.sh
- green: bash scripts/reserve-default-smoke.sh
- green: bash scripts/honest-budget-limits-contract-smoke.sh

## Acceptance criteria

The smoke judges criteria 1, 2, 4 (the facts), 5, 6 and 7. The verifier judges criterion 3 and the wording of criterion 4 by reading the diff. Colours describe the base.

1. Usage. `bash scripts/small-truth-ups-contract-smoke.sh usage` exits 0 (red on the base). The usage names `release` and `limits` on an `autometta wake` line beside the five existing verbs, and `autometta wake limits` still prints the bounds.
2. Cap prompt. `init-host-prompt` exits 0 (red): under a pseudo-terminal with a `config.yaml` that holds `token_cap_total`, no prompt appears and the value is kept. `init-host-control` exits 0 (green on the base): without that key, and on a fresh host, the prompt appears and the answer is written.
3. Attach comment. The verifier runs `git diff <dispatch-base-sha> -- scripts/attach.sh` with the recorded SHA and confirms every changed line is a comment line, the comment says window 0 is `tui` and the scoped fleet page is the `repo` window, and `bash -n scripts/attach.sh` exits 0. Judged by reading; no smoke case.
4. Setup guide. `setup-doc` exits 0 (red): the bullet does not name `tick.sh` and names every script that runs `agent-whoami` in a command substitution (found by scanning `scripts/*.sh`, smokes excluded). The verifier reads `git diff <dispatch-base-sha> -- docs/setup.md` and confirms the bullet is accurate against `scripts/check-deps.sh`, `scripts/spawn-verifier-panel.sh` and `scripts/facts-backfill.sh`, and nothing else in the file changed.
5. Hook check. `hook-entries` exits 0 (red): for each of the twelve Claude and nine Codex scenarios the smoke defines (a managed-entry mutation each, the two-mutated-events scenario included), the set of lines after the status line is exactly the expected one and an untouched event is not named. `hook-absent` exits 0 (red): an absent file names every expected entry and is not created. `hook-tolerated` exits 0 (green on the base): unrelated groups after the managed ones print the `installed:` line alone. `hook-no-content` exits 0 (red): planted canary text in an unrelated hook and in a mutated command never reaches stdout or stderr. The existing `scripts/hook-group-order-contract-smoke.sh` still exits 0.
6. Backwards counter. `prep-times` exits 0 (red): the diagnostic contains `Codex cumulative usage went backwards between <T1> and <T2>` with both stamps in `YYYY-MM-DDTHH:MM:SSZ` form (a `+00:00` form fails), the two bounding in-interval samples in order, and not the pre-interval sample; `known_subtotal`, `complete` and exit status 1 are as before. `prep-baseline-time` exits 0 (red): when the first in-interval sample is the one that fell, T1 is the last pre-interval sample time. `scripts/preparation-receipt-contract-smoke.sh` still exits 0.
7. Budget schema. `budget-schema` exits 0 (red): a budget built by the seed in `scripts/subscribe-repo.sh`, `costlog_append` and `record_pause_window`, validates, with no error. `budget-schema-negative` exits 0 (green on the base, meaningful on the candidate): a string `started_at`, a numeric `reason`, a non-array `pause_windows`, a non-object `dispatch_charges`, a non-object charge, a negative `total_tokens` and a `pause_windows` entry missing `reason`, `until` or `started_at` are each refused. The verifier checks by reading `schemas/budget.json` that a negative `started_at` or `until` is refused (minimum 0) and that a charge `total_tokens` of null is accepted; no smoke case covers those two rows. The verifier confirms with `git diff <dispatch-base-sha> --stat` that `scripts/budget.sh` and `scripts/tick.sh` are untouched.
8. Scope. The verifier runs `git diff <dispatch-base-sha> --name-only` and confirms only the Path claims changed, and that the frozen block of the smoke matches the recorded digest. The frozen cases are the frozen coverage, not the whole of the Deliverables and Constraints: a Deliverables row or Constraints rule the candidate violates fails the stage when the verifier shows it with a reproducing command.

## Contract test

- **Test file:** `scripts/small-truth-ups-contract-smoke.sh`
- **Assertions digest:** `sha256:fce051c1d575662431efb1a173593e0299495cc6c611bc798de33263cdcddec7`
- **Oracle proof:** On the base nine of twelve cases are red at their own assertion: usage (does not name release), init-host-prompt (asked for a cap although config.yaml holds token_cap_total), setup-doc (bullet still names tick.sh), hook-entries (claude missing: named [], wanted SessionEnd wake hook), hook-absent (named []), hook-no-content (got []), prep-times and prep-baseline-time (diagnostic names []), budget-schema (dispatch_charges and pause_windows not declared, the only two errors). The prep cases fail on the base at the `between <T1> and <T2>` stamp pattern, which the base text lacks. init-host-control, hook-tolerated and budget-schema-negative are green on the base. A scratch stand-in of all seven edits passes every case and the full run. Mutants failed as intended: wake usage without limits, init-host with the prompt removed (control), both schema keys declared as {} (negative), baseline time unknown (prep-baseline-time), stamps in `+00:00` form or `from` for `between` (prep-times), `required` removed from the pause item schema (budget-schema-negative), hook lines carrying the command (hook-no-content, hook-entries). Not caught by a mutant: hook-tolerated, since a diff that ignores unrelated groups prints nothing there.
- **Residual risk:** The attach comment and the wording of the setup bullet have no frozen case. The schema case uses a stdlib validator for the subset the schema uses and also runs `jsonschema` where one is importable; it never skips. The init-host cases need a pseudo-terminal; they were not run in the Codex sandbox seat during preparation.

## Out of scope

- `scripts/check-deps.sh` line 118 repeats the `tick.sh` claim in a comment. The approved scope is the setup guide only. Report it, do not edit it.
- Whether delivery is affected when the hook check is stale (the proposal's last clause). Only naming the differing entries is approved.
- `docs/tick-loop.md`, `scripts/budget.sh`, `scripts/tick.sh`.

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run every Check from the checkout root. Colours describe the base; the candidate exits 0 on all. Record revision, command, status and observations. The independent verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only the Path claims may change. Put unrelated findings in `additional_findings`.

## Family-specific notes

The smoke uses temporary `HOME`, `CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `AUTOMETTA_HOME` and `PHAT_CONTROLLER_HOME`, stub vendor commands on a fixture `PATH` and disposable settings files. It reads no real settings and needs no network.
