#!/usr/bin/env bash
# Frozen contract for stage card 220. `autometta hold REPO [--at UTC |
# --on-next-pause]` and `autometta release REPO` give the operator a per-repo
# hold kept in state/budget.json: while it is in force no new worker or fixer
# starts, and verifiers, landing and everything already running carry on.
# The tick applies an armed hold itself at the next pause, a cutoff turns into
# a hold at its time, nothing but `release` lifts it, and status, the picture,
# the repo ticker and the dashboard show it.
#
# Every case runs in temporary directories. Tick fires use the real
# _process_repo_locked with stand-in worker and verifier spawns that start no
# agent; the quota gate and the network preflight are stood in to admit.
#
# Usage: repo-hold-contract-smoke.sh [case]
set -euo pipefail
IFS=$'\n\t'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
scratch="$(cd "$scratch" && pwd -P)"
trap '[[ -n "${KEEP_SCRATCH:-}" ]] || rm -rf "$scratch"' EXIT
only="${1:-}"
fail() { printf 'FAIL: 220-repo-hold: %s\n' "$1" >&2; exit 1; }

# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/220-repo-hold.md
case "$only" in
  ""|cli-forms|finish-running|pipeline-tail|fixer-gate|armed-at-pause|cutoff|survives|shown|dashboard-row|docs-and-skill) ;;
  *) fail "unknown case: $only" ;;
esac
export HOME="$scratch/user" AUTOMETTA_HOME="$scratch/controller" PHAT_CONTROLLER_HOME="$scratch/controller"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
export AUTOMETTA_ROOT="$root" GIT_CEILING_DIRECTORIES="$scratch"
mkdir -p "$HOME" "$AUTOMETTA_HOME"
run_case() { [[ -z "$only" || "$only" == "$1" ]]; }
export AUTOMETTA_NOTIFY=0 AUTOMETTA_CLAUDE_LIVE_READ=0 AUTOMETTA_CODEX_LIVE_READ=0
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
unset AUTOMETTA_CONTROLLER_MANDATE AUTOMETTA_HOST_TOKEN_CAP

driver="$scratch/driver.sh"
cat >"$driver" <<'DRIVER'
#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# shellcheck source=/dev/null
source "$HOLD_ROOT/scripts/tick.sh"
set -euo pipefail
quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
quota_write_repo_state() { return 0; }
commit_state_branch() { return 0; }
network_preflight_ok() { return 0; }
ensure_tmux_viewer() { return 0; }
dead_pid() { sleep 0 & local pid=$!; wait "$pid" 2>/dev/null || true; printf '%s' "$pid"; }
spawn_worker_for_stage() {
  local id; id="$(basename "$1" .md)"
  printf '%s\n' "$id" >>"$HOLD_MARKS/workers"
  printf '%s\n' "$id" >"$3/$id.txt"
  printf 'Total tokens: 10\n' >"$2/state/logs/$id-worker.log"
  jq -n --arg id "$id" '{stage_id:$id,status:"pass",deliverables:[($id + ".txt")],notes:"fixture worker"}' \
    >"$2/state/envelopes/$id.json"
  state_apply_json "$2/state/state.yaml" '(.stages[] | select(.id == $id)).worker_pid = ($pid | tonumber)' \
    --arg id "$id" --arg pid "$(dead_pid)"
}
spawn_verifier_for_stage() {
  local id; id="$(basename "$1" .md)"
  printf '%s\n' "$id" >>"$HOLD_MARKS/verifiers"
  jq -n --arg id "$id" '{stage_id:$id,overall:"PASS",headline:("fixture " + $id),criteria:[]}' \
    >"$2/state/verifiers/$id.json"
  state_apply_json "$2/state/state.yaml" '(.stages[] | select(.id == $id)) |= (.verifier_pid = ($pid | tonumber)
    | .verifier_artefact = ("state/verifiers/" + $id + ".json"))' --arg id "$id" --arg pid "$(dead_pid)"
}
case "$1" in
  fire) _process_repo_locked "$2" "" ;;
  fixer-gate)
    source "$HOLD_ROOT/scripts/phat-controller.sh" --tick-repair-library
    set -euo pipefail
    quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
    network_preflight_ok() { return 0; }
    pc_fixer_dispatch_gate "$2" "$2/state/state.yaml" "$3" ;;
  limit) handle_limit_refusal "$2" "$3" worker "$4" ;;
esac
DRIVER

repo=""
write_card() {
  {
    printf '# Stage card %s: fixture\n\n## Metadata\n\n' "$1"
    printf '%s\n' '- **Orchestrator:** Fixture Orchestrator <fixture-orchestrator@local>'
    printf '%s\n' '- **Worker:** Claude Fixture <claude-fixture@local>'
    printf '%s\n' '- **Verifier:** GPT-6.2 Sol <gpt-6-2-sol@local>'
    if [[ -n "${2:-}" ]]; then printf -- '- **Path claims:** %s\n' "$2"; else printf '%s\n' '- **Dispatch:** serial'; fi
    printf '\n## Deliverables\n\n1. `%s.txt`: the fixture line.\n' "$1"
    printf '\n## Acceptance criteria\n\n1. `%s.txt` exists.\n' "$1"
    printf '\n## Budget\n\n- **Worker wall-clock:** 30 minutes\n- **Verifier wall-clock:** 30 minutes\n'
  } >"$repo/stage-cards/$1.md"
}
setup() {
  local base="$scratch/$1"
  export AUTOMETTA_HOME="$base/home" PHAT_CONTROLLER_HOME="$base/home" AI_QUOTA_DIR="$base/quota"
  export HOLD_MARKS="$base/marks" HOLD_ROOT="$root" TMPDIR="$base/tmp"
  repo="$base/repo"
  mkdir -p "$AUTOMETTA_HOME/subscribers" "$AUTOMETTA_HOME/log" "$AI_QUOTA_DIR" "$HOLD_MARKS" "$TMPDIR" \
    "$repo/stage-cards"
  : >"$HOLD_MARKS/workers"; : >"$HOLD_MARKS/verifiers"
  git -C "$repo" init -q -b dev
  git -C "$repo" config user.name Fixture
  git -C "$repo" config user.email fixture@local
  printf '%s\n' 'state/**' >"$repo/.gitignore"
  write_card 01-first
  write_card 02-second
  git -C "$repo" add -A
  git -C "$repo" commit -qm seed
  mkdir -p "$repo/state/verifiers" "$repo/state/envelopes" "$repo/state/logs"
  printf '%s\n' '{"version":1,"stages":[],"current_stage":null,"last_tick_at":"2026-01-01T00:00:00Z","tick_count":0,"clock_tick_budget_remaining":1000}' \
    >"$repo/state/state.yaml"
  jq -n --arg day "$(date -u +%F)" '{version:1, token_cap_total:100000000, tokens_spent:0, lifetime_tokens_spent:0,
      wall_clock_cap_seconds:100000, wall_clock_elapsed_seconds:0, clock_tick_cap:1000, clock_ticks_used:0,
      idle_ticks_used:0, consecutive_failure_cap:3, consecutive_failures:0, halted:false, window_started_at:$day}' \
    >"$repo/state/budget.json"
  printf 'repo_path: "%s"\nenabled: true\n' "$repo" >"$AUTOMETTA_HOME/subscribers/fixture.yaml"
  if [[ "${2:-}" != no-stages ]]; then
    "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/01-first.md" >/dev/null 2>&1 || fail "$1 setup: 01-first refused"
    "$root/scripts/add-stage.sh" "$repo" "$repo/stage-cards/02-second.md" >/dev/null 2>&1 || fail "$1 setup: 02-second refused"
  fi
}
fire() { bash "$driver" fire "$repo" >>"$HOLD_MARKS/tick.log" 2>&1 || true; }
hold() { "$root/bin/autometta" hold "$repo" "$@"; }
release() { "$root/bin/autometta" release "$repo"; }
st() { yq -o=json '.' "$repo/state/state.yaml" | jq -r --arg id "$1" "[.stages[] | select(.id == \$id)][0]$2 // empty"; }
b() { jq -r "$1" "$repo/state/budget.json"; }
edit() { jq "$1" "$repo/state/budget.json" >"$repo/state/b.tmp" && mv "$repo/state/b.tmp" "$repo/state/budget.json"; }
# Reader and gate cases consume the specified on-disk record independently of
# the CLI writer. cli-forms and finish-running exercise the public verbs.
seed_hold() {
  local state="$1" stamp at="${2:-}"
  stamp="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  jq --arg state "$state" --arg stamp "$stamp" --arg at "$at" '
    .operator_hold = {state:$state, set_at:$stamp,
      at:(if $state == "scheduled" then $at else null end),
      held_at:(if $state == "held" then $stamp else null end),
      cause:(if $state == "held" then "operator" else null end), pause_reason:null}
  ' "$repo/state/budget.json" > "$repo/state/b.tmp"
  mv "$repo/state/b.tmp" "$repo/state/budget.json"
}
workers() { paste -sd' ' - <"$HOLD_MARKS/workers"; }
verifiers() { paste -sd' ' - <"$HOLD_MARKS/verifiers"; }
iso_in() { date -u -r "$(( $(date -u +%s) + $1 ))" +%Y-%m-%dT%H:%M:%SZ; }
rc_of() { local rc=0; "$@" >/dev/null 2>&1 || rc=$?; printf '%s' "$rc"; }
has() { [[ "$2" == *"$3"* ]] || fail "$1: missing [$3]"; }
lacks() { [[ "$2" != *"$3"* ]] || fail "$1: should not contain [$3]"; }
want() { [[ "$2" == "$3" ]] || fail "$1: got [$2], want [$3]"; }

if run_case cli-forms; then
  setup cli-forms no-stages
  rest() { b 'del(.operator_hold)' | jq -cS .; }
  before="$(rest)"
  want "cli-forms hold exit" "$(rc_of hold)" 0
  want "cli-forms hold state" "$(b '.operator_hold.state')" held
  want "cli-forms hold cause" "$(b '.operator_hold.cause')" operator
  [[ "$(b '.operator_hold.held_at')" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z$ ]] || fail "cli-forms: held_at is not a UTC timestamp"
  want "cli-forms hold touches nothing else" "$(rest)" "$before"
  held_at="$(b '.operator_hold.held_at')"
  want "cli-forms immediate hold timestamp" "$(b '.operator_hold.set_at')" "$held_at"
  held_record="$(b '.operator_hold | tojson')"
  want "cli-forms --at on a held repo exit" "$(rc_of hold --at "$(iso_in 3600)")" 0
  want "cli-forms --at never weakens a hold" "$(b '.operator_hold.state') $(b '.operator_hold.held_at')" "held $held_at"
  want "cli-forms active record preserved" "$(b '.operator_hold | tojson')" "$held_record"
  want "cli-forms release exit" "$(rc_of release)" 0
  want "cli-forms release removes the hold" "$(b '.operator_hold // "none"')" none
  want "cli-forms release touches nothing else" "$(rest)" "$before"
  want "cli-forms release without a hold" "$(rc_of release)" 0
  cutoff="$(iso_in 3600)"
  want "cli-forms --at exit" "$(rc_of hold --at "$cutoff")" 0
  want "cli-forms --at state" "$(b '.operator_hold.state') $(b '.operator_hold.at')" "scheduled $cutoff"
  minute="${cutoff%:*}Z"
  want "cli-forms minute cutoff accepted" "$(rc_of hold --at "$minute")" 0
  want "cli-forms minute cutoff normalised" "$(b '.operator_hold.at')" "${minute%Z}:00Z"
  want "cli-forms --on-next-pause exit" "$(rc_of hold --on-next-pause)" 0
  want "cli-forms --on-next-pause replaces a cutoff" "$(b '.operator_hold.state')" armed
  release >/dev/null || fail "cli-forms: release failed"
  for bad in "--at|tomorrow" "--at|$(iso_in -60)" "--at|$(iso_in 3600)|--on-next-pause" "--sideways"; do
    before="$(shasum "$repo/state/budget.json")"
    IFS='|' read -r -a args <<<"$bad"
    want "cli-forms usage error for [${bad}]" "$(rc_of hold "${args[@]}")" 2
    want "cli-forms usage error writes nothing for [${bad}]" "$(shasum "$repo/state/budget.json")" "$before"
  done
  want "cli-forms hold without a repo" "$(rc_of "$root/bin/autometta" hold)" 2
  want "cli-forms release without a repo" "$(rc_of "$root/bin/autometta" release)" 2
  want "cli-forms release unknown option" "$(rc_of "$root/bin/autometta" release "$repo" --sideways)" 2
  mkdir -p "$scratch/cli-forms/bare"
  want "cli-forms hold on a repo without a budget" "$(rc_of "$root/bin/autometta" hold "$scratch/cli-forms/bare")" 1
  want "cli-forms release without budget" "$(rc_of "$root/bin/autometta" release "$scratch/cli-forms/bare")" 1
  [[ ! -e "$scratch/cli-forms/bare/state/budget.json" ]] || fail "cli-forms: hold created a budget file"
  usage="$("$root/bin/autometta" --help 2>&1 || true)"
  has cli-forms "$usage" 'autometta hold'
  has cli-forms "$usage" 'autometta release'
  has cli-forms "$usage" '--on-next-pause'
  printf 'PASS cli-forms\n'
fi

if run_case finish-running; then
  setup finish-running-control
  fire; fire; fire
  want "finish-running control: the base fixture dispatches, verifies, lands and starts the successor in one tick" \
    "$(workers) | $(verifiers) | $(st 01-first .status) | $(st 02-second .status)" \
    "01-first 02-second | 01-first | completed | in_progress"
  setup finish-running
  fire
  want "finish-running first worker" "$(workers)" 01-first
  hold >/dev/null 2>&1 || fail "finish-running: hold failed"
  fire
  want "finish-running the verifier still starts while held" "$(verifiers)" 01-first
  fire
  want "finish-running the held stage still lands" "$(st 01-first .status)" completed
  want "finish-running no same-tick successor while held" "$(workers)" 01-first
  want "finish-running the successor stays pending" "$(st 02-second .status)" pending
  ticks="$(b .clock_ticks_used)"
  idle="$(b '.idle_ticks_used // 0')"
  fire; fire; fire
  want "finish-running held fires start no worker" "$(workers)" 01-first
  want "finish-running held fires charge no work tick" "$(b .clock_ticks_used)" "$ticks"
  want "finish-running held fires count as idle" "$(b '.idle_ticks_used // 0')" "$(( idle + 3 ))"
  want "finish-running held repo is not halted" "$(b .halted)" false
  grep -q 'operator hold' "$HOLD_MARKS/tick.log" || fail "finish-running: the tick log never names the operator hold"
  release >/dev/null || fail "finish-running: release failed"
  fire
  want "finish-running release resumes dispatch" "$(workers)" "01-first 02-second"
  printf 'PASS finish-running\n'
fi

if run_case pipeline-tail; then
  for leg in control held; do
    setup "pipeline-$leg" no-stages
    write_card 01-head head.txt; write_card 02-tail tail.txt
    printf '{"total_tokens":100}\n{"total_tokens":200}\n{"total_tokens":300}\n' >"$repo/state/cost-log.jsonl"
    jq -n --arg tip "$(git -C "$repo" rev-parse HEAD)" --arg pid "$$" '{version:1,current_stage:"01-head",stages:[
        {id:"01-head",status:"in_progress",worker:"Codex Smoke <codex-smoke@local>",verifier:"Claude Verify <claude-verify@local>",
         path_claims:["head.txt"],started_at:"2026-08-25T00:00:00Z",worker_pid:null,verifier_pid:($pid|tonumber),
         verifier_artefact:null,verifier_attempts:1,base_branch:"dev",dispatch_base_tip:$tip},
        {id:"02-tail",status:"pending",worker:"Claude Smoke <claude-smoke@local>",verifier:"Codex Verify <codex-verify@local>",
         path_claims:["tail.txt"],started_at:null,worker_pid:null,verifier_pid:null,verifier_artefact:null,verifier_attempts:0}]}' \
      | yq -P >"$repo/state/state.yaml"
    [[ "$leg" == control ]] || seed_hold held
    bash -c 'source "$HOLD_ROOT/scripts/tick.sh"; set -euo pipefail
      quota_gate_role_dispatch() { QUOTA_GATE_RESOLVED_WINDOW=normal; return 0; }
      network_preflight_ok() { return 0; }
      commit_state_branch() { return 0; }
      spawn_worker_for_stage() { printf "%s\n" "$(basename "$1" .md)" >>"$HOLD_MARKS/workers"; }
      ensure_run_worktree "$1" 01-head dev >/dev/null
      pipeline_try_dispatch_tail "$1" "$1/state/state.yaml" 01-head "" || true' _ "$repo" >>"$HOLD_MARKS/tick.log" 2>&1 || true
    if [[ "$leg" == control ]]; then
      want "pipeline-tail control: the base fixture forms the pair" "$(workers)" 02-tail
    else
      want "pipeline-tail held: no tail worker" "$(workers)" ""
      want "pipeline-tail held: the tail stays pending" "$(st 02-tail .status)" pending
      want "pipeline-tail held: no pair recorded" "$(yq -o=json '.' "$repo/state/state.yaml" | jq -r '.pipeline_pair.tail // "none"')" none
    fi
  done
  printf 'PASS pipeline-tail\n'
fi

if run_case fixer-gate; then
  setup fixer-gate
  want "fixer-gate control: the gate admits a fixer" "$(rc_of bash "$driver" fixer-gate "$repo" 01-first)" 0
  seed_hold held
  [[ "$(rc_of bash "$driver" fixer-gate "$repo" 01-first)" != 0 ]] || fail "fixer-gate: the fixer gate admits a fixer while held"
  printf 'PASS fixer-gate\n'
fi

if run_case armed-at-pause; then
  setup armed-at-pause no-stages
  seed_hold armed
  want "armed-at-pause armed is not yet a hold" "$(b '.operator_hold.state')" armed
  until_epoch="$(( $(date -u +%s) + 3600 ))"
  bash -c 'source "$1/scripts/budget.sh"; budget_pause_until "$2" "$3" "quota reserve: claude 5-hour; fixture"' \
    _ "$root" "$repo" "$until_epoch" >/dev/null 2>&1
  want "armed-at-pause the reserve pause and the hold land together" \
    "$(b '[.paused_until, .operator_hold.state, .operator_hold.cause] | map(tostring) | join(" ")')" "$until_epoch held pause"
  has armed-at-pause "$(b '.operator_hold.pause_reason')" 'quota reserve'
  edit '.paused_until = null | .paused_reason = null'
  seed_hold armed
  printf "You've hit your session limit · resets 1am (Europe/London)\n" >"$repo/state/logs/limit.log"
  bash "$driver" limit "$repo" 01-first "$repo/state/logs/limit.log" >/dev/null 2>&1 || fail "armed-at-pause: the limit refusal was not recognised"
  want "armed-at-pause a limit refusal applies the hold" "$(b '.operator_hold.state') $(b '.operator_hold.cause')" "held pause"
  [[ "$(b '.paused_until // 0')" -gt "$(date -u +%s)" ]] || fail "armed-at-pause: the limit refusal recorded no pause"
  printf 'PASS armed-at-pause\n'
fi

if run_case cutoff; then
  setup cutoff
  cutoff="$(iso_in 3600)"
  seed_hold scheduled "$cutoff"
  has cutoff "$("$root/bin/autometta" status 2>&1)" "operator hold: cutoff at $cutoff"
  fire
  want "cutoff before the time a worker still starts" "$(workers)" 01-first
  # Advance only the fixture deadline, keeping the host clock untouched.
  cutoff="$(iso_in -60)"
  edit ".operator_hold.at = \"$cutoff\""
  has cutoff "$("$root/bin/autometta" status 2>&1)" "operator hold: held since $cutoff"
  jq -e '.signals | any(.signal == "operator_hold" and (.detail | startswith("held since")))' \
    <<<"$("$root/bin/autometta" phat-controller picture "$repo")" >/dev/null \
    || fail "cutoff: the picture does not show a past cutoff as a hold before any tick"
  summary="$("$root/scripts/aggregate-dashboard.sh" --repo "$repo")"
  jq -e --arg at "$cutoff" '.operator_hold | .state == "held" and .held_at == $at' <<<"$summary" >/dev/null || fail "cutoff: payload lacks the effective hold time"
  want "read-only display leaves the stored hold scheduled" "$(b .operator_hold.state)" scheduled
  fire; fire
  want "cutoff after the time no new worker starts" "$(workers)" 01-first
  want "cutoff the verifier still ran" "$(verifiers)" 01-first
  want "cutoff the record now says held" "$(b '.operator_hold.state') $(b '.operator_hold.cause') $(b '.operator_hold.held_at')" \
    "held cutoff $cutoff"
  printf 'PASS cutoff\n'
fi

if run_case survives; then
  setup survives no-stages
  seed_hold held
  edit '.window_started_at = "2000-01-01" | .tokens_spent = 200000000 | .halted = true | .halt_reason = "token-cap"
        | .paused_until = 1 | .paused_reason = "fixture"'
  bash -c 'source "$1/scripts/budget.sh"; budget_ensure_window "$2"; budget_pause_active "$2" || true
    budget_reset_halt "$2" true' _ "$root" "$repo" >/dev/null 2>&1 || fail "survives: budget reset failed"
  want "survives window reset, pause elapse and reset-halt" "$(b '.operator_hold.state')" held
  want "survives reset actually cleared spend and halt" "$(b .tokens_spent) $(b .halted)" "0 false"
  edit '.paused_until = 1 | .paused_reason = "fixture"'
  "$root/bin/autometta" phat-controller stale-halt "$repo" >/dev/null 2>&1 || fail "survives: stale-halt did not act"
  want "survives stale-halt clears the stale pause" "$(b .paused_until)" null
  want "survives stale-halt" "$(b '.operator_hold.state')" held
  printf 'PASS survives\n'
fi

if run_case shown; then
  setup shown no-stages
  frame() { NO_COLOR=1 AUTOMETTA_TICKER_COLUMNS=119 AUTOMETTA_TICKER_ROWS=40 "$root/scripts/repo-ticker.sh" "$repo" --once 2>/dev/null; }
  payload() { "$root/scripts/aggregate-dashboard.sh" --repo "$repo" 2>/dev/null; }
  lacks shown "$("$root/bin/autometta" status 2>&1)" 'operator hold:'
  lacks shown "$("$root/bin/autometta" phat-controller picture "$repo")" operator_hold
  lacks shown "$(frame)" HELD
  want "shown no hold in the payload" "$(payload | jq -r '.operator_hold // "none"')" none
  seed_hold held
  has shown "$("$root/bin/autometta" status 2>&1)" 'operator hold: held since'
  jq -e '.signals | any(.signal == "operator_hold" and .stage_id == null and (.detail | startswith("held since")))' \
    <<<"$("$root/bin/autometta" phat-controller picture "$repo")" >/dev/null || fail "shown: no operator_hold signal in the picture"
  has shown "$(frame)" HELD
  want "shown held in the payload" "$(payload | jq -r '.operator_hold.state')" held
  seed_hold armed
  has shown "$("$root/bin/autometta" status 2>&1)" 'operator hold: armed for the next pause'
  has shown "$(frame | tr '[:upper:]' '[:lower:]')" armed
  want "shown armed in the payload" "$(payload | jq -r '.operator_hold.state')" armed
  jq -e '.signals | any(.signal == "operator_hold" and .detail == "armed for the next pause")' \
    <<<"$("$root/bin/autometta" phat-controller picture "$repo")" >/dev/null || fail "shown: the picture does not show an armed hold"
  printf 'PASS shown\n'
fi

if run_case dashboard-row; then
  # Use the renderer seam already exercised by dashboard-interaction-smoke.sh.
  node - "$root/dashboard/dashboard.js" <<'JS' || fail "dashboard-row: hold row differs from the display contract"
const fs = require("node:fs");
const vm = require("node:vm");
const assert = require("node:assert/strict");
const element = () => ({
  innerHTML: "", textContent: "", children: [],
  appendChild(child) { this.children.push(child); }
});
const grid = element();
const context = {window: {location: {protocol: "file:"}},
  document: {createElement: element, getElementById: () => grid}};
const source = fs.readFileSync(process.argv[2], "utf8");
const entry = source.lastIndexOf("  var first =");
assert.ok(entry > 0);
vm.runInNewContext(source.slice(0, entry) + "window.render = renderReposGrid; })();", context);
function words(node) {
  return [node.innerHTML.replace(/<[^>]*>/g, " "), node.textContent,
    ...node.children.map(words)].join(" ").replace(/\s+/g, " ").trim();
}
const stamp = "2030-01-02T03:04:05Z";
for (const [hold, expected] of [[null, null], [{state:"held", held_at:stamp}, "held since " + stamp],
  [{state:"scheduled", at:stamp}, "cutoff at " + stamp], [{state:"armed"}, "armed for the next pause"]]) {
  grid.children.length = 0;
  context.window.render([{name:"fixture", stages:[], operator_hold:hold}]);
  const visible = words(grid);
  assert.match(visible, /fixture/);
  if (expected === null) assert.doesNotMatch(visible, /operator hold/i);
  else {
    assert.match(visible, /operator hold/i);
    assert.ok(visible.includes(expected), expected);
  }
}
JS
  printf 'PASS dashboard-row\n'
fi

if run_case docs-and-skill; then
  skill="$root/skills/yolo/SKILL.md"
  grep -qF -- '--on-next-pause' "$skill" || fail "docs-and-skill: the yolo skill does not arm the hold when carry-over is declined"
  ! grep -qF 'P-20261116-4c12' "$skill" || fail "docs-and-skill: the yolo skill still waits on P-20261116-4c12"
  grep -qF 'autometta release' "$skill" || fail "docs-and-skill: the yolo skill does not tell the operator how to lift the hold"
  for term in '**Operator hold.**' 'autometta hold' 'autometta release' '--on-next-pause' '--at'; do
    grep -qF -- "$term" "$root/docs/tick-loop.md" || fail "docs-and-skill: docs/tick-loop.md does not name [$term]"
  done
  grep -qF 'autometta hold' "$root/MANUAL.md" || fail "docs-and-skill: MANUAL.md does not list autometta hold"
  printf 'PASS docs-and-skill\n'
fi
# AUTOMETTA-CONTRACT-END
