#!/usr/bin/env bash
# Frozen contract for stage card 389. Each verifier dispatch keeps its own
# evidence: starting the next one moves what the last one left in
# state/uat/<stage>/verifier/ to state/uat/<stage>/verifier-archive/<n>/, and
# the tick puts the report as it was written beside the evidence, which is all
# the evidence an SDK seat has. The stage card template keeps such files out of
# a suite's default discovery.
#
# The real spawn-verifier.sh starts a stand-in for op-fetch, and the test plays
# the verifier. The real consume_verifier_artefact reads the reports. No agent,
# network or provider.
#
# Usage: verifier-evidence-per-dispatch-contract-smoke.sh [case ...]
#   cases: archive panel not_started blocked report rewritten kept unwritable template
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
trap 'chmod -R u+w "$scratch" 2>/dev/null || true; rm -rf "$scratch"' EXIT
fail() { printf 'FAIL: 389-verifier-evidence-per-dispatch: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/389-verifier-evidence-per-dispatch.md
scratch="$(cd "$scratch" && pwd -P)"
export HOME="$scratch/home" TMPDIR="$scratch/tmp" AUTOMETTA_NOTIFY=0 AUTOMETTA_WAKEUPS=0 AUTOMETTA_ROOT="$root"
export AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller" AUTOMETTA_ESCALATIONS="$scratch/escalations"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" CODEX_HOME="$HOME/.codex"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 PYTHONDONTWRITEBYTECODE=1
export AUTOMETTA_CODEX_MODE=subscription AUTOMETTA_CLAUDE_MODE=subscription AUTOMETTA_CODEX_TRANSPORT=cli AUTOMETTA_CLAUDE_TRANSPORT=cli
export AUTOMETTA_RESERVE_GATED=1 AUTOMETTA_IGNORE_RESERVE=1 AUTOMETTA_IGNORE_PACE=1 AUTOMETTA_PANEL_POLL_INTERVAL=1
unset AUTOMETTA_DRY_RUN AUTOMETTA_VERIFIER_PANEL AUTOMETTA_DISPATCH_LESSONS
mkdir -p "$HOME" "$TMPDIR" "$AUTOMETTA_HOME/log" "$AUTOMETTA_HOME/subscribers" "$AUTOMETTA_ESCALATIONS" "$scratch/bin"
# The agent stand-in only says that it was started.
export STARTS="$scratch/starts"
printf '#!/bin/sh\nprintf "started\\n" >>"$STARTS"\n' >"$scratch/bin/op-fetch"
printf '#!/bin/sh\nexit 0\n' | tee "$scratch/bin/codex" >"$scratch/bin/claude"
chmod +x "$scratch"/bin/*
export PATH="$scratch/bin:$PATH"
# shellcheck source=./tick.sh
source "$root/scripts/tick.sh"
die() { printf '%s: %s\n' "$case_name" "$1" >&2; exit 1; }
id=20-check

fixture() {
  repo="$scratch/$case_name"
  yaml="$repo/state/state.yaml"
  card="$repo/stage-cards/$id.md"
  uat="$repo/state/uat/$id"
  evidence="$uat/verifier"
  archive="$uat/verifier-archive"
  mkdir -p "$repo/stage-cards" "$repo/state/verifiers" "$repo/state/logs" "$repo/templates"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  printf 'state/**\n' >"$repo/.gitignore"
  cp "$root/templates/verifier-prompt.md" "$repo/templates/"
  printf '# Stage card %s: fixture\n\n## Metadata\n\n- **Orchestrator:** Fixture <fixture@local>\n- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>\n- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>\n%s\n## Acceptance criteria\n\n1. Show the result.\n\n## Contract test\n\n- **Test file:** None\n' "$id" "${1:-}" >"$card"
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  cat >"$yaml" <<YAML
version: 1
current_stage: $id
last_tick_at: "2026-08-23T00:00:00Z"
tick_count: 1
clock_tick_budget_remaining: 399
stages:
  - id: $id
    status: in_progress
    started_at: "2026-08-23T00:00:00Z"
    worker: "GPT-6.2 Sol <gpt-6-2-sol@local>"
    verifier: "Claude Opus 5.6 <claude-opus-5-6@local>"
    verifier_attempts: 1
    verifier_started_at: "2026-08-23T00:01:00Z"
    base_branch: dev
    verifier_artefact: state/verifiers/$id.json
YAML
  printf '%s\n' '{"version":1,"token_cap_total":1000000,"tokens_spent":0,"wall_clock_cap_seconds":86400,"wall_clock_elapsed_seconds":0,"clock_tick_cap":400,"clock_ticks_used":1,"consecutive_failure_cap":3,"consecutive_failures":0,"halted":false}' >"$repo/state/budget.json"
}
# start [WANT-AGENTS]: one real dispatch; its log is $scratch/spawn.log.
start() {
  local want="${1:-1}" i
  : >"$STARTS"
  "$root/scripts/spawn-verifier.sh" "$card" "$repo" >"$scratch/spawn.log" 2>&1 </dev/null || die "setup: the dispatch failed: $(tail -n 1 "$scratch/spawn.log")"
  for i in $(seq 200); do
    (( $(wc -l <"$STARTS") >= want )) && return 0
    sleep 0.1
  done
  die "setup: the dispatch started $(wc -l <"$STARTS" | tr -d ' ') agents, not $want"
}
# leave TEXT: the evidence of one verifier, a hidden and a nested file included.
leave() {
  mkdir -p "$evidence/checks"
  printf '%s\n' "$1" >"$evidence/run.log"
  printf '%s\n' "$1" >"$evidence/.hidden"
  printf '%s\n' "$1" >"$evidence/checks/one.log"
}
holds() {
  local file
  for file in run.log .hidden checks/one.log; do
    [[ "$(cat "$1/$file" 2>/dev/null)" == "$2" ]] || die "$3: ${1#"$repo"/}/$file does not hold '$2'"
  done
}
empty() { [[ ! -d "$1" || -z "$(ls -A "$1")" ]]; }

case_archive() {
  fixture
  start
  [[ ! -e "$archive" ]] || die "a first dispatch made an archive"
  leave first
  start
  holds "$archive/1" first "after a second dispatch"
  empty "$evidence" || die "the second verifier starts with the first one's files in its directory"
  leave second
  start
  holds "$archive/1" first "after a third dispatch"
  holds "$archive/2" second "after a third dispatch"
  # Neither a missing nor an empty directory is evidence.
  start
  mkdir -p "$evidence"
  start
  [[ "$(ls -A "$archive" | sort | tr '\n' ' ')" == '1 2 ' ]] || die "a dispatch that left no evidence was archived: $(ls -A "$archive" | tr '\n' ' ')"
  # A number is never used twice, whatever has been cleared away.
  rm -rf "$archive/1"
  leave fourth
  start
  holds "$archive/2" second "after archive 1 was removed"
  holds "$archive/3" fourth "after archive 1 was removed"
}

case_panel() {
  local i
  fixture $'- **Verifier panel:** true\n'
  leave single
  AUTOMETTA_CLAUDE_MODE_VERIFIER=api OP_REF_ANTHROPIC_API_KEY=fixture start 3
  for i in $(seq 200); do [[ ! -e "$repo/state/verifiers/$id.json" ]] || break; sleep 0.1; done
  holds "$archive/1" single "after a panel dispatch"
  empty "$evidence" || die "the panel starts with an earlier verifier's files in its directory"
}

# Controls: a call that starts no verifier leaves the evidence where its report
# says it is.
case_not_started() {
  local rc
  fixture
  leave first
  AUTOMETTA_DRY_RUN=1 "$root/scripts/spawn-verifier.sh" "$card" "$repo" >/dev/null 2>"$scratch/dry.log" || die "setup: the dry run failed: $(tail -n 1 "$scratch/dry.log")"
  holds "$evidence" first "after a dry run"
  printf '\n<<unknown-field>>\n' >>"$repo/templates/verifier-prompt.md"
  git -C "$repo" commit -qam 'unusable template'
  rc=0; "$root/scripts/spawn-verifier.sh" "$card" "$repo" >/dev/null 2>&1 || rc=$?
  (( rc != 0 )) || die "setup: the unusable template was not refused"
  holds "$evidence" first "after a refused dispatch"
  git -C "$repo" revert --no-edit HEAD >/dev/null
  printf '{}\n' >"$repo/state/verifiers/$id.json"
  : >"$STARTS"
  "$root/scripts/spawn-verifier.sh" --classify "$card" "$repo" "$repo" "state/verifiers/$id.json" '[]' >/dev/null 2>&1 || true
  [[ -s "$STARTS" ]] || die "setup: the classifier did not start"
  holds "$evidence" first "after a classification"
  [[ ! -e "$archive" ]] || die "a call that starts no verifier made an archive"
}

# Evidence that cannot be moved stays, and does not stop the verification.
case_blocked() {
  fixture
  leave first
  printf 'in the way\n' >"$archive"
  ( start ) || die "evidence that could not be moved stopped the verifier"
  holds "$evidence" first "with the archive blocked"
  [[ "$(cat "$archive")" == 'in the way' ]] || die "the file in the way was replaced"
  grep -F "$id" "$scratch/spawn.log" | grep -qF verifier-archive || die "the dispatch log does not say that the evidence was not archived"
}

# report JSON-FIELDS: the report of the verifier that is running.
report() {
  jq -n --arg id "$id" "{stage_id:\$id,verifier_identity:\"Claude Opus 5.6 <claude-opus-5-6@local>\",verifier_invocation:\"fixture\",ran_at:\"2026-08-23T00:05:00Z\",
    criteria:[{id:1,name:\"work\",verdict:\"PASS\",evidence:\"ran check.sh: exit 0\"}],
    additional_findings:\"--- check.sh ---\\nline one\\n\\tline two £\",overall:\"PASS\"} + $1" >"$repo/state/verifiers/$id.json"
  cp "$repo/state/verifiers/$id.json" "$scratch/written.json"
}
consume() {
  local work
  work="$(worktree_path_for_stage "$repo" "$id")"
  if [[ ! -d "$work" ]]; then
    ensure_run_worktree "$repo" "$id" dev >/dev/null
    printf 'work\n' >"$work/out.txt"
  fi
  consume_verifier_artefact "$repo" "$yaml" "$id" "state/verifiers/$id.json" "" ${1+"$1"} >"$scratch/tick.log" 2>&1 || true
}
status_is() { [[ "$(state_json "$yaml" | jq -r '.stages[0].status')" == "$1" ]] || die "$2: $(tail -n 1 "$scratch/tick.log")"; }

# An SDK seat writes no file. Its evidence is in the report.
case_report() {
  fixture
  report '{}'
  consume
  status_is completed "setup: the PASS was not settled"
  cmp -s "$scratch/written.json" "$evidence/verifier-report.json" || die "the report of a verifier that wrote no files is not in its evidence directory"
  start
  cmp -s "$scratch/written.json" "$archive/1/verifier-report.json" || die "the next dispatch did not archive the report with its evidence"
  [[ ! -e "$evidence/verifier-report.json" ]] || die "the next verifier starts with the last report in its directory"
}
# The tick rewrites a PASS that holds a NOT JUDGED entry. The copy is the verifier's own.
case_rewritten() {
  fixture
  leave first
  report '{criteria:[{id:1,name:"work",verdict:"NOT JUDGED",evidence:"no shell"}]}'
  consume
  [[ "$(jq -r .overall "$repo/state/verifiers/$id.json")" == FAIL ]] || die "setup: the verdict was not corrected"
  cmp -s "$scratch/written.json" "$evidence/verifier-report.json" || die "the copy is not the report as the verifier wrote it"
  holds "$evidence" first "beside the report"
}
# A paused repo reads one report twice. The first copy stands.
case_kept() {
  fixture
  report '{}'
  consume true
  cmp -s "$scratch/written.json" "$evidence/verifier-report.json" || die "a report read while paused is not kept"
  jq '.additional_findings = "changed later"' "$scratch/written.json" >"$repo/state/verifiers/$id.json"
  consume
  cmp -s "$scratch/written.json" "$evidence/verifier-report.json" || die "a second reading replaced the first copy"
}
# A copy that cannot be made is logged and settles the verdict all the same.
case_unwritable() {
  fixture
  mkdir -p "$uat"
  printf 'in the way\n' >"$evidence"
  report '{}'
  consume
  status_is completed "a report that could not be copied stopped the landing"
  grep -hF verifier-report.json "$scratch/tick.log" "$AUTOMETTA_HOME"/log/* 2>/dev/null | grep -qF "$id" || die "the tick log does not say that the report was not copied"
}

# The rule stands where an author writes a Check: in the comment above Checks.
case_template() {
  python3 - "$root/templates/stage-card.md" <<'PY' || die "templates/stage-card.md does not keep retained evidence out of discovery"
import re, sys
text = open(sys.argv[1]).read()
above = re.search(r"<!--((?:(?!<!--).)*?)-->\s*\n## Checks\n", text, re.S)
if not above:
    sys.exit("no comment stands directly above Checks")
paragraphs = [" ".join(p.split()) for p in re.split(r"\n\s*\n|(?<=[.])\n", above[1])]
flat = " ".join(above[1].split())
for want in ("discover", "state/uat/", "maintained test", "testpaths"):
    if want not in flat:
        sys.exit("the comment above Checks does not mention " + want)
PY
}

selected=("$@"); (( $# )) || selected=(archive panel not_started blocked report rewritten kept unwritable template)
reasons=()
for case_name in "${selected[@]}"; do
  declare -F "case_$case_name" >/dev/null || fail "no such case: $case_name"
  set +e
  ( set -e; "case_$case_name" ) >"$scratch/$case_name.log" 2>&1
  status=$?
  set -e
  (( status == 0 )) || reasons+=("$(tail -n 1 "$scratch/$case_name.log")")
done
(( ${#reasons[@]} == 0 )) || fail "$(printf '%s; ' "${reasons[@]}")"
# AUTOMETTA-CONTRACT-END
printf 'PASS: 389-verifier-evidence-per-dispatch (%s cases)\n' "${#selected[@]}"
